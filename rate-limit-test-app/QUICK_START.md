# Quick Start - Test Rate Limiting

## Step 1: Start Redis (Already Running ✅)

You mentioned Redis is running in another terminal. Verify:
```bash
redis-cli ping
# Should return: PONG
```

## Step 2: Run the Test App

In the current terminal:
```bash
cd /Users/nikhil.gupta_int/Desktop/central_platform/rate-limit-test-app
mvn spring-boot:run
```

Wait for the app to start. Look for:
```
Rate Limit Starter auto-configuration initialized
Rate limit configuration validated successfully
Started RateLimitTestApplication in X seconds
```

## Step 3: Test with curl (In a NEW Terminal)

### Test 1: Verify Rate Limiting Works

```bash
# Hit endpoint 15 times - should get 429 after 10th request
for i in {1..15}; do 
  echo "Request $i:"
  curl -w "\nHTTP Status: %{http_code}\n\n" http://localhost:8080/api/hello
  sleep 0.3
done
```

**Expected Result:**
- Requests 1-10: `HTTP Status: 200` ✅
- Requests 11-15: `HTTP Status: 429` ❌ with error message

### Test 2: Check Rate Limit Headers

```bash
curl -i http://localhost:8080/api/hello
```

**Look for headers:**
```
X-RateLimit-Limit: 10
X-RateLimit-Remaining: 9
```

### Test 3: Verify 429 Response

Make requests until you hit the limit, then check the response:

```bash
curl -i http://localhost:8080/api/hello
```

**When rate limited, you should see:**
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

### Test 4: Premium Client (Higher Limit)

```bash
# Premium client should get 100 req/min
for i in {1..15}; do 
  echo -n "Request $i: "
  curl -s -w "%{http_code}\n" -H "X-Client-Id: premium-client" http://localhost:8080/api/hello > /dev/null
done
```

**Expected:** All 15 requests return `200` ✅

### Test 5: API-Specific Limit

```bash
# /api/orders has limit of 5/min
for i in {1..8}; do 
  echo -n "Request $i: "
  curl -s -w "%{http_code}\n" http://localhost:8080/api/orders > /dev/null
done
```

**Expected:**
- Requests 1-5: `200` ✅
- Requests 6-8: `429` ❌

### Test 6: Check Metrics

```bash
# View available metrics
curl -s http://localhost:8080/actuator/metrics | grep -o '"rate_limit[^"]*"'

# View specific metrics
curl -s http://localhost:8080/actuator/metrics/rate_limit.allowed
curl -s http://localhost:8080/actuator/metrics/rate_limit.blocked
```

### Test 7: Check Redis Keys

In your Redis terminal:
```bash
redis-cli

# List all keys
KEYS *

# Should see keys like:
# rate-limit-test-app:API:/api/orders
# rate-limit-test-app:CLIENT:premium-client
# rate-limit-test-app:DEFAULT:all

# Exit
exit
```

## Success Criteria

✅ **Default limit enforced**: 10 requests/min  
✅ **429 response**: Correct status code and body  
✅ **Headers present**: X-RateLimit-Limit and X-RateLimit-Remaining  
✅ **Client rules work**: Premium client has higher limit  
✅ **API rules work**: /api/orders has lower limit (5/min)  
✅ **Metrics published**: Visible in actuator  
✅ **Redis keys**: Correct format (serviceName:type:identifier)  

## If Something Goes Wrong

**App won't start:**
- Check Redis is running: `redis-cli ping`
- Check port 8080 is free: `lsof -i :8080`

**No rate limiting:**
- Check logs for "Rate Limit Starter auto-configuration initialized"
- Verify application.yml has `rateLimiting.enabled: true`
- Verify mode is `ENFORCE` (not `MONITOR`)

**All requests return 200:**
- Wait 60 seconds for buckets to refill
- Try a different endpoint

## Quick One-Liner Tests

```bash
# Should get 429 after 10 requests
for i in {1..15}; do curl -s -o /dev/null -w "Request $i: %{http_code}\n" http://localhost:8080/api/hello; done

# Premium client - all should succeed
for i in {1..15}; do curl -s -o /dev/null -w "Request $i: %{http_code}\n" -H "X-Client-Id: premium-client" http://localhost:8080/api/hello; done

# API limit - should get 429 after 5
for i in {1..8}; do curl -s -o /dev/null -w "Request $i: %{http_code}\n" http://localhost:8080/api/orders; done
```

**If you see 429 responses, congratulations! Rate limiting is working! 🎉**
