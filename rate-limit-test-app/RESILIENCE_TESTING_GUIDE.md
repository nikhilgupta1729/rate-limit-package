# Redis Failure & Resilience Testing Guide

## Overview

This guide provides comprehensive instructions for testing Redis failure scenarios and resilience mechanisms in the rate-limiting system.

## Prerequisites

- Docker (for running Redis)
- Maven
- The test application running
- curl or similar HTTP client

---

## Test Suite 1: Redis Down - Fail-Open Mode

### Setup
```bash
# 1. Start test application with fail-open enabled
cd rate-limit-test-app

# 2. Edit application.yml to ensure:
# rate-limiting.fail-open: true
# rate-limiting.local-bucket.enabled: true

# 3. Start Redis
docker run -d --name redis-test -p 6379:6379 redis:7-alpine

# 4. Start application
mvn spring-boot:run
```

### Test Steps

#### Step 1: Verify Normal Operation
```bash
# Make requests - should work normally
for i in {1..5}; do
  curl -i http://localhost:8080/test/api
  echo "Request $i completed"
done

# Expected: First 5 requests succeed (200 OK)
# 6th request should be rate limited (429)
curl -i http://localhost:8080/test/api
# Expected: 429 Too Many Requests
```

#### Step 2: Stop Redis
```bash
# Stop Redis to simulate failure
docker stop redis-test

echo "Redis stopped - simulating failure"
```

#### Step 3: Verify Fail-Open Behavior
```bash
# Make requests with Redis down
for i in {1..10}; do
  curl -s -o /dev/null -w "Request $i: HTTP %{http_code}\n" http://localhost:8080/test/api
  sleep 0.5
done

# Expected: All requests return 200 OK (fail-open allows them)
```

#### Step 4: Check Logs
```bash
# Check application logs for error messages
# Expected log entries:
# - "Error consuming token from bucket"
# - "Fail-open mode: Allowing request despite error"
# - Redis connection errors
```

#### Step 5: Restart Redis and Verify Recovery
```bash
# Restart Redis
docker start redis-test
sleep 2

# Make requests
for i in {1..6}; do
  curl -s -o /dev/null -w "Request $i: HTTP %{http_code}\n" http://localhost:8080/test/api
  sleep 0.5
done

# Expected: First 5 succeed (200), 6th is rate limited (429)
```

### Cleanup
```bash
docker stop redis-test
docker rm redis-test
```

---

## Test Suite 2: Redis Down - Fail-Closed Mode

### Setup
```bash
# 1. Edit application.yml:
# rate-limiting.fail-open: false  # CRITICAL: Set to false
# rate-limiting.local-bucket.enabled: true

# 2. Restart application
mvn spring-boot:run

# 3. Start Redis
docker run -d --name redis-test -p 6379:6379 redis:7-alpine
```

### Test Steps

#### Step 1: Verify Normal Operation
```bash
# Make requests - should work normally
for i in {1..3}; do
  curl -s -o /dev/null -w "Request $i: HTTP %{http_code}\n" http://localhost:8080/test/api
done

# Expected: 200 OK for each
```

#### Step 2: Stop Redis
```bash
# Stop Redis
docker stop redis-test
echo "Redis stopped - testing fail-closed behavior"
```

#### Step 3: Verify Fail-Closed Behavior
```bash
# Make requests with Redis down
for i in {1..5}; do
  curl -s -o /dev/null -w "Request $i: HTTP %{http_code}\n" http://localhost:8080/test/api
  sleep 0.5
done

# Expected: All requests return 503 Service Unavailable
```

#### Step 4: Check Logs
```bash
# Expected log entries:
# - "Error consuming token from bucket"
# - "Fail-closed mode: Blocking request due to error"
# - "Rate limiting service unavailable"
```

#### Step 5: Restart Redis and Verify Recovery
```bash
# Restart Redis
docker start redis-test
sleep 2

# Make requests
for i in {1..3}; do
  curl -s -o /dev/null -w "Request $i: HTTP %{http_code}\n" http://localhost:8080/test/api
  sleep 0.5
done

# Expected: 200 OK - system recovered
```

### Cleanup
```bash
docker stop redis-test
docker rm redis-test
```

---

## Test Suite 3: Local Bucket Resilience

### Setup
```bash
# 1. Edit application.yml:
# rate-limiting.fail-open: true
# rate-limiting.local-bucket.enabled: true
# rate-limiting.local-bucket.sync-interval-ms: 500
# rate-limiting.default-rule.capacity: 10

# 2. Restart application and Redis
docker run -d --name redis-test -p 6379:6379 redis:7-alpine
mvn spring-boot:run
```

### Test Steps

