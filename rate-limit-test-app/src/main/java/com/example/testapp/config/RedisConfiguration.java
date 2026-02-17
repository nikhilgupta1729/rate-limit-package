package com.example.testapp.config;

import com.company.platform.ratelimit.config.RateLimitProperties;
import io.github.bucket4j.distributed.ExpirationAfterWriteStrategy;
import io.github.bucket4j.distributed.proxy.ProxyManager;
import io.github.bucket4j.redis.lettuce.cas.LettuceBasedProxyManager;
import io.lettuce.core.RedisClient;
import io.lettuce.core.api.StatefulRedisConnection;
import io.lettuce.core.api.async.RedisAsyncCommands;
import io.lettuce.core.codec.ByteArrayCodec;
import io.lettuce.core.codec.RedisCodec;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

import java.time.Duration;

/**
 * Redis configuration for rate limiting.
 * Provides ProxyManager bean required by rate-limit-starter.
 * 
 * TTL Strategy:
 * - Dynamically calculates TTL based on configured refill rates
 * - Formula: TTL = max(maxRefillDuration * 2, minimumTTL)
 * - For /min rates: 60s * 2 = 120 seconds TTL
 * - Prevents unnecessary Redis memory usage
 */
@Configuration
public class RedisConfiguration {
    
    private static final Logger log = LoggerFactory.getLogger(RedisConfiguration.class);
    
    @Value("${spring.redis.host:localhost}")
    private String redisHost;
    
    @Value("${spring.redis.port:6379}")
    private int redisPort;
    
    @Value("${rate-limiting.bucket.minimum-ttl-seconds:60}")
    private int minimumTtlSeconds;
    
    @Autowired(required = false)
    private RateLimitProperties rateLimitProperties;
    
    /**
     * Creates Redis client.
     */
    @Bean(destroyMethod = "shutdown")
    public RedisClient redisClient() {
        String redisUri = String.format("redis://%s:%d", redisHost, redisPort);
        log.info("Creating Redis client for: {}", redisUri);
        return RedisClient.create(redisUri);
    }
    
    /**
     * Creates stateful Redis connection with byte[]/byte[] codec for Bucket4j.
     */
    @Bean(destroyMethod = "close")
    public StatefulRedisConnection<byte[], byte[]> redisConnection(RedisClient redisClient) {
        RedisCodec<byte[], byte[]> codec = RedisCodec.of(ByteArrayCodec.INSTANCE, ByteArrayCodec.INSTANCE);
        log.info("Creating Redis connection with byte[]/byte[] codec");
        return redisClient.connect(codec);
    }
    
    /**
     * Creates ProxyManager for Bucket4j with Lettuce backend.
     * 
     * TTL Strategy:
     * - Applies formula: TTL = max(maxRefillDuration * 2, minimumTTL)
     * - For 1-minute refill: TTL = max(60s * 2, 60s) = 120 seconds
     * - Prevents wasting Redis memory with unnecessarily long TTLs
     */
    @Bean
    public ProxyManager<byte[]> proxyManager(StatefulRedisConnection<byte[], byte[]> connection) {
        log.info("Creating ProxyManager with Lettuce backend");
        RedisAsyncCommands<byte[], byte[]> asyncCommands = connection.async();
        
        // Calculate optimal TTL using the formula
        Duration ttl = calculateOptimalTtl();
        log.info("ProxyManager TTL set to: {} seconds ({})", ttl.getSeconds(), ttl);
        
        ExpirationAfterWriteStrategy expirationStrategy = 
            ExpirationAfterWriteStrategy.basedOnTimeForRefillingBucketUpToMax(ttl);
        
        return LettuceBasedProxyManager
            .builderFor(asyncCommands)
            .withExpirationStrategy(expirationStrategy)
            .build();
    }
    
    /**
     * Calculates optimal TTL: max(maxRefillDuration * 2, minimumTTL)
     */
    private Duration calculateOptimalTtl() {
        Duration maxRefillDuration = findMaxRefillDuration();
        
        // Apply formula
        Duration calculatedTtl = maxRefillDuration.multipliedBy(2);
        Duration minimumTtl = Duration.ofSeconds(minimumTtlSeconds);
        Duration optimalTtl = calculatedTtl.compareTo(minimumTtl) > 0 ? calculatedTtl : minimumTtl;
        
        log.info("TTL calculation: maxRefillDuration={}, calculatedTtl={} (2x), minimumTtl={}, final={}",
                maxRefillDuration, calculatedTtl, minimumTtl, optimalTtl);
        
        return optimalTtl;
    }
    
    /**
     * Finds the maximum refill duration from all configured rules.
     */
    private Duration findMaxRefillDuration() {
        if (rateLimitProperties == null) {
            log.warn("RateLimitProperties not available, using default 1 minute");
            return Duration.ofMinutes(1);
        }
        
        Duration max = Duration.ofMinutes(1); // Default
        
        // Check all rule types
        max = checkDuration(max, rateLimitProperties.getDefault());
        
        if (rateLimitProperties.getApis() != null) {
            for (var rule : rateLimitProperties.getApis().values()) {
                max = checkDuration(max, rule);
            }
        }
        
        if (rateLimitProperties.getClients() != null) {
            for (var rule : rateLimitProperties.getClients().values()) {
                max = checkDuration(max, rule);
            }
        }
        
        if (rateLimitProperties.getUsers() != null) {
            for (var rule : rateLimitProperties.getUsers().values()) {
                max = checkDuration(max, rule);
            }
        }
        
        if (rateLimitProperties.getIps() != null) {
            for (var rule : rateLimitProperties.getIps().values()) {
                max = checkDuration(max, rule);
            }
        }
        
        return max;
    }
    
    /**
     * Checks a rule's refill rate and returns the maximum duration.
     */
    private Duration checkDuration(Duration currentMax, Object rule) {
        if (rule == null) return currentMax;
        
        String refillRate = null;
        try {
            // Use reflection to get refillRate from any rule type
            refillRate = (String) rule.getClass().getMethod("getRefillRate").invoke(rule);
        } catch (Exception e) {
            log.debug("Could not get refillRate from rule: {}", e.getMessage());
            return currentMax;
        }
        
        if (refillRate == null) return currentMax;
        
        Duration duration = parseRefillRateToDuration(refillRate);
        return duration.compareTo(currentMax) > 0 ? duration : currentMax;
    }
    
    /**
     * Parses refill rate string to Duration.
     * Supports: "10/min", "100/hour", "1000/day", "5/sec"
     */
    private Duration parseRefillRateToDuration(String refillRate) {
        if (refillRate == null || refillRate.trim().isEmpty()) {
            return Duration.ofMinutes(1);
        }
        
        String normalized = refillRate.trim().toLowerCase();
        String[] parts = normalized.split("/");
        
        if (parts.length != 2) {
            log.warn("Invalid refill rate format: {}, using 1 minute", refillRate);
            return Duration.ofMinutes(1);
        }
        
        String unit = parts[1].trim();
        
        switch (unit) {
            case "sec":
            case "second":
            case "seconds":
                return Duration.ofSeconds(1);
                
            case "min":
            case "minute":
            case "minutes":
                return Duration.ofMinutes(1);
                
            case "hour":
            case "hours":
                return Duration.ofHours(1);
                
            case "day":
            case "days":
                return Duration.ofDays(1);
                
            default:
                log.warn("Unknown time unit: {}, using 1 minute", refillRate);
                return Duration.ofMinutes(1);
        }
    }
}
