package com.example.testapp.controller;

import org.springframework.web.bind.annotation.*;

import java.time.LocalDateTime;
import java.util.HashMap;
import java.util.Map;

/**
 * Simple test controller to verify rate limiting.
 */
@RestController
@RequestMapping("/api")
public class TestController {
    
    /**
     * Basic endpoint to test rate limiting.
     */
    @GetMapping("/hello")
    public Map<String, Object> hello() {
        Map<String, Object> response = new HashMap<>();
        response.put("message", "Hello! Rate limiting is working.");
        response.put("timestamp", LocalDateTime.now().toString());
        return response;
    }
    
    /**
     * Orders endpoint - can have different rate limit.
     */
    @GetMapping("/orders")
    public Map<String, Object> getOrders() {
        Map<String, Object> response = new HashMap<>();
        response.put("orders", new String[]{"order-1", "order-2", "order-3"});
        response.put("timestamp", LocalDateTime.now().toString());
        return response;
    }
    
    /**
     * POST endpoint to test different HTTP methods.
     */
    @PostMapping("/orders")
    public Map<String, Object> createOrder(@RequestBody(required = false) Map<String, Object> orderData) {
        Map<String, Object> response = new HashMap<>();
        response.put("message", "Order created");
        response.put("orderId", "ORD-" + System.currentTimeMillis());
        response.put("timestamp", LocalDateTime.now().toString());
        return response;
    }
    
    /**
     * Users endpoint - can have different rate limit.
     */
    @GetMapping("/users")
    public Map<String, Object> getUsers() {
        Map<String, Object> response = new HashMap<>();
        response.put("users", new String[]{"user-1", "user-2", "user-3"});
        response.put("timestamp", LocalDateTime.now().toString());
        return response;
    }
    
    /**
     * Health check endpoint (not rate limited).
     */
    @GetMapping("/health")
    public Map<String, Object> health() {
        Map<String, Object> response = new HashMap<>();
        response.put("status", "UP");
        response.put("timestamp", LocalDateTime.now().toString());
        return response;
    }
}