#### Step 1: Establish Local Bucket
```bash
# Make initial requests to establish local bucket
curl -i http://localhost:8080/test/api
echo "Local bucket established"
```

#### Step 2: Stop Redis Mid-Traffic
```bash
# Make a few requests
curl http://localhost:8080/test/api
curl http://localhost:8080/test/api

# Stop Redis
docker stop redis-test
echo "Redis stopped during active traffic"

# Continue making requests
curl http://localhost:8080/test/api
curl http://localhost:8080/test/api
curl http://localhost:8080/test/api

# Expected: Some requests served from local bucket, others fail-open
```

#### Step 3: Observe Local Bucket Behavior
```bash
# Monitor logs for:
# - "Request allowed by local bucket"
# - "Checking distributed bucket: key=..., needsSync=true"
# - "Fail-open mode: Allowing request despite error"
```

#### Step 4: Restart Redis
```bash
docker start redis-test
sleep 2

# System should recover automatically
curl http://localhost:8080/test/api
# Expected: 200 OK
```

### Cleanup
```bash
docker stop redis-test
docker rm redis-test
```

---

## Test Suite 4: High Redis Latency Simulation

### Setup
```bash
# Use toxiproxy to simulate Redis latency
docker run -d --name toxiproxy -p 8474:8474 -p 6380:6380 shopify/toxiproxy

# Create Redis proxy
curl -X POST http://localhost:8474/proxies \
  -H "Content-Type: application/json" \
  -d '{
    "name": "redis",
    "listen": "0.0.0.0:6380",
    "upstream": "host.docker.internal:6379",
    "enabled": true
  }'

# Start real Redis
docker run -d --name redis-real -p 6379:6379 redis:7-alpine

# Update application.yml to use port 6380
# spring.redis.port: 6380
```

### Test Steps

#### Step 1: Baseline (No Latency)
```bash
# Measure baseline performance
time for i in {1..20}; do
  curl -s http://localhost:8080/test/api > /dev/null
done

# Note the total time
```

#### Step 2: Add 200ms Latency to Redis
```bash
# Add latency to Redis proxy
curl -X POST http://localhost:8474/proxies/redis/toxics \
  -H "Content-Type: application/json" \
  -d '{
    "name": "latency",
    "type": "latency",
    "toxicity": 1.0,
    "attributes": {
      "latency": 200
    }
  }'

echo "200ms latency added to Redis"
```

#### Step 3: Test With Local Buckets Enabled
```bash
# Measure performance with local buckets
time for i in {1..20}; do
  curl -s http://localhost:8080/test/api > /dev/null
done

# Expected: Performance should be much better than 20 * 200ms = 4000ms
# Local buckets should absorb most traffic
```

#### Step 4: Test Without Local Buckets
```bash
# Disable local buckets in application.yml
# rate-limiting.local-bucket.enabled: false
# Restart application

time for i in {1..20}; do
  curl -s http://localhost:8080/test/api > /dev/null
done

# Expected: Much slower (close to 4000ms) - every request hits Redis
```

#### Step 5: Remove Latency
```bash
# Remove latency toxic
curl -X DELETE http://localhost:8474/proxies/redis/toxics/latency

# Verify performance returns to normal
time for i in {1..20}; do
  curl -s http://localhost:8080/test/api > /dev/null
done
```

### Cleanup
```bash
docker stop toxiproxy redis-real
docker rm toxiproxy redis-real
```

---

## Test Suite 5: Network Partition (Redis Unreachable)

### Setup
```bash
# Start Redis and application normally
docker run -d --name redis-test -p 6379:6379 redis:7-alpine
mvn spring-boot:run
```

### Test Steps

#### Step 1: Block Redis Port with Firewall
```bash
# On Linux/Mac:
# Create a network rule to drop Redis packets
sudo iptables -A OUTPUT -p tcp --dport 6379 -j DROP

# Make requests
for i in {1..5}; do
  curl -s -o /dev/null -w "Request $i: HTTP %{http_code}\n" http://localhost:8080/test/api
  sleep 0.5
done

# Expected behavior depends on fail-open/fail-closed setting
```

#### Step 2: Remove Firewall Rule
```bash
# Remove the rule
sudo iptables -D OUTPUT -p tcp --dport 6379 -j DROP

# Verify recovery
curl http://localhost:8080/test/api
```

### Alternative: Use Docker Network
```bash
# Disconnect Redis from network
docker network disconnect bridge redis-test

# Make requests - should fail-open or fail-closed
curl http://localhost:8080/test/api

# Reconnect
docker network connect bridge redis-test
```

---

## Test Suite 6: Redis Memory Full

### Setup
```bash
# Start Redis with very limited memory
docker run -d --name redis-test -p 6379:6379 \
  redis:7-alpine redis-server --maxmemory 1mb --maxmemory-policy allkeys-lru

mvn spring-boot:run
```

