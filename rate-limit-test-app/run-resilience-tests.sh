#!/bin/bash

# Master Resilience Test Runner
# Executes all resilience and failure tests

set -e

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${BOLD}${CYAN}"
echo "╔════════════════════════════════════════════════════════════╗"
echo "║                                                            ║"
echo "║     RATE LIMITING RESILIENCE TEST SUITE                   ║"
echo "║     Comprehensive Failure & Performance Testing           ║"
echo "║                                                            ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo ""

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Test results
TESTS_PASSED=0
TESTS_FAILED=0
TESTS_SKIPPED=0

# Function to run a test script
run_test() {
    local test_name=$1
    local test_script=$2
    local interactive=$3
    
    echo -e "${BOLD}${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}TEST: $test_name${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    
    if [ "$interactive" = "true" ]; then
        echo -e "${YELLOW}This test requires configuration changes.${NC}"
        echo -n "Run this test? (y/n): "
        read -r answer
        if [ "$answer" != "y" ]; then
            echo -e "${YELLOW}Skipped${NC}"
            ((TESTS_SKIPPED++))
            echo ""
            return
        fi
    fi
    
    if bash "$SCRIPT_DIR/$test_script"; then
        echo -e "${GREEN}✓ $test_name PASSED${NC}"
        ((TESTS_PASSED++))
    else
        echo -e "${RED}✗ $test_name FAILED${NC}"
        ((TESTS_FAILED++))
    fi
    
    echo ""
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    sleep 2
}

# Check if application is running
echo "Pre-flight checks..."
echo "==================="
echo ""

if ! curl -s http://localhost:8080/actuator/health > /dev/null 2>&1; then
    echo -e "${RED}ERROR: Application is not running on http://localhost:8080${NC}"
    echo ""
    echo "Please start the application first:"
    echo "  cd rate-limit-test-app"
    echo "  mvn spring-boot:run"
    echo ""
    exit 1
fi

echo -e "${GREEN}✓ Application is running${NC}"
echo ""

# Display menu
echo "Test Suite Options:"
echo "==================="
echo ""
echo "1. Run Automated Tests (no config changes needed)"
echo "2. Run All Tests (includes tests requiring config changes)"
echo "3. Run Individual Test"
echo "4. View Test Descriptions"
echo "5. Exit"
echo ""
echo -n "Select option (1-5): "
read -r option

case $option in
    1)
        echo ""
        echo -e "${CYAN}Running Automated Tests...${NC}"
        echo ""
        
        run_test "Redis Fail-Open Test" "test-redis-failopen.sh" "false"
        run_test "Local Bucket Resilience" "test-local-bucket-resilience.sh" "false"
        ;;
    
    2)
        echo ""
        echo -e "${CYAN}Running Complete Test Suite...${NC}"
        echo ""
        
        run_test "Redis Fail-Open Test" "test-redis-failopen.sh" "false"
        run_test "Redis Fail-Closed Test" "test-redis-failclosed.sh" "true"
        run_test "Local Bucket Resilience" "test-local-bucket-resilience.sh" "false"
        run_test "Performance Comparison" "test-performance-comparison.sh" "true"
        ;;
    
    3)
        echo ""
        echo "Available Tests:"
        echo "1. Redis Fail-Open Test"
        echo "2. Redis Fail-Closed Test (requires config change)"
        echo "3. Local Bucket Resilience"
        echo "4. Performance Comparison (requires config changes)"
        echo ""
        echo -n "Select test (1-4): "
        read -r test_num
        
        case $test_num in
            1) run_test "Redis Fail-Open Test" "test-redis-failopen.sh" "false" ;;
            2) run_test "Redis Fail-Closed Test" "test-redis-failclosed.sh" "true" ;;
            3) run_test "Local Bucket Resilience" "test-local-bucket-resilience.sh" "false" ;;
            4) run_test "Performance Comparison" "test-performance-comparison.sh" "true" ;;
            *) echo "Invalid selection" ;;
        esac
        ;;
    
    4)
        echo ""
        echo -e "${BOLD}Test Descriptions:${NC}"
        echo ""
        echo -e "${CYAN}1. Redis Fail-Open Test${NC}"
        echo "   Tests system behavior when Redis goes down with fail-open enabled."
        echo "   Verifies that requests are allowed despite Redis failure."
        echo "   Configuration: fail-open=true"
        echo ""
        echo -e "${CYAN}2. Redis Fail-Closed Test${NC}"
        echo "   Tests system behavior when Redis goes down with fail-closed enabled."
        echo "   Verifies that requests are blocked (503) when Redis fails."
        echo "   Configuration: fail-open=false (REQUIRES RESTART)"
        echo ""
        echo -e "${CYAN}3. Local Bucket Resilience${NC}"
        echo "   Tests local bucket caching and graceful degradation."
        echo "   Verifies that local buckets serve traffic when Redis fails."
        echo "   Configuration: local-bucket.enabled=true"
        echo ""
        echo -e "${CYAN}4. Performance Comparison${NC}"
        echo "   Compares performance with local buckets ON vs OFF."
        echo "   Demonstrates the performance benefit of local caching."
        echo "   Configuration: Requires toggling local-bucket.enabled (REQUIRES RESTARTS)"
        echo ""
        exit 0
        ;;
    
    5)
        echo "Exiting..."
        exit 0
        ;;
    
    *)
        echo "Invalid option"
        exit 1
        ;;
esac

# Print summary
echo ""
echo -e "${BOLD}${CYAN}"
echo "╔════════════════════════════════════════════════════════════╗"
echo "║                    TEST SUMMARY                            ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo ""
echo "Tests Passed:  $TESTS_PASSED"
echo "Tests Failed:  $TESTS_FAILED"
echo "Tests Skipped: $TESTS_SKIPPED"
echo ""

if [ $TESTS_FAILED -eq 0 ]; then
    echo -e "${GREEN}${BOLD}╔════════════════════════════════════════════════════════════╗"
    echo -e "║              ✓✓✓ ALL TESTS PASSED ✓✓✓                     ║"
    echo -e "╚════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo "Your rate limiting system has excellent resilience!"
    exit 0
else
    echo -e "${RED}${BOLD}╔════════════════════════════════════════════════════════════╗"
    echo -e "║              ✗ SOME TESTS FAILED ✗                        ║"
    echo -e "╚════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo "Please review the failed tests above."
    exit 1
fi
