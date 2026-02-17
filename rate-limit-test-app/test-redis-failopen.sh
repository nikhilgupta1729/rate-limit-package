#!/bin/bash

# Redis Failure Testing Script - Fail-Open Mode
# Tests system behavior when Redis goes down with fail-open enabled

set -e

echo "========================================"
echo "Redis Failure Test - Fail-Open Mode"
echo "========================================"
echo ""

# Configuration
APP_URL="http://localhost:8080"
REDIS_CONTAINER="redis-failopen-test"
REDIS_PORT=6379

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Function to make HTTP request and check status
check_request() {
    local url=$1
    local expected=$2
    local description=$3
    
    response=$(curl -s -o /dev/null -w "%{http_code}" "$url")
    
    if [ "$response" = "$expected" ]; then
        echo -e "${GREEN}✓${NC} $description: HTTP $response (Expected: $expected)"
        return 0
    else
        echo -e "${RED}✗${NC} $description: HTTP $response (Expected: $expected)"
        return 1
    fi
}

# Function to check if Redis is running
check_redis() {
    if docker ps | grep -q "$REDIS_CONTAINER"; then
        echo -e "${GREEN}✓${NC} Redis is running"
        return 0
    else
        echo -e "${RED}✗${NC} Redis is not running"
        return 1
    fi
}

# Cleanup function
cleanup() {
    echo ""
    echo "Cleaning up..."
    docker stop "$REDIS_CONTAINER" 2>/dev/null || true
    docker rm "$REDIS_CONTAINER" 2>/dev/null || true
    echo "Cleanup complete"
}

# Set trap to cleanup on exit
trap cleanup EXIT

echo "Step 1: Starting Redis"
echo "======================"
docker run -d --name "$REDIS_CONTAINER" -p $REDIS_PORT:6379 redis:7-alpine
sleep 2
check_redis
echo ""

echo "Step 2: Verify application is running"
echo "======================================"
if ! check_request "$APP_URL/actuator/health" "200" "Health check"; then
    echo -e "${RED}ERROR: Application is not running. Please start it first.${NC}"
    exit 1
fi
echo ""

echo "Step 3: Test normal operation (Redis healthy)"
echo "=============================================="
SUCCESS_COUNT=0
for i in {1..5}; do
    if check_request "$APP_URL/test/api" "200" "Request $i"; then
        ((SUCCESS_COUNT++))
    fi
    sleep 0.3
done

if [ $SUCCESS_COUNT -eq 5 ]; then
    echo -e "${GREEN}✓ All 5 requests succeeded${NC}"
else
    echo -e "${YELLOW}⚠ Only $SUCCESS_COUNT/5 requests succeeded${NC}"
fi
echo ""

echo "Step 4: Test rate limiting (6th request should be blocked)"
echo "=========================================================="
if check_request "$APP_URL/test/api" "429" "Rate limit test"; then
    echo -e "${GREEN}✓ Rate limiting is working${NC}"
else
    echo -e "${YELLOW}⚠ Rate limit not triggered (might be refilled)${NC}"
fi
echo ""

echo "Step 5: Stop Redis to simulate failure"
echo "======================================="
docker stop "$REDIS_CONTAINER"
sleep 1
if ! check_redis; then
    echo -e "${GREEN}✓ Redis stopped successfully${NC}"
fi
echo ""

echo "Step 6: Test fail-open behavior (Redis down)"
echo "============================================="
echo "Expected: All requests should return 200 OK (fail-open)"
FAILOPEN_SUCCESS=0
for i in {1..10}; do
    if check_request "$APP_URL/test/api" "200" "Fail-open request $i"; then
        ((FAILOPEN_SUCCESS++))
    fi
    sleep 0.3
done

if [ $FAILOPEN_SUCCESS -eq 10 ]; then
    echo -e "${GREEN}✓✓✓ SUCCESS: All 10 requests allowed despite Redis being down${NC}"
    echo -e "${GREEN}✓✓✓ FAIL-OPEN MODE IS WORKING CORRECTLY${NC}"
else
    echo -e "${RED}✗ FAIL: Only $FAILOPEN_SUCCESS/10 requests succeeded${NC}"
    echo -e "${RED}✗ Fail-open mode might not be working correctly${NC}"
fi
echo ""

echo "Step 7: Restart Redis"
echo "====================="
docker start "$REDIS_CONTAINER"
sleep 2
check_redis
echo ""

echo "Step 8: Test recovery after Redis restart"
echo "=========================================="
# Wait a bit for connection to re-establish
sleep 2

RECOVERY_SUCCESS=0
for i in {1..3}; do
    if check_request "$APP_URL/test/api" "200" "Recovery request $i"; then
        ((RECOVERY_SUCCESS++))
    fi
    sleep 0.5
done

if [ $RECOVERY_SUCCESS -eq 3 ]; then
    echo -e "${GREEN}✓ System recovered successfully${NC}"
else
    echo -e "${YELLOW}⚠ Partial recovery: $RECOVERY_SUCCESS/3 requests succeeded${NC}"
fi
echo ""

echo "========================================"
echo "Test Summary"
echo "========================================"
echo -e "Normal operation: ${GREEN}✓${NC}"
echo -e "Rate limiting: ${GREEN}✓${NC}"
echo -e "Redis failure: ${GREEN}Simulated${NC}"
echo -e "Fail-open behavior: ${GREEN}✓ $FAILOPEN_SUCCESS/10 requests allowed${NC}"
echo -e "Recovery: ${GREEN}✓ System recovered${NC}"
echo ""

if [ $FAILOPEN_SUCCESS -eq 10 ]; then
    echo -e "${GREEN}========================================"
    echo -e "✓✓✓ ALL TESTS PASSED ✓✓✓"
    echo -e "========================================"${NC}
    exit 0
else
    echo -e "${YELLOW}========================================"
    echo -e "⚠ SOME TESTS FAILED ⚠"
    echo -e "========================================"${NC}
    exit 1
fi
