#!/bin/bash

# Two-Level Bucket Testing Script
# Tests local bucket caching + Redis fallback behavior

echo "=========================================="
echo "🧪 TWO-LEVEL BUCKET TESTING"
echo "=========================================="
echo ""
echo "Testing: Local Bucket + Redis Architecture"
echo "Capacity: 5 requests/minute per API"
echo ""

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Test endpoint
ENDPOINT="http://localhost:8081/api/orders"

# Reset Redis stats
echo "🔄 Resetting Redis and preparing test..."
redis-cli FLUSHALL > /dev/null 2>&1
redis-cli CONFIG RESETSTAT > /dev/null 2>&1
sleep 1

echo ""
echo "=========================================="
echo "📊 SCENARIO A: NORMAL TRAFFIC"
echo "=========================================="
echo ""
echo "Test: Send 100 requests at normal pace"
echo "Expected: Local bucket handles most, minimal Redis calls"
echo ""

# Get initial Redis stats
initial_commands=$(redis-cli INFO commandstats | grep "cmdstat_eval:" | awk -F'calls=' '{print $2}' | awk -F',' '{print $1}')
if [ -z "$initial_commands" ]; then
    initial_commands=0
fi

echo "📈 Starting normal traffic test (100 requests, paced)..."
start_time=$(date +%s%3N)

allowed_a=0
blocked_a=0
latencies_a=()

for i in {1..100}; do
    req_start=$(date +%s%3N)
    response=$(curl -s -o /dev/null -w "%{http_code}" "$ENDPOINT" 2>/dev/null)
    req_end=$(date +%s%3N)
    latency=$((req_end - req_start))
    latencies_a+=($latency)
    
    if [ "$response" = "200" ]; then
        ((allowed_a++))
    elif [ "$response" = "429" ]; then
        ((blocked_a++))
    fi
    
    # Small delay between requests (normal pace)
    sleep 0.05
done

end_time=$(date +%s%3N)
duration_a=$((end_time - start_time))

# Get final Redis stats
final_commands=$(redis-cli INFO commandstats | grep "cmdstat_eval:" | awk -F'calls=' '{print $2}' | awk -F',' '{print $1}')
if [ -z "$final_commands" ]; then
    final_commands=0
fi

redis_calls_a=$((final_commands - initial_commands))

# Calculate average latency for Scenario A
total_latency_a=0
for lat in "${latencies_a[@]}"; do
    total_latency_a=$((total_latency_a + lat))
