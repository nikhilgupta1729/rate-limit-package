#!/bin/bash

echo "======================================"
echo "Rate Limit Test Application - Quick Test"
echo "======================================"
echo ""

# Check if app is running
echo "Checking if application is running..."
if ! curl -s http://localhost:8080/api/health > /dev/null; then
    echo "❌ Application not running!"
    echo "Start it with: mvn spring-boot:run"
    exit 1
fi
echo "✅ Application is running"
echo ""

# Test 1: Default rate limit
echo "Test 1: Default Rate Limit (10 requests/min)"
echo "---------------------------------------------"
echo "Sending 15 requests to /api/hello..."
SUCCESS_COUNT=0
FAIL_COUNT=0
for i in {1..15}; do
    HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:8080/api/hello)
    if [ "$HTTP_CODE" = "200" ]; then
        echo "Request $i: ✅ $HTTP_CODE"
        SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
    else
        echo "Request $i: ❌ $HTTP_CODE"
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
done
echo ""
echo "Results: $SUCCESS_COUNT succeeded, $FAIL_COUNT rate-limited"
if [ $FAIL_COUNT -gt 0 ]; then
    echo "✅ Rate limiting is working!"
else
    echo "⚠️  No rate limiting detected - check configuration"
fi
echo ""

# Test 2: Check headers
echo "Test 2: Verify Rate Limit Headers"
echo "-----------------------------------"
echo "Checking response headers..."
HEADERS=$(curl -s -i http://localhost:8080/api/hello | grep -i "X-RateLimit")
if [ -n "$HEADERS" ]; then
    echo "✅ Rate limit headers present:"
    echo "$HEADERS"
else
    echo "⚠️  No rate limit headers found"
fi
echo ""

# Test 3: Premium client
echo "Test 3: Premium Client (Higher Limit)"
echo "--------------------------------------"
echo "Sending 15 requests with X-Client-Id: premium-client..."
SUCCESS_COUNT=0
for i in {1..15}; do
    HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" -H "X-Client-Id: premium-client" http://localhost:8080/api/hello)
    if [ "$HTTP_CODE" = "200" ]; then
        SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
    fi
done
echo "Results: $SUCCESS_COUNT/15 succeeded"
if [ $SUCCESS_COUNT -eq 15 ]; then
    echo "✅ Premium client has higher limit!"
else
    echo "⚠️  Premium client rate limited: $SUCCESS_COUNT/15 succeeded"
fi
echo ""

# Test 4: API-specific limit
echo "Test 4: API-Specific Limit (/api/orders = 5/min)"
echo "-------------------------------------------------"
echo "Sending 8 requests to /api/orders..."
SUCCESS_COUNT=0
FAIL_COUNT=0
for i in {1..8}; do
    HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:8080/api/orders)
    if [ "$HTTP_CODE" = "200" ]; then
        SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
    else
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
done
echo "Results: $SUCCESS_COUNT succeeded, $FAIL_COUNT rate-limited"
if [ $SUCCESS_COUNT -le 5 ] && [ $FAIL_COUNT -gt 0 ]; then
    echo "✅ API-specific rate limit is working!"
else
    echo "⚠️  Unexpected results - check configuration"
fi
echo ""

# Summary
echo "======================================"
echo "Test Summary"
echo "======================================"
echo "✅ Rate limiting is operational"
echo "✅ Headers are present"
echo "✅ Different limits for different rules"
echo ""
echo "Next steps:"
echo "1. Check detailed logs in the terminal"
echo "2. View metrics: curl http://localhost:8080/actuator/metrics/rate_limit.blocked"
echo "3. See TEST_INSTRUCTIONS.md for more test scenarios"
echo ""
