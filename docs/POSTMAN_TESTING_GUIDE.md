# Rate Limiting - Postman Testing Guide

## Prerequisites

1. **Start the test app:**
   ```bash
   cd rate-limit-test-app
   mvn spring-boot:run
   ```

2. **Verify app is running:**
   ```
   GET http://localhost:8081/actuator/health
   Expected: {"status":"UP"}
   ```

3. **Clear Redis before each test:**
   ```bash
   redis-cli FLUSHALL
   ```

---

## 📋 Test Scenarios

### Test 1: Basic API Rate Limiting ⭐

**Scenario:** `/api/orders` has a limit of 5 requests/minute

**Steps:**
1. Send 6 requests to `GET http://localhost:8081/api/orders`
2. No headers needed

**Expected Results:**
- Requests 1-5: `200 OK` ✅
- Request 6: `429 Too Many Requests` ❌
- Response headers on all requests:
  ```
  X-RateLimit-Limit: 5
  X-RateLimit-Remaining: 4, 3, 2, 1, 0, 0
  ```

**Postman Setup:**
```
Method: GET
URL: http://localhost:8081/api/orders
Headers: (none)
```

**How to test:**
- Click "Send" 6 times manually
- Observe status codes: 200, 200, 200, 200, 200, 429

---

### Test 2: Client-Based Rate Limiting (Premium) ⭐⭐

**Scenario:** Premium clients get 100 requests/minute

**Steps:**
1. Send 102 requests to `GET http://localhost:8081/api/hello`
2. Add header: `X-Client-Id: premium-client`

**Expected Results:**
- Requests 1-100: `200 OK` ✅
- Requests 101-102: `429 Too Many Requests` ❌

**Postman Setup:**
```
Method: GET
URL: http://localhost:8081/api/hello
Headers:
  X-Client-Id: premium-client
```

**Tip:** Use Postman Runner to send 102 iterations

---

### Test 3: Client-Based Rate Limiting (Basic) ⭐⭐

**Scenario:** Basic clients get 10 requests/minute

**Steps:**
1. Clear Redis: `redis-cli FLUSHALL`
2. Send 12 requests to `GET http://localhost:8081/api/hello`
3. Add header: `X-Client-Id: basic-client`

**Expected Results:**
- Requests 1-10: `200 OK` ✅
- Requests 11-12: `429 Too Many Requests` ❌

**Postman Setup:**
```
Method: GET
URL: http://localhost:8081/api/hello
Headers:
  X-Client-Id: basic-client
```

---

### Test 4: User-Based Rate Limiting ⭐⭐

**Scenario:** Regular users get 30 requests/minute

**Steps:**
1. Clear Redis: `redis-cli FLUSHALL`
2. Send 32 requests to `GET http://localhost:8081/api/hello`
3. Add header: `X-User-Id: user123`

**Expected Results:**
- Requests 1-30: `200 OK` ✅
- Requests 31-32: `429 Too Many Requests` ❌

**Postman Setup:**
```
Method: GET
URL: http://localhost:8081/api/hello
Headers:
  X-User-Id: user123
```

---

### Test 5: IP-Based Rate Limiting ⭐⭐

**Scenario:** All IPs get 20 requests/minute

**Steps:**
1. Clear Redis: `redis-cli FLUSHALL`
2. Send 22 requests to `GET http://localhost:8081/api/hello`
3. Add header: `X-Forwarded-For: 192.168.1.100`

**Expected Results:**
- Requests 1-20: `200 OK` ✅
- Requests 21-22: `429 Too Many Requests` ❌

**Postman Setup:**
```
Method: GET
URL: http://localhost:8081/api/hello
Headers:
  X-Forwarded-For: 192.168.1.100
```

---

### Test 6: Rule Priority (API > CLIENT) ⭐⭐⭐

**Scenario:** API rules take precedence over CLIENT rules

**Setup:**
- `/api/orders` has API limit: 5/min
- `premium-client` has CLIENT limit: 100/min
- Expected: API rule wins (lower limit applies)

**Steps:**
1. Clear Redis: `redis-cli FLUSHALL`
2. Send 7 requests to `GET http://localhost:8081/api/orders`
3. Add header: `X-Client-Id: premium-client`

