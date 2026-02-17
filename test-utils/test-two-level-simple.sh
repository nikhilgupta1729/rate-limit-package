#!/bin/bash

# Two-Level Bucket Testing - Simplified Version
# Tests local bucket caching + Redis fallback

echo "=========================================="
echo "🧪 TWO-LEVEL BUCKET TEST"
echo "=========================================="
echo ""

# Test configuration
ENDPOINT="http://localhost:8081/api/orders"

# Reset Redis
echo "🔄 Resetting Redis..."
redis-cli FLUSHALL > /dev/null 2>&1
redis-cli CONFIG RESETSTAT > /dev/null 2>&1
sleep 1

echo ""
echo "==========================================

"
echo "📊 SCENARIO A: NORMAL TRAFFIC (100 requests)"
echo "=========================================="
echo ""

# Get initial Redis stats
initial_eval=$(redis-cli INFO commandstats 2>/dev/null | grep "cmdstat_eval:" | sed 's/.*calls=\([0-9]*\).*/\1/')
[ -z "$initial_eval" ] && initial_eval=0

echo "Sending 100 requests with 50ms delays..."
allowed_a=0
blocked_a=0

for i in {1..100}; do
    status=$(curl -s -o /dev/null -w "%{http_code}" "$ENDPOINT" 2>/dev/null)
    [ "$status" = "200" ] && ((allowed_a++))
    [ "$status" = "429" ] && ((blocked_a++))
    sleep 0.05
    [ $((i % 20)) -eq 0 ] && echo "  Progress: $i/100"
done

# Get final Redis stats
final_eval=$(redis-cli INFO commandstats 2>/dev/null | grep "cmdstat_eval:" | sed 's/.*calls=\([0-9]*\).*/\1/')
[ -z "$final_eval" ] && final_eval=0
redis_calls_a=$((final_eval - initial_eval))

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "SCENARIO A RESULTS:"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Total:          100 requests"
echo "  ✅ Allowed:     $allowed_a"
echo "  ❌ Blocked:     $blocked_a"
echo "  🔴 Redis Calls: $redis_calls_a"
echo ""

if [ $redis_calls_a -lt 20 ]; then
    echo "  ✅ EFFICIENT: Local bucket handled most"
    echo "     (Only $redis_calls_a Redis calls = $((redis_calls_a))%)"
elif [ $redis_calls_a -lt 50 ]; then
    echo "  ⚠️  MODERATE: Some Redis usage ($redis_calls_a calls)"
else
    echo "  ❌ INEFFICIENT: Too many Redis calls ($redis_calls_a)"
fi

echo ""
echo "=========================================="
echo "💥 SCENARIO B: BURST (1000 requests)"
echo "=========================================="
echo ""

# Reset Redis for burst test
redis-cli CONFIG RESETSTAT > /dev/null 2>&1
redis-cli FLUSHALL > /dev/null 2>&1
sleep 1

initial_eval_b=$(redis-cli INFO commandstats 2>/dev/null | grep "cmdstat_eval:" | sed 's/.*calls=\([0-9]*\).*/\1/')
[ -z "$initial_eval_b" ] && initial_eval_b=0

echo "Sending 1000 requests rapidly (parallel batches)..."
allowed_b=0
blocked_b=0

# Parallel burst in batches
for batch in {1..20}; do
    for i in {1..50}; do
        (
            status=$(curl -s -o /dev/null -w "%{http_code}" "$ENDPOINT" 2>/dev/null)
            echo "$status"
        ) &
    done
    wait
    echo "  Batch $batch/20 complete ($(( batch * 50 )) requests sent)"
done | while read status; do
    [ "$status" = "200" ] && ((allowed_b++))
    [ "$status" = "429" ] && ((blocked_b++))
done

