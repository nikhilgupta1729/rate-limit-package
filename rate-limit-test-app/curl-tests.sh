#!/bin/bash

echo "======================================"
echo "Rate Limit Test - curl Commands"
echo "======================================"
echo ""
echo "Make sure the app is running:"
echo "  Terminal 1: redis-server"
echo "  Terminal 2: mvn spring-boot:run"
echo ""

read -p "Press Enter when app is ready..."
echo ""

# Test 1: Default rate limit
echo "Test 1: Default Rate Limit (10 req/min)"
echo "========================================" 
echo "Hitting /api/hello 15 times..."
echo ""

for i in {1..15}; do
  echo -n "Request $i: "
  HTTP_CODE=$(curl -s -w "%{http_code}" -o /tmp/response.txt http://localhost:8080/api/hello)
  
  if [ "$HTTP_CODE" = "200" ]; then
    echo "✅ SUCCESS (200)"
  elif [ "$HTTP_CODE" = "429" ]; then
    echo "❌ RATE LIMITED (429)"
    cat /tmp/response.txt
    echo ""
  else
    echo "⚠️  UNEXPECTED ($HTTP_CODE)"
  fi
  
  sleep 0.2
done

echo ""
echo "Expected: First 10 should be 200, next 5 should be 429"
echo ""
echo "======================================"
echo ""

# Wait before next test
echo "Waiting 10 seconds before next test..."
sleep 10

# Test 2: Check headers
echo "Test 2: Check Rate Limit Headers"
echo "================================="
echo ""
curl -i http://localhost:8080/api/hello 2>/dev/null | head -20
echo ""
echo "Look for: X-RateLimit-Limit, X-RateLimit-Remaining"
echo ""
echo "======================================"
echo ""

# Wait before next test
sleep 5

# Test 3: Premium client
echo "Test 3: Premium Client (100 req/min)"
echo "====================================="
echo "Hitting /api/hello with X-Client-Id: premium-client (15 times)..."
echo ""

SUCCESS=0
for i in {1..15}; do
  HTTP_CODE=$(curl -s -w "%{http_code}" -o /dev/null -H "X-Client-Id: premium-client" http://localhost:8080/api/hello)
  
  if [ "$HTTP_CODE" = "200" ]; then
    SUCCESS=$((SUCCESS + 1))
    echo -n "✅"
  else
    echo -n "❌"
  fi
  
  sleep 0.2
done

echo ""
echo ""
echo "Results: $SUCCESS/15 succeeded"
echo "Expected: All 15 should succeed (premium client has higher limit)"
echo ""
echo "======================================"
echo ""

# Wait before next test
sleep 5

# Test 4: API-specific limit
echo "Test 4: API-Specific Limit (/api/orders = 5/min)"
echo "================================================="
echo "Hitting /api/orders 8 times..."
echo ""

for i in {1..8}; do
  echo -n "Request $i: "
  HTTP_CODE=$(curl -s -w "%{http_code}" -o /dev/null http://localhost:8080/api/orders)
  
  if [ "$HTTP_CODE" = "200" ]; then
    echo "✅ SUCCESS (200)"
  elif [ "$HTTP_CODE" = "429" ]; then
    echo "❌ RATE LIMITED (429)"
  else
    echo "⚠️  UNEXPECTED ($HTTP_CODE)"
  fi
  
  sleep 0.2
done

echo ""
echo "Expected: First 5 should be 200, next 3 should be 429"
echo ""
echo "======================================"
echo ""

# Test 5: Check metrics
echo "Test 5: Check Metrics"
echo "===================="
echo ""
echo "Rate limit allowed:"
curl -s http://localhost:8080/actuator/metrics/rate_limit.allowed | grep -E '"name"|"value"' || echo "Metric not found yet"
echo ""
echo "Rate limit blocked:"
curl -s http://localhost:8080/actuator/metrics/rate_limit.blocked | grep -E '"name"|"value"' || echo "Metric not found yet"
echo ""
echo "======================================"
echo ""

echo "✅ Testing complete!"
echo ""
echo "If you saw 429 responses, rate limiting is WORKING!"
echo ""