**Expected Results:**
- Requests 1-5: `200 OK` ✅ (API rule: 5/min)
- Requests 6-7: `429 Too Many Requests` ❌
- NOT 100 requests (would be if CLIENT rule applied)

**Postman Setup:**
```
Method: GET
URL: http://localhost:8081/api/orders
Headers:
  X-Client-Id: premium-client
```

**Why this matters:**
This proves that API-specific limits override client limits, which is critical for protecting expensive endpoints.

---

### Test 7: Skip Paths (Health Check) ⭐

**Scenario:** Health check endpoints should NEVER be rate limited

**Steps:**
1. Send 100 requests to `GET http://localhost:8081/actuator/health`
2. No headers needed

**Expected Results:**
- ALL 100 requests: `200 OK` ✅
- NO rate limiting applied

**Postman Setup:**
```
Method: GET
URL: http://localhost:8081/actuator/health
Headers: (none)
```

**Use Postman Runner:** 100 iterations, all should succeed

---

### Test 8: Refill Mechanism ⭐⭐⭐

**Scenario:** Tokens refill after the time window

**Steps:**
1. Clear Redis: `redis-cli FLUSHALL`
2. Send 6 requests to `GET http://localhost:8081/api/orders` (limit: 5/min)
3. Requests 1-5 should succeed, request 6 should fail
4. **Wait 61 seconds** ⏱️
5. Send request 7

**Expected Results:**
- Requests 1-5: `200 OK` ✅
- Request 6: `429 Too Many Requests` ❌
- **After 61 seconds:**
- Request 7: `200 OK` ✅ (bucket refilled!)

**Postman Setup:**
```
Method: GET
URL: http://localhost:8081/api/orders
Headers: (none)
```

---

### Test 9: Different IPs Get Separate Buckets ⭐⭐

**Scenario:** Each IP address has its own rate limit bucket

**Steps:**
1. Clear Redis: `redis-cli FLUSHALL`
2. Send 22 requests with `X-Forwarded-For: 192.168.1.1`
3. Then send 22 requests with `X-Forwarded-For: 192.168.1.2`

**Expected Results:**

**IP 192.168.1.1:**
- Requests 1-20: `200 OK` ✅
- Requests 21-22: `429 Too Many Requests` ❌

**IP 192.168.1.2 (fresh bucket):**
- Requests 1-20: `200 OK` ✅
- Requests 21-22: `429 Too Many Requests` ❌

**Postman Setup:**
```
# Test 1
Method: GET
URL: http://localhost:8081/api/hello
Headers:
  X-Forwarded-For: 192.168.1.1

# Test 2 (separate)
Method: GET
URL: http://localhost:8081/api/hello
Headers:
  X-Forwarded-For: 192.168.1.2
```

---

### Test 10: POST vs GET Different Methods ⭐

**Scenario:** Different HTTP methods can have different limits

**Steps:**
1. Clear Redis: `redis-cli FLUSHALL`
2. Send 6 GET requests to `/api/orders`
3. Send 1 POST request to `/api/orders`

**Expected Results:**
- GET requests 1-5: `200 OK` ✅
- GET request 6: `429 Too Many Requests` ❌
- POST request 1: `200 OK` ✅ (separate bucket!)

**Postman Setup:**
```
# GET Test
Method: GET
URL: http://localhost:8081/api/orders

# POST Test  
Method: POST
URL: http://localhost:8081/api/orders
Body (raw JSON):
{
  "item": "test-product",
  "quantity": 1
}
```

---

### Test 11: Metrics Verification ⭐⭐

**Scenario:** Verify metrics are being published

**Steps:**
1. Clear Redis and send some rate-limited requests
2. Check metrics endpoint

**Postman Setup:**
```
Method: GET
URL: http://localhost:8081/actuator/metrics/rate_limit.allowed

Method: GET
URL: http://localhost:8081/actuator/metrics/rate_limit.blocked
```

**Expected Results:**
```json
{
  "name": "rate_limit.allowed",
  "measurements": [
    {"statistic": "COUNT", "value": 25.0}
  ],
  "availableTags": [
    {"tag": "rule_type", "values": ["API", "CLIENT", "USER", "IP"]},
    {"tag": "decision", "values": ["allowed"]}
  ]
}
```

---

### Test 12: Default Fallback Rule ⭐

