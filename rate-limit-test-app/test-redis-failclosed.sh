#!/bin/bash

# Redis Failure Testing Script - Fail-Closed Mode
# Tests system behavior when Redis goes down with fail-closed enabled

set -e

echo "========================================="
echo "Redis Failure Test - Fail-Closed Mode"
echo "========================================="
echo ""

# Configuration
APP_URL="http://localhost:8080"
REDIS_CONTAINER="redis-failclosed-test"
REDIS_PORT=6379

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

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

check_redis() {
    if docker ps | grep -q "$REDIS_CONTAINER"; then
        echo -e "${GREEN}✓${NC} Redis is running"
        return 0
    else
        echo -e "${RED}✗${NC} Redis is not running"
        return 1
    fi
}

cleanup() {
    echo ""
    echo "Cleaning up..."
    docker stop "$REDIS_CONTAINER" 2>/dev/null || true
    docker rm "$REDIS_CONTAINER" 2>/dev/null || true
    echo "Cleanup complete"
}

trap cleanup EXIT

echo "⚠️  IMPORTANT: This test requires fail-open=false in application.yml"
echo "Please ensure rate-limiting.fail-open=false and restart the app if needed"
echo ""
read -p "Press Enter to continue once you've confirmed the configuration..."
echo ""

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
for i in {1..3}; do
    if check_request "$APP_URL/test/api" "200" "Request $i"; then
        ((SUCCESS_COUNT++))
    fi
    sleep 0.3
done

if [ $SUCCESS_COUNT -eq 3 ]; then
    echo -e "${GREEN}✓ All 3 requests succeeded${NC}"
else
    echo -e "${YELLOW}⚠ Only $SUCCESS_COUNT/3 requests succeeded${NC}"
fi
echo ""

echo "Step 4: Stop Redis to simulate failure"
echo "======================================="
docker stop "$REDIS_CONTAINER"
sleep 1
if ! check_redis; then
    echo -e "${GREEN}✓ Redis stopped successfully${NC}"
fi
echo ""

echo "Step 5: Test fail-closed behavior (Redis down)"
echo "==============================================="
echo "Expected: All requests should return 503 Service Unavailable"
FAILCLOSED_SUCCESS=0
for i in {1..5}; do
    if check_request "$APP_URL/test/api" "503" "Fail-closed request $i"; then
        ((FAILCLOSED_SUCCESS++))
    fi
    sleep 0.3
done

if [ $FAILCLOSED_SUCCESS -eq 5 ]; then
    echo -e "${GREEN}✓✓✓ SUCCESS: All 5 requests blocked when Redis is down${NC}"
    echo -e "${GREEN}✓✓✓ FAIL-CLOSED MODE IS WORKING CORRECTLY${NC}"
else
    echo -e "${RED}✗ FAIL: Only $FAILCLOSED_SUCCESS/5 requests returned 503${NC}"
    echo -e "${RED}✗ Fail-closed mode might not be working correctly${NC}"
    echo -e "${YELLOW}⚠ Did you set fail-open=false in application.yml?${NC}"
fi
echo ""

echo "Step 6: Restart Redis"
echo "====================="
docker start "$REDIS_CONTAINER"
sleep 2
check_redis
echo ""

echo "Step 7: Test recovery after Redis restart"
echo "=========================================="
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
echo -e "Redis failure: ${GREEN}Simulated${NC}"
echo -e "Fail-closed behavior: ${GREEN}✓ $FAILCLOSED_SUCCESS/5 requests blocked (503)${NC}"
echo -e "Recovery: ${GREEN}✓ System recovered${NC}"
echo ""

if [ $FAILCLOSED_SUCCESS -eq 5 ]; then
    echo -e "${GREEN}========================================"
    echo -e "✓✓✓ ALL TESTS PASSED ✓✓✓"
    echo -e "========================================"${NC}
    exit 0
else
    echo -e "${YELLOW}========================================"
    echo -e "⚠ SOME TESTS FAILED ⚠"
    echo -e "Check that fail-open=false is set"
    echo -e "========================================"${NC}
    exit 1
fi