### Test Steps

#### Step 1: Fill Redis Memory
```bash
# Make many requests with different keys (different client IDs)
for i in {1..1000}; do
  curl -H "X-Client-Id: client-$i" http://localhost:8080/test/api
done
```

#### Step 2: Verify System Behavior
```bash
# System should handle Redis evictions gracefully
# Check logs for any errors
# Make normal requests
curl http://localhost:8080/test/api
# Expected: Should work (may recreate evicted buckets)
```

### Cleanup
```bash
docker stop redis-test
docker rm redis-test
```

---

## Verification Checklist

### Fail-Open Mode (fail-open: true)
- [ ] Normal operation: Requests rate limited correctly
- [ ] Redis down: All requests allowed (200 OK)
- [ ] Logs show: "Fail-open mode: Allowing request despite error"
- [ ] Recovery: Rate limiting resumes after Redis restart
- [ ] No 5xx errors during Redis outage

### Fail-Closed Mode (fail-open: false)
- [ ] Normal operation: Requests rate limited correctly
- [ ] Redis down: All requests blocked (503 Service Unavailable)
- [ ] Logs show: "Fail-closed mode: Blocking request due to error"
- [ ] Recovery: Normal operation after Redis restart
- [ ] Clear error messages to clients

### Local Bucket Resilience
- [ ] Local buckets created on first request
- [ ] Subsequent requests served from local cache
- [ ] Redis failure: Local buckets continue serving traffic
- [ ] Graceful degradation: Local → Fail-open
- [ ] Performance: 80-95% reduction in Redis calls

### High Latency Resilience
- [ ] With local buckets: Performance remains good
- [ ] Without local buckets: Performance degrades proportionally
- [ ] System doesn't crash or hang
- [ ] Requests complete within reasonable time
- [ ] Metrics show Redis latency impact

---

## Expected Behavior Summary

| Scenario | Fail-Open=true | Fail-Open=false | With Local Buckets |
|----------|---------------|-----------------|-------------------|
| Redis Healthy | Rate limited | Rate limited | Rate limited |
| Redis Down | Allow all (200) | Block all (503) | Allow from local, then fail-open/closed |
| Redis Slow | Slow responses | Slow responses | Fast (local cache) |
| Redis Recovers | Resume normal | Resume normal | Resume normal |

---

## Monitoring During Tests

### Application Logs
Watch for these key messages:
```bash
tail -f logs/application.log | grep -E "fail-open|fail-closed|local bucket|Redis error"
```

### Metrics to Monitor
- `rate_limit_requests_allowed_total` - Should increase
- `rate_limit_requests_blocked_total` - Should increase when limited
- `rate_limit_monitor_violations_total` - Monitor mode violations
- `rate_limit_redis_errors_total` - Should increase during Redis failures

### Redis Monitoring
```bash
# Monitor Redis commands
docker exec -it redis-test redis-cli MONITOR

# Check Redis info
docker exec -it redis-test redis-cli INFO
```

---

## Troubleshooting

### Issue: Requests still failing with fail-open enabled
**Solution:** Check that `rate-limiting.fail-open=true` is set correctly in application.yml

### Issue: Local buckets not working
**Solution:** Verify `rate-limiting.local-bucket.enabled=true` and check logs for local bucket creation

### Issue: System not recovering after Redis restart
**Solution:** Clear local buckets or restart application; check Redis connectivity

### Issue: Too many Redis errors
**Solution:** Increase timeout values, check network stability, consider Redis cluster

---

## Production Recommendations

Based on testing results:

1. **High Availability Systems**: Use `fail-open: true`
2. **Security-Critical Systems**: Use `fail-open: false`
3. **High Throughput**: Always enable local buckets
4. **Redis Setup**: Use Redis Cluster or Sentinel for HA
5. **Monitoring**: Set up alerts for Redis failures
6. **Timeouts**: Configure appropriate Redis client timeouts
7. **Connection Pooling**: Use connection pools for better performance
8. **Graceful Degradation**: Test fail-over scenarios regularly

---

## Automated Test Execution

To run the automated resilience tests:

```bash
# Run Redis failure tests
mvn test -Dtest=RedisFailureResilienceTest

# Run Redis latency tests
mvn test -Dtest=RedisLatencyResilienceTest

# Run all resilience tests
mvn test -Dtest="*Resilience*"
```

---

## Additional Resources

- [Bucket4j Documentation](https://bucket4j.com/)
- [Redis High Availability Guide](https://redis.io/docs/management/sentinel/)
- [Toxiproxy for Testing](https://github.com/Shopify/toxiproxy)
- [Chaos Engineering Principles](https://principlesofchaos.org/)