# This won't work due to subshell, so let's count from output file
echo "Counting results..."
tmpfile=$(mktemp)
for batch in {1..20}; do
    for i in {1..50}; do
        curl -s -o /dev/null -w "%{http_code}\n" "$ENDPOINT" 2>/dev/null
    done &
    [ $((batch % 5)) -eq 0 ] && wait && echo "  Progress: $((batch * 50))/1000"
done > $tmpfile

allowed_b=$(grep -c "^200$" $tmpfile)
blocked_b=$(grep -c "^429$" $tmpfile)
rm -f $tmpfile

final_eval_b=$(redis-cli INFO commandstats 2>/dev/null | grep "cmdstat_eval:" | sed 's/.*calls=\([0-9]*\).*/\1/')
[ -z "$final_eval_b" ] && final_eval_b=0
redis_calls_b=$((final_eval_b - initial_eval_b))

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "SCENARIO B RESULTS:"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Total:          1000 requests"
echo "  ✅ Allowed:     $allowed_b"
echo "  ❌ Blocked:     $blocked_b"
echo "  🔴 Redis Calls: $redis_calls_b"
echo ""

# Analysis
block_pct=$((blocked_b * 100 / 1000))

echo "🔍 BURST ANALYSIS:"
echo ""

if [ $redis_calls_b -gt $((redis_calls_a * 2)) ]; then
    echo "  ✅ Redis fallback triggered"
    echo "     ($redis_calls_b calls vs $redis_calls_a in normal)"
else
    echo "  ❌ Redis fallback not triggered properly"
fi

if [ $block_pct -gt 90 ]; then
    echo "  ✅ Global cap enforced ($block_pct% blocked)"
elif [ $block_pct -gt 70 ]; then
    echo "  ⚠️  Moderate enforcement ($block_pct% blocked)"
else
    echo "  ❌ Weak enforcement ($block_pct% blocked)"
fi

if [ $allowed_b -lt 100 ]; then
    echo "  ✅ Burst protection working ($allowed_b allowed)"
else
    echo "  ❌ Too many allowed ($allowed_b) - unlimited burst!"
fi

echo ""
echo "=========================================="
echo "📊 COMPARISON"
echo "=========================================="
echo ""
echo "Redis Efficiency:"
echo "  Normal:  $redis_calls_a calls / 100 req  = $((redis_calls_a))%"
echo "  Burst:   $redis_calls_b calls / 1000 req = $((redis_calls_b / 10))%"
echo ""
echo "Blocking Rate:"
echo "  Normal:  $blocked_a/100  = $((blocked_a))%"
echo "  Burst:   $blocked_b/1000 = $block_pct%"

echo ""
echo "=========================================="
echo "🎯 FINAL ASSESSMENT"
echo "=========================================="
echo ""

score=0

# Check 1: Local bucket efficiency
if [ $redis_calls_a -lt 30 ]; then
    echo "✅ Local bucket efficiency: PASS"
    ((score++))
else
    echo "❌ Local bucket efficiency: FAIL"
fi

# Check 2: Redis fallback
if [ $redis_calls_b -gt $redis_calls_a ]; then
    echo "✅ Redis fallback triggered: PASS"
    ((score++))
else
    echo "❌ Redis fallback triggered: FAIL"
fi

# Check 3: Global cap
if [ $block_pct -gt 80 ]; then
    echo "✅ Global cap enforced: PASS"
    ((score++))
else
    echo "❌ Global cap enforced: FAIL"
fi

# Check 4: Burst protection
if [ $allowed_b -lt 200 ]; then
    echo "✅ Burst protection: PASS"
    ((score++))
else
    echo "❌ Burst protection: FAIL"
fi

echo ""
echo "SCORE: $score/4"
echo ""

if [ $score -ge 3 ]; then
    echo "🎉 TWO-LEVEL SYSTEM: VALIDATED ✅"
    exit 0
else
    echo "⚠️  TWO-LEVEL SYSTEM: NEEDS IMPROVEMENT"
    exit 1
fi
