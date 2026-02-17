#!/bin/bash

# Multi-Instance Distributed Rate Limiting Test
# Tests that rate limits are enforced across multiple application instances
# using shared Redis state

echo "=========================================="
echo "🧪 DISTRIBUTED RATE LIMITING TEST"
echo "=========================================="
echo ""
echo "Setup:"
echo "  • Instance A: http://localhost:8081"
echo "  • Instance B: http://localhost:8082"
echo "  • Shared Redis: localhost:6379"
echo "  • Global limit: 50 requests/minute"
echo "  • Test: 30 requests to A + 30 requests to B = 60 total"
echo "  • Expected: Exactly 50 allowed, 10 rejected"
echo ""

# First, flush Redis to start clean
echo "🔄 Flushing Redis to start clean..."
redis-cli FLUSHALL > /dev/null 2>&1

# Wait a moment for flush to complete
sleep 1

# Counters
instance_a_allowed=0
instance_a_blocked=0
instance_b_allowed=0
instance_b_blocked=0

echo ""
echo "📊 Running test..."
echo ""

# Function to make request and track result
make_request() {
    local instance=$1
    local port=$2
    local request_num=$3
    
    response=$(curl -s -o /dev/null -w "%{http_code}" "http://localhost:${port}/api/orders" 2>/dev/null)
    
    if [ "$response" = "200" ]; then
        echo "  Instance ${instance} - Request #${request_num}: ✅ 200 OK (Allowed)"
        if [ "$instance" = "A" ]; then
            ((instance_a_allowed++))
        else
            ((instance_b_allowed++))
        fi
    elif [ "$response" = "429" ]; then
        echo "  Instance ${instance} - Request #${request_num}: ❌ 429 Too Many Requests (Blocked)"
        if [ "$instance" = "A" ]; then
            ((instance_a_blocked++))
        else
            ((instance_b_blocked++))
        fi
    else
        echo "  Instance ${instance} - Request #${request_num}: ⚠️  ${response} (Unexpected)"
    fi
}

echo "🚀 Sending 30 requests to Instance A (port 8081)..."
for i in {1..30}; do
    make_request "A" "8081" "$i"
done

echo ""
echo "🚀 Sending 30 requests to Instance B (port 8082)..."
for i in {1..30}; do
    make_request "B" "8082" "$i"
done

echo ""
echo "=========================================="
echo "📈 TEST RESULTS"
echo "=========================================="
echo ""
echo "Instance A (port 8081):"
echo "  ✅ Allowed:  ${instance_a_allowed}"
echo "  ❌ Blocked:  ${instance_a_blocked}"
echo ""
echo "Instance B (port 8082):"
echo "  ✅ Allowed:  ${instance_b_allowed}"
echo "  ❌ Blocked:  ${instance_b_blocked}"
echo ""
echo "=========================================="
echo "TOTALS:"
total_allowed=$((instance_a_allowed + instance_b_allowed))
total_blocked=$((instance_a_blocked + instance_b_blocked))
total_requests=$((total_allowed + total_blocked))

echo "  📤 Total Requests:  ${total_requests}"
echo "  ✅ Total Allowed:   ${total_allowed}"
echo "  ❌ Total Blocked:   ${total_blocked}"
echo "=========================================="
echo ""

# Validation
echo "🔍 VALIDATION:"
echo ""

if [ $total_allowed -eq 50 ]; then
    echo "  ✅ PASS: Exactly 50 requests allowed (expected: 50)"
else
    echo "  ❌ FAIL: ${total_allowed} requests allowed (expected: 50)"
fi

if [ $total_blocked -eq 10 ]; then
    echo "  ✅ PASS: Exactly 10 requests blocked (expected: 10)"
else
    echo "  ❌ FAIL: ${total_blocked} requests blocked (expected: 10)"
fi

# Check if limits are distributed correctly
if [ $total_allowed -le 50 ] && [ $total_allowed -ge 48 ]; then
    echo "  ✅ PASS: Distributed rate limiting working correctly"
    echo ""
    echo "🎉 DISTRIBUTED RATE LIMITING: VALIDATED ✅"
    echo ""
    echo "This proves:"
    echo "  ✔ Shared bucket state across instances"
    echo "  ✔ Distributed correctness via Redis"
    echo "  ✔ No local-only cheating"
    exit 0
else
    echo "  ❌ FAIL: Distributed rate limiting not working as expected"
    echo "  Expected: ~50 allowed, got: ${total_allowed}"
    exit 1
fi
