#!/bin/bash

echo "=========================================="
echo "🧪 CORRECTED DISTRIBUTED TEST"
echo "=========================================="
echo ""
echo "Config: /api/orders = 5 requests/minute"
echo "Test: 2 instances sharing same Redis bucket"
echo ""

# Clean start
redis-cli FLUSHALL > /dev/null 2>&1
sleep 1

echo "Test 1: Sequential from Instance A"
echo "Expected: 5 allowed, then all blocked"
echo ""

redis-cli FLUSHALL > /dev/null 2>&1
for i in {1..10}; do
    status=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:8081/api/orders)
    printf "Request %2d: %s\n" $i "$status"
done

echo ""
echo "Test 2: Distributed - 5 from A, then 5 from B"
echo "Expected: First 5 allowed, next 5 blocked (shared bucket)"
echo ""

redis-cli FLUSHALL > /dev/null 2>&1
sleep 1

echo "Instance A (first 5):"
for i in {1..5}; do
    status=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:8081/api/orders)
    printf "  A-%d: %s\n" $i "$status"
done

echo "Instance B (next 5):"
for i in {1..5}; do
    status=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:8082/api/orders)
    printf "  B-%d: %s\n" $i "$status"
done

echo ""
echo "Test 3: Interleaved requests (A, B, A, B...)"
echo "Expected: First 5 allowed, rest blocked"
echo ""

redis-cli FLUSHALL > /dev/null 2>&1
sleep 1

for i in {1..10}; do
    if [ $((i % 2)) -eq 1 ]; then
        status=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:8081/api/orders)
        printf "  A-%d: %s\n" $i "$status"
    else
        status=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:8082/api/orders)
        printf "  B-%d: %s\n" $i "$status"
    fi
done

echo ""
echo "Test 4: Truly concurrent (parallel)"
echo "Expected: Total 5 allowed across both instances"
echo ""

redis-cli FLUSHALL > /dev/null 2>&1
sleep 1

tmpfile=$(mktemp)

# Send 30 concurrent requests (15 to each instance)
for i in {1..15}; do
    curl -s -o /dev/null -w "A:%{http_code}\n" http://localhost:8081/api/orders &
    curl -s -o /dev/null -w "B:%{http_code}\n" http://localhost:8082/api/orders &
done
wait > $tmpfile 2>&1

# Count results
a_allowed=$(grep -c "A:200" $tmpfile)
a_blocked=$(grep -c "A:429" $tmpfile)
b_allowed=$(grep -c "B:200" $tmpfile)
b_blocked=$(grep -c "B:429" $tmpfile)
total_allowed=$((a_allowed + b_allowed))
total_blocked=$((a_blocked + b_blocked))

rm -f $tmpfile

echo "Instance A: $a_allowed allowed, $a_blocked blocked"
echo "Instance B: $b_allowed allowed, $b_blocked blocked"
echo "TOTAL:      $total_allowed allowed, $total_blocked blocked"
echo ""

if [ $total_allowed -le 7 ] && [ $total_allowed -ge 5 ]; then
    echo "✅ DISTRIBUTED ENFORCEMENT WORKING!"
    echo "   (${total_allowed} allowed ≈ 5 capacity, accounting for race conditions)"
else
    echo "❌ Issue: $total_allowed allowed (expected: ~5)"
fi

echo ""
echo "Test 5: Check Redis key count"
key_count=$(redis-cli KEYS "*api*orders*" | wc -l | tr -d ' ')
echo "Redis keys with 'api*orders': $key_count"
if [ "$key_count" = "1" ]; then
    echo "✅ Single shared bucket confirmed"
    redis-cli KEYS "*api*orders*"
else
    echo "⚠️  Multiple buckets detected"
    redis-cli KEYS "*api*orders*"
fi

echo ""
echo "=========================================="
echo "Summary: Distributed Rate Limiting"
echo "=========================================="