done
avg_latency_a=$((total_latency_a / ${#latencies_a[@]}))

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "SCENARIO A RESULTS:"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Total Requests:    100"
echo "  ✅ Allowed:        $allowed_a"
echo "  ❌ Blocked:        $blocked_a"
echo "  ⏱️  Duration:       ${duration_a}ms"
echo "  ⚡ Avg Latency:    ${avg_latency_a}ms"
echo "  🔴 Redis Calls:    $redis_calls_a"
echo ""

# Calculate Redis call efficiency
if [ $redis_calls_a -lt 20 ]; then
    echo -e "  ${GREEN}✅ EFFICIENT: Local bucket handled most requests${NC}"
    echo "  Redis call ratio: ${redis_calls_a}/100 (${redis_calls_a}%)"
elif [ $redis_calls_a -lt 50 ]; then
    echo -e "  ${YELLOW}⚠️  MODERATE: Some Redis calls (${redis_calls_a})${NC}"
else
    echo -e "  ${RED}❌ INEFFICIENT: Too many Redis calls (${redis_calls_a})${NC}"
fi

echo ""
echo "=========================================="
echo "💥 SCENARIO B: BURST SPIKE (10x TRAFFIC)"
echo "=========================================="
echo ""
echo "Test: Send 1000 requests rapidly"
echo "Expected: Local exhausted → Redis fallback"
echo "          Global cap enforced"
echo ""

# Reset Redis stats for burst test
redis-cli CONFIG RESETSTAT > /dev/null 2>&1
redis-cli FLUSHALL > /dev/null 2>&1
sleep 1

initial_commands_b=$(redis-cli INFO commandstats | grep "cmdstat_eval:" | awk -F'calls=' '{print $2}' | awk -F',' '{print $1}')
if [ -z "$initial_commands_b" ]; then
    initial_commands_b=0
fi

echo "💥 Starting burst test (1000 requests, NO delays)..."
start_time_b=$(date +%s%3N)

allowed_b=0
blocked_b=0
latencies_b=()

# Create temporary file for parallel execution
tmp_file=$(mktemp)

# Function to make request
make_burst_request() {
    req_start=$(date +%s%3N)
    response=$(curl -s -o /dev/null -w "%{http_code}" "$ENDPOINT" 2>/dev/null)
    req_end=$(date +%s%3N)
    latency=$((req_end - req_start))
    echo "${response}:${latency}"
}

export -f make_burst_request
export ENDPOINT

# Send requests in parallel batches
batch_size=50
total_burst=1000

for ((batch=0; batch<total_burst; batch+=batch_size)); do
    for ((i=0; i<batch_size && batch+i<total_burst; i++)); do
        make_burst_request &
    done
    wait  # Wait for batch to complete
done > $tmp_file

# Process results
while IFS=':' read -r status latency; do
    latencies_b+=($latency)
    if [ "$status" = "200" ]; then
        ((allowed_b++))
    elif [ "$status" = "429" ]; then
        ((blocked_b++))
    fi
done < $tmp_file

rm -f $tmp_file

end_time_b=$(date +%s%3N)
duration_b=$((end_time_b - start_time_b))

# Get Redis stats after burst
final_commands_b=$(redis-cli INFO commandstats | grep "cmdstat_eval:" | awk -F'calls=' '{print $2}' | awk -F',' '{print $1}')
if [ -z "$final_commands_b" ]; then
    final_commands_b=0
fi

redis_calls_b=$((final_commands_b - initial_commands_b))

# Calculate average latency for Scenario B
total_latency_b=0
for lat in "${latencies_b[@]}"; do
    total_latency_b=$((total_latency_b + lat))
done
avg_latency_b=$((total_latency_b / ${#latencies_b[@]}))

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "SCENARIO B RESULTS:"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Total Requests:    1000"
echo "  ✅ Allowed:        $allowed_b"
echo "  ❌ Blocked:        $blocked_b"
echo "  ⏱️  Duration:       ${duration_b}ms (${duration_b}s total)"
echo "  ⚡ Avg Latency:    ${avg_latency_b}ms"
echo "  🔴 Redis Calls:    $redis_calls_b"
echo ""

# Validate burst behavior
echo "🔍 BURST VALIDATION:"
echo ""

# Check if Redis fallback was triggered
if [ $redis_calls_b -gt $redis_calls_a ]; then
    echo -e "  ${GREEN}✅ Redis fallback triggered (${redis_calls_b} calls)${NC}"
else
    echo -e "  ${RED}❌ Redis fallback not properly triggered${NC}"
fi

# Check if global cap enforced (should have many blocks)
block_ratio=$((blocked_b * 100 / 1000))
if [ $block_ratio -gt 90 ]; then
    echo -e "  ${GREEN}✅ Global cap enforced (${block_ratio}% blocked)${NC}"
else
    echo -e "  ${YELLOW}⚠️  Weak enforcement (${block_ratio}% blocked)${NC}"
fi

# Check for unlimited burst (shouldn't allow too many)
if [ $allowed_b -lt 100 ]; then
    echo -e "  ${GREEN}✅ No unlimited burst (${allowed_b} allowed)${NC}"
else
    echo -e "  ${RED}❌ Too many allowed (${allowed_b}) - unlimited burst detected${NC}"
fi

echo ""
echo "=========================================="
echo "📊 COMPARATIVE ANALYSIS"
echo "=========================================="
echo ""

# Latency comparison
echo "⚡ LATENCY COMPARISON:"
echo "  Normal Traffic:  ${avg_latency_a}ms average"
echo "  Burst Traffic:   ${avg_latency_b}ms average"
latency_increase=$((avg_latency_b - avg_latency_a))
if [ $latency_increase -gt 0 ]; then
    echo "  Increase:        +${latency_increase}ms (${avg_latency_b}x slower)"
else
    echo "  Difference:      ${latency_increase}ms"
fi

echo ""
echo "🔴 REDIS CALL FREQUENCY:"
echo "  Normal Traffic:  ${redis_calls_a} calls / 100 requests = $((redis_calls_a * 100 / 100))%"
echo "  Burst Traffic:   ${redis_calls_b} calls / 1000 requests = $((redis_calls_b * 100 / 1000))%"

echo ""
echo "📈 BLOCKING BEHAVIOR:"
echo "  Normal Traffic:  ${blocked_a}/100 blocked ($((blocked_a * 100 / 100))%)"
echo "  Burst Traffic:   ${blocked_b}/1000 blocked ($((blocked_b * 100 / 1000))%)"

echo ""
echo "=========================================="
echo "🎯 FINAL VERDICT"
echo "=========================================="
echo ""

# Overall assessment
pass_count=0
total_checks=5

echo "Evaluation Criteria:"
echo ""

# 1. Local bucket efficiency (normal traffic)
if [ $redis_calls_a -lt 30 ]; then
    echo -e "  ${GREEN}✅ Local bucket efficiency: PASS${NC}"
    echo "     (Redis calls: ${redis_calls_a}/100)"
    ((pass_count++))
else
    echo -e "  ${RED}❌ Local bucket efficiency: FAIL${NC}"
    echo "     (Too many Redis calls: ${redis_calls_a})"
fi

# 2. Redis fallback triggered in burst
if [ $redis_calls_b -gt $redis_calls_a ]; then
    echo -e "  ${GREEN}✅ Redis fallback in burst: PASS${NC}"
    ((pass_count++))
else
    echo -e "  ${RED}❌ Redis fallback in burst: FAIL${NC}"
fi

# 3. Global cap enforced
if [ $block_ratio -gt 80 ]; then
    echo -e "  ${GREEN}✅ Global cap enforced: PASS${NC}"
    echo "     (${block_ratio}% blocked in burst)"
    ((pass_count++))
else
    echo -e "  ${RED}❌ Global cap enforced: FAIL${NC}"
    echo "     (Only ${block_ratio}% blocked)"
fi

# 4. No unlimited burst
if [ $allowed_b -lt 200 ]; then
    echo -e "  ${GREEN}✅ Burst protection: PASS${NC}"
    echo "     (Only ${allowed_b} allowed from 1000)"
    ((pass_count++))
else
    echo -e "  ${RED}❌ Burst protection: FAIL${NC}"
    echo "     (Too many allowed: ${allowed_b})"
fi

# 5. Performance degradation acceptable
if [ $latency_increase -lt 100 ]; then
    echo -e "  ${GREEN}✅ Performance impact: ACCEPTABLE${NC}"
    echo "     (+${latency_increase}ms under burst)"
    ((pass_count++))
else
    echo -e "  ${YELLOW}⚠️  Performance impact: HIGH${NC}"
    echo "     (+${latency_increase}ms under burst)"
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "OVERALL SCORE: ${pass_count}/${total_checks} checks passed"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

if [ $pass_count -eq $total_checks ]; then
    echo -e "${GREEN}🎉 TWO-LEVEL BUCKET SYSTEM: FULLY VALIDATED ✅${NC}"
    exit 0
elif [ $pass_count -ge 3 ]; then
    echo -e "${YELLOW}⚠️  TWO-LEVEL BUCKET SYSTEM: PARTIALLY VALIDATED${NC}"
    exit 1
else
    echo -e "${RED}❌ TWO-LEVEL BUCKET SYSTEM: NEEDS IMPROVEMENT${NC}"
    exit 1
fi
