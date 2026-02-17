# 🚨 Rule Priority Bug - Investigation & Fix

## Bug Description

**Problem:** Wildcard "all" rules match before specific rules within the same priority level.

**Example:**
```yaml
clients:
  "all":           # Matches EVERY client → 50/min
    capacity: 50
  "premium-client": # Never reached!
    capacity: 100
```

When sending request with `X-Client-Id: premium-client`:
- Expected: 100/min (premium-client rule)
- Actual: 50/min ("all" rule matches first)

## Root Cause

In `RateLimitRuleMatcher.findMatchingRule()`:
```java
for (RateLimitRule rule : rules) {
    if (rule.matches(ctx)) {
        return rule;  // Returns FIRST match
    }
}
```

Rules are checked in the order they appear in the configuration Map. Since "all" comes before "premium-client" alphabetically in YAML, it matches first.

## Solution Attempted

Added `sortRulesBySpecificity()` method to sort rules so specific identifiers come before "all":

```java
private void sortRulesBySpecificity() {
    rules.sort((r1, r2) -> {
        boolean r1IsWildcard = "all".equalsIgnoreCase(r1.getIdentifier());
        boolean r2IsWildcard = "all".equalsIgnoreCase(r2.getIdentifier());
        
        if (r1IsWildcard && !r2IsWildcard) return 1;   // all goes last
        if (!r1IsWildcard && r2IsWildcard) return -1;  // specific goes first
        return 0;
    });
}
```

## Issue with Current Fix

The sorting method is being called, but results show it's NOT working:

**Log Output:**
```
CLIENT: 3 rule(s)
  - RateLimitRule{identifier='all', capacity=50}           ← Still first!
  - RateLimitRule{identifier='premium-client', capacity=100}
  - RateLimitRule{identifier='basic-client', capacity=10}
```

**Test Result:**
- 102 requests with premium-client header
- Result: 50 allowed (should be 100)
- This proves "all" rule is still matching first

## Alternative Solutions to Investigate

### Option 1: Reverse Match Order
Instead of sorting, iterate rules in reverse to check specific ones first.

### Option 2: Two-Pass Matching
First pass: Check non-"all" rules
Second pass: Check "all" rules as fallback

### Option 3: Priority Weighting
Assign numeric weights: specific rules = 100, "all" rules = 0

### Option 4: Explicit Rule Ordering in YAML
```yaml
clients:
  - id: "premium-client"  # Array instead of map
    capacity: 100
  - id: "all"
    capacity: 50
```

## Next Steps

1. ✅ Add debug logging to verify sort is called
2. ✅ Add unit test for sortRulesBySpecificity()
3. ⏳ Investigate why List.sort() isn't working
4. ⏳ Try alternative sorting approaches
5. ⏳ Consider changing data structure from LinkedHashMap to ordered list

## Status

🔴 **CRITICAL BUG - NOT FIXED YET**

Rule priority is not working as designed. This is a blocker for production deployment.