**Scenario:** Unknown clients use default "all" rule (50/min)

**Steps:**
1. Clear Redis: `redis-cli FLUSHALL`
2. Send 52 requests to `GET http://localhost:8081/api/hello`
3. Add header: `X-Client-Id: unknown-random-client-xyz`

**Expected Results:**
- Requests 1-50: `200 OK` ✅ (uses "all" = 50/min)
- Requests 51-52: `429 Too Many Requests` ❌

**Postman Setup:**
```
Method: GET
URL: http://localhost:8081/api/hello
Headers:
  X-Client-Id: unknown-random-client-xyz
```

---

### Test 13: Response Headers Verification ⭐

**Scenario:** Check rate limit headers in response

**Steps:**
1. Clear Redis: `redis-cli FLUSHALL`
2. Send 1 request to `GET http://localhost:8081/api/orders`
3. Check response headers

**Expected Headers:**
```
X-RateLimit-Limit: 5
X-RateLimit-Remaining: 4
```

**After 5 requests:**
```
X-RateLimit-Limit: 5
X-RateLimit-Remaining: 0
```

**On 6th request (429):**
```
X-RateLimit-Limit: 5
X-RateLimit-Remaining: 0
Retry-After: 60
```

---

## 🚀 Postman Collection Template

Create a new collection in Postman with these requests:

### Folder 1: Basic Tests
1. Health Check (no rate limit)
2. Orders API (5/min limit)
3. Users API (20/min limit)

### Folder 2: Client Tests
4. Premium Client (100/min)
5. Basic Client (10/min)
6. Unknown Client (50/min default)

### Folder 3: User Tests
7. Regular User (30/min)
8. Admin User (1000/min)

### Folder 4: Priority Tests
9. API Priority over CLIENT
10. Different IPs separate buckets

### Folder 5: Metrics
11. Get allowed metrics
12. Get blocked metrics

---

## 📊 How to Use Postman Runner

For tests requiring many requests:

1. **Create Collection** with your test
2. **Click "Run" → Runner**
3. **Set Iterations:** 100 (or as needed)
4. **Set Delay:** 0ms (for concurrency test) or 100ms (for sequential)
5. **Click "Run"**
6. **Check Results:**
   - First N should be green (200)
   - Rest should be red (429)

---

## 🎯 Quick Test Checklist

Run these in order:

- [ ] Test 1: Basic API limit (5 requests)
- [ ] Test 2: Premium client (100 requests)
- [ ] Test 3: Basic client (10 requests)
- [ ] Test 6: Rule priority (API wins)
- [ ] Test 7: Skip paths (health check)
- [ ] Test 8: Refill after 61 seconds
- [ ] Test 12: Unknown client fallback

---

## 💡 Pro Tips

1. **Clear Redis between tests:**
   ```bash
   redis-cli FLUSHALL
   ```

2. **Monitor Redis keys:**
   ```bash
   redis-cli KEYS "*"
   ```

3. **Check app logs:**
   ```bash
   tail -f /tmp/app.log | grep "Matched rule"
   ```

4. **Use Postman variables:**
   ```javascript
   pm.environment.set("base_url", "http://localhost:8081");
   ```

5. **Add test scripts:**
   ```javascript
   pm.test("Status is 200 or 429", function() {
       pm.expect([200, 429]).to.include(pm.response.code);
   });
   
   pm.test("Has rate limit headers", function() {
       pm.response.to.have.header("X-RateLimit-Limit");
       pm.response.to.have.header("X-RateLimit-Remaining");
   });
   ```

---

## 🐛 Troubleshooting

**Issue:** All requests return 200, no rate limiting

**Solution:**
- Check if rate-limiting is enabled in `application.yml`
- Verify Redis is running: `redis-cli ping`
- Check app logs for errors

**Issue:** Getting 429 immediately

**Solution:**
- Clear Redis: `redis-cli FLUSHALL`
- Check if another test left buckets full

**Issue:** Different results than expected

**Solution:**
- Verify YAML configuration order (specific before "all")
- Check which rule is matching in logs
- Ensure no other apps are using port 8081

---

**Happy Testing!** 🎉

If you find any issues, check:
1. Redis is running
2. App is on latest code
3. YAML has specific rules before "all" wildcards
