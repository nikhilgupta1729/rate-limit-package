# Rate Limit Test Application - Testing Instructions

## Prerequisites

1. **Redis Running**
   ```bash
   # Using Docker (recommended)
   docker run -d --name redis-test -p 6379:6379 redis:7-alpine
   
   # Or using Homebrew (Mac)
   brew services start redis
   ```

2. **Build the Starter**
   ```bash
   cd ../rate-limit-starter
   mvn clean install
   ```

3. **Build the Test App**
   ```bash
   cd ../rate-limit-test-app
   mvn clean package
   ```

4. **Run the Test App**
   ```bash
   mvn spring-boot:run
   
   # Or run the JAR
   java -jar target/rate-limit-test-app-1.0.0-SNAPSHOT.jar
   ```

## Test Scenarios

### Test 1: Default Rate Limit (10 requests/min)

Hit the `/api/hello` endpoint 15 times quickly:

```bash
# Should succeed for first 10 requests, then get 429
for i in {1..15}; do
  echo "Request $i:"
  curl -i http://localhost:8080/api/hello
  echo ""
done
```

**Expected:**
- Requests 1-10: **200 OK** with response
- Requests 11-15: **429 Too Many Requests**

**Check Headers:**
```bash
curl -i http://localhost:8080/api/hello
```

Look for:
- `X-RateLimit-Limit: 10`
- `X-RateLimit-Remaining: 9` (decreases with each request)
- `Retry-After: 60` (when rate limited)

### Test 2: API-Specific Rate Limit (5 requests/min for /api/orders)

```bash
# Should succeed for first 5 requests, then get 429
for i in {1..10}; do
  echo "Request $i to /api/orders:"
  curl -i http://localhost:8080/api/orders
  echo ""
done
```

**Expected:**
- Requests 1-5: **200 OK**
- Requests 6-10: **429 Too Many Requests**

### Test 3: Client-Specific Rate Limit (Premium Client)

Premium client should get 100 requests/min:

```bash
# With premium client header
for i in {1..15}; do
  echo "Request $i with Premium Client:"
  curl -i -H "X-Client-Id: premium-client" http://localhost:8080/api/hello
  echo ""
done
```

**Expected:**
- All 15 requests: **200 OK** (premium client has higher limit)

### Test 4: Client-Specific Rate Limit (Basic Client)

Basic client should get 10 requests/min:

```bash
# With basic client header
for i in {1..15}; do
  echo "Request $i with Basic Client:"
  curl -i -H "X-Client-Id: basic-client" http://localhost:8080/api/hello
  echo ""
done
```

**Expected:**
- Requests 1-10: **200 OK**
- Requests 11-15: **429 Too Many Requests**

### Test 5: User-Specific Rate Limit (Admin User)

Admin user should get 1000 requests/min:

```bash
# With admin user header
for i in {1..20}; do
  echo "Request $i with Admin User:"
  curl -i -H "X-User-Id: admin" http://localhost:8080/api/hello
  echo ""
done
```

**Expected:**
- All 20 requests: **200 OK** (admin has very high limit)

### Test 6: Rule Priority (CLIENT > API)

Client rule should override API rule:

```bash
# Premium client hitting limited API
for i in {1..10}; do
  echo "Request $i - Premium client to /api/orders:"
  curl -i -H "X-Client-Id: premium-client" http://localhost:8080/api/orders
  echo ""
done
```

**Expected:**
- All 10 requests: **200 OK** (CLIENT rule takes priority over API rule)

### Test 7: Monitor Mode (No Blocking)

Change config to MONITOR mode:

1. Stop the application
2. Edit `application.yml`: `mode: MONITOR`
3. Restart the application

```bash
# Make many requests quickly
for i in {1..20}; do
  echo "Request $i in MONITOR mode:"
  curl http://localhost:8080/api/hello
  echo ""
done
```

**Expected:**
- All 20 requests: **200 OK** (violations logged but not blocked)
- Check logs for warnings: "MONITOR MODE - Rate limit exceeded (but allowing)"

### Test 8: Different HTTP Methods

```bash
# POST to /api/orders (uses same rate limit as GET)
for i in {1..8}; do
  echo "POST Request $i:"
  curl -i -X POST http://localhost:8080/api/orders \
    -H "Content-Type: application/json" \
    -d '{"item":"test"}'
  echo ""
done
```

### Test 9: Check Metrics

View rate limiting metrics:

```bash
curl http://localhost:8080/actuator/metrics | jq '.names | map(select(. | startswith("rate_limit")))'
```

View specific metric:

```bash
curl http://localhost:8080/actuator/metrics/rate_limit.allowed
curl http://localhost:8080/actuator/metrics/rate_limit.blocked
```

### Test 10: Redis Verification

Check Redis keys created by rate limiter:

```bash
# Connect to Redis
redis-cli

# List all keys (should see rate limit keys)
KEYS *

# Example keys:
# rate-limit-test-app:API:/api/orders
# rate-limit-test-app:CLIENT:premium-client
# rate-limit-test-app:DEFAULT:all

# Check bucket data
GET rate-limit-test-app:API:/api/orders

# Exit Redis CLI
exit
```

## Expected 429 Response

When rate limited, you should see:

```
HTTP/1.1 429 
X-RateLimit-Limit: 10
X-RateLimit-Remaining: 0
Retry-After: 60
Content-Type: application/json

{
  "error": "Rate limit exceeded",
  "retryAfter": 60,
  "message": "Too many requests. Please try again later."
}
```

## Troubleshooting

### Redis Not Running
```
Error: Cannot connect to Redis
Solution: Start Redis (see Prerequisites)
```

### Rate Limit Not Working
```
Check logs for:
- "Rate Limit Starter auto-configuration initialized"
- "Registering RateLimitFilter bean"
- "Rate limit configuration validated successfully"
```

### All Requests Passing
```
Check application.yml:
- rateLimiting.enabled: true
- rateLimiting.mode: ENFORCE (not MONITOR)
```

## Success Criteria

✅ Default rule: 10 req/min enforced  
✅ API-specific rules: work correctly  
✅ Client-specific rules: work correctly  
✅ User-specific rules: work correctly  
✅ Rule priority: CLIENT > API > USER > IP > DEFAULT  
✅ Monitor mode: logs but doesn't block  
✅ 429 responses: correct headers and body  
✅ Metrics: published to actuator  
✅ Redis keys: correct format  

**If all tests pass, the rate-limit-starter is production-ready!** ✅
