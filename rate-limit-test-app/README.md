# Rate Limit Test Application

Test application to verify the `rate-limit-starter` functionality.

## Quick Start

### 1. Start Redis

```bash
# Using Docker (recommended)
docker run -d --name redis-test -p 6379:6379 redis:7-alpine

# Or using Homebrew (Mac)
brew services start redis
```

### 2. Build the Starter

```bash
cd ../rate-limit-starter
mvn clean install
```

### 3. Run the Test App

```bash
cd ../rate-limit-test-app
mvn spring-boot:run
```

## Quick Test Commands

### Test Default Rate Limit (10 requests/min)

```bash
# Hit endpoint 15 times - should get 429 after 10th request
for i in {1..15}; do curl -w "\nStatus: %{http_code}\n" http://localhost:8080/api/hello; done
```

### Test with Premium Client (100 requests/min)

```bash
# All requests should succeed
for i in {1..15}; do curl -w "\nStatus: %{http_code}\n" -H "X-Client-Id: premium-client" http://localhost:8080/api/hello; done
```

### Test API-Specific Limit (/api/orders = 5 requests/min)

```bash
# Should get 429 after 5th request
for i in {1..10}; do curl -w "\nStatus: %{http_code}\n" http://localhost:8080/api/orders; done
```

### Check Rate Limit Headers

```bash
curl -i http://localhost:8080/api/hello
```

Look for:
- `X-RateLimit-Limit: 10`
- `X-RateLimit-Remaining: 9`

### View Metrics

```bash
# List rate limit metrics
curl http://localhost:8080/actuator/metrics | grep rate_limit

# View allowed requests
curl http://localhost:8080/actuator/metrics/rate_limit.allowed

# View blocked requests
curl http://localhost:8080/actuator/metrics/rate_limit.blocked
```

## Configuration

Edit `src/main/resources/application.yml` to customize:

- **Mode**: `ENFORCE` (block) or `MONITOR` (log only)
- **Default Rule**: Fallback rate limit
- **API Rules**: Endpoint-specific limits
- **Client Rules**: Client ID-specific limits
- **User Rules**: User ID-specific limits
- **IP Rules**: IP-specific limits

## Expected Results

✅ **Success**: First N requests return 200 OK  
❌ **Rate Limited**: Subsequent requests return 429  
📊 **Headers**: X-RateLimit-Limit and X-RateLimit-Remaining  
⏱️ **Retry-After**: Seconds until tokens refill  

## Endpoints

- `GET /api/hello` - Basic endpoint (default: 10/min)
- `GET /api/orders` - Orders endpoint (5/min)
- `GET /api/users` - Users endpoint (20/min)
- `POST /api/orders` - Create order (5/min)
- `GET /api/health` - Health check (not rate limited)

## Full Testing Guide

See [TEST_INSTRUCTIONS.md](TEST_INSTRUCTIONS.md) for comprehensive test scenarios.

## Troubleshooting

**Issue**: Can't connect to Redis  
**Solution**: Ensure Redis is running on localhost:6379

**Issue**: Rate limiting not working  
**Solution**: Check logs for "Rate Limit Starter auto-configuration initialized"

**Issue**: All requests pass through  
**Solution**: Verify `rateLimiting.mode: ENFORCE` (not MONITOR)

## Success Criteria

If you see 429 responses after exceeding limits, **the starter works!** ✅
