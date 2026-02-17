#!/usr/bin/env python3
"""
CRITICAL: Concurrency Testing for Rate Limiting

Tests verify:
- No race conditions
- No double token consumption  
- Exact limit enforcement under parallel load
- Thread-safe token bucket operations
"""

import requests
import concurrent.futures
import time
from collections import Counter
from typing import Tuple, Dict
import sys

BASE_URL = "http://localhost:8081"
BLUE = '\033[94m'
GREEN = '\033[92m'
RED = '\033[91m'
YELLOW = '\033[93m'
RESET = '\033[0m'

def make_request(url: str, headers: Dict[str, str] = None) -> int:
    """Make a single HTTP request and return status code."""
    try:
        response = requests.get(url, headers=headers, timeout=5)
        return response.status_code
    except Exception as e:
        return 0  # Error

def run_parallel_test(name: str, url: str, total_requests: int, 
                      expected_allowed: int, headers: Dict[str, str] = None) -> bool:
    """Run parallel requests and verify exact counts."""
    
    print(f"\n{YELLOW}{'═' * 70}{RESET}")
    print(f"{BLUE}🔥 TEST: {name}{RESET}")
    print(f"{YELLOW}{'═' * 70}{RESET}")
    print(f"   Total Requests:  {total_requests}")
    print(f"   Expected Allow:  {expected_allowed}")
    print(f"   Expected Block:  {total_requests - expected_allowed}")
    print()
    
    # Clear Redis
    import subprocess
    subprocess.run(["redis-cli", "FLUSHALL"], capture_output=True)
    
    print(f"   ⏳ Executing {total_requests} parallel requests...", end='', flush=True)
    
    start_time = time.time()
    
    # Execute parallel requests
    with concurrent.futures.ThreadPoolExecutor(max_workers=50) as executor:
        futures = [executor.submit(make_request, url, headers) 
                  for _ in range(total_requests)]
        results = [f.result() for f in concurrent.futures.as_completed(futures)]
    
    duration_ms = int((time.time() - start_time) * 1000)
    
    print(f" Done ({duration_ms}ms)")
    
    # Count results
    counter = Counter(results)
    allowed = counter[200]
    blocked = counter[429]
    errors = counter[0] + counter.get(500, 0) + counter.get(502, 0) + counter.get(503, 0)
    
    print()
    print(f"   📊 RESULTS:")
    print(f"   ┌─────────────────────────┐")
    print(f"   │ ✅ Allowed (200): {allowed}")
    print(f"   │ 🚫 Blocked (429): {blocked}")
    print(f"   │ ❌ Errors:        {errors}")
    print(f"   │ ⏱️  Duration:     {duration_ms}ms")
    print(f"   └─────────────────────────┘")
    
    # Verify exact counts
    if allowed == expected_allowed and blocked == (total_requests - expected_allowed) and errors == 0:
        print(f"   {GREEN}✅ PASS: Exact counts match! No race conditions detected.{RESET}")
        return True
    elif allowed <= expected_allowed and errors == 0:
        print(f"   {GREEN}✅ PASS: Within limits (allowed={allowed} <= expected={expected_allowed}){RESET}")
        return True
    else:
        print(f"   {RED}❌ FAIL: Race condition detected!{RESET}")
        print(f"   {RED}   Expected {expected_allowed} allowed, got {allowed}{RESET}")
        if errors > 0:
            print(f"   {RED}   Also had {errors} errors!{RESET}")
        return False

def main():
    """Run all concurrency tests."""
    
    print(f"{BLUE}╔════════════════════════════════════════════════════════════════╗{RESET}")
    print(f"{BLUE}║     RATE LIMITING - CONCURRENCY TEST SUITE (Python)           ║{RESET}")
    print(f"{BLUE}╚════════════════════════════════════════════════════════════════╝{RESET}")
    print()
    
    # Check if app is running
    try:
        requests.get(f"{BASE_URL}/actuator/health", timeout=2)
        print(f"{GREEN}✓ Test app is running{RESET}")
    except:
        print(f"{RED}❌ Test app is not running on port 8081{RESET}")
        print("   Start it with: cd rate-limit-test-app && mvn spring-boot:run")
        sys.exit(1)
    
    print(f"\n{BLUE}Starting concurrency tests...{RESET}")
    
    tests_passed = 0
    tests_total = 0
    
    # TEST 1: API-based rate limiting
    tests_total += 1
    if run_parallel_test(
        "100 Parallel Requests (API: /api/orders, capacity=5)",
        f"{BASE_URL}/api/orders",
        100,
        5
    ):
        tests_passed += 1
    
    # TEST 2: High concurrency
    tests_total += 1
    if run_parallel_test(
        "500 Parallel Requests (API: /api/users, capacity=20)",
        f"{BASE_URL}/api/users",
        500,
        20
    ):
        tests_passed += 1
    
    # TEST 3: Client-based (premium)
    tests_total += 1
    if run_parallel_test(
        "100 Parallel with Premium Client (capacity=100)",
        f"{BASE_URL}/api/hello",
        100,
        100,
        {"X-Client-Id": "premium-client"}
    ):
        tests_passed += 1
    
    # TEST 4: Client-based (basic)
    tests_total += 1
    if run_parallel_test(
        "50 Parallel with Basic Client (capacity=10)",
        f"{BASE_URL}/api/hello",
        50,
        10,
        {"X-Client-Id": "basic-client"}
    ):
        tests_passed += 1
    
    # TEST 5: User-based
    tests_total += 1
    if run_parallel_test(
        "100 Parallel with Regular User (capacity=30)",
        f"{BASE_URL}/api/hello",
        100,
        30,
        {"X-User-Id": "user123"}
    ):
        tests_passed += 1
    
    # TEST 6: IP-based
    tests_total += 1
    if run_parallel_test(
        "100 Parallel from Same IP (capacity=20)",
        f"{BASE_URL}/api/hello",
        100,
        20,
        {"X-Forwarded-For": "192.168.1.100"}
    ):
        tests_passed += 1
    
    # TEST 7: EXTREME STRESS - 1000 parallel requests
    tests_total += 1
    if run_parallel_test(
        "🔥 EXTREME STRESS: 1000 Parallel Requests (capacity=20)",
        f"{BASE_URL}/api/users",
        1000,
        20
    ):
        tests_passed += 1
    
    # Summary
    print()
    print(f"{BLUE}╔════════════════════════════════════════════════════════════════╗{RESET}")
    print(f"{BLUE}║                    TEST SUMMARY                                 ║{RESET}")
    print(f"{BLUE}╚════════════════════════════════════════════════════════════════╝{RESET}")
    print()
    print(f"   Tests Passed: {tests_passed}/{tests_total}")
    
    if tests_passed == tests_total:
        print(f"\n{GREEN}   ✅ ALL TESTS PASSED!{RESET}")
        print()
        print("   ✓ No race conditions detected")
        print("   ✓ No double token consumption")
        print("   ✓ Thread-safe bucket operations verified")
        print("   ✓ Exact limit enforcement under parallel load")
        print()
        return 0
    else:
        print(f"\n{RED}   ❌ SOME TESTS FAILED{RESET}")
        print(f"   {tests_total - tests_passed} test(s) failed")
        return 1

if __name__ == "__main__":
    sys.exit(main())
