/**
 * k6 Load Testing Script for Rate Limiting
 * 
 * Installation:
 *   brew install k6  (macOS)
 *   
 * Run:
 *   k6 run load-test.js
 *   
 * Run with custom VUs:
 *   k6 run --vus 100 --duration 30s load-test.js
 */

import http from 'k6/http';
import { check, group, sleep } from 'k6';
import { Rate } from 'k6/metrics';

// Custom metrics
const rateLimitErrors = new Rate('rate_limit_errors');
const allowedRequests = new Rate('allowed_requests');
const blockedRequests = new Rate('blocked_requests');

export const options = {
  stages: [
    { duration: '5s', target: 50 },   // Ramp up to 50 VUs
    { duration: '10s', target: 100 },  // Ramp up to 100 VUs
    { duration: '20s', target: 100 },  // Stay at 100 VUs
    { duration: '5s', target: 0 },     // Ramp down
  ],
  thresholds: {
    http_req_duration: ['p(95)<500'], // 95% of requests should complete within 500ms
    rate_limit_errors: ['rate<0.1'],  // Less than 10% errors
  },
};

const BASE_URL = 'http://localhost:8081';

export default function () {
  group('Basic Rate Limiting Test', function () {
    const res = http.get(`${BASE_URL}/api/orders`);
    
    const isSuccess = check(res, {
      'status is 200 or 429': (r) => r.status === 200 || r.status === 429,
      'has rate limit headers': (r) => 
        r.headers['X-Ratelimit-Limit'] !== undefined ||
        r.headers['X-RateLimit-Limit'] !== undefined,
    });
    
    if (res.status === 200) {
      allowedRequests.add(1);
    } else if (res.status === 429) {
      blockedRequests.add(1);
    } else {
      rateLimitErrors.add(1);
    }
    
    if (!isSuccess) {
      console.error(`Unexpected response: ${res.status}`);
    }
  });
  
  sleep(0.1); // Small delay between iterations
}

export function handleSummary(data) {
  const allowed = data.metrics.allowed_requests.values.rate * data.metrics.http_reqs.values.count;
  const blocked = data.metrics.blocked_requests.values.rate * data.metrics.http_reqs.values.count;
  
  console.log('\n' + '='.repeat(70));
  console.log('📊 K6 LOAD TEST RESULTS');
  console.log('='.repeat(70));
  console.log(`Total Requests:     ${data.metrics.http_reqs.values.count}`);
  console.log(`✅ Allowed (200):   ${Math.round(allowed)}`);
  console.log(`🚫 Blocked (429):   ${Math.round(blocked)}`);
  console.log(`❌ Errors:          ${Math.round(data.metrics.rate_limit_errors.values.rate * 100)}%`);
  console.log(`⏱️  Avg Duration:    ${data.metrics.http_req_duration.values.avg.toFixed(2)}ms`);
  console.log(`📈 P95 Duration:    ${data.metrics.http_req_duration.values['p(95)'].toFixed(2)}ms`);
  console.log('='.repeat(70));
  
  return {
    'summary.txt': textSummary(data, { indent: ' ', enableColors: false }),
  };
}

function textSummary(data, options) {
  return `
k6 Load Test Summary
====================
Total Requests: ${data.metrics.http_reqs.values.count}
Allowed: ${Math.round(data.metrics.allowed_requests.values.rate * data.metrics.http_reqs.values.count)}
Blocked: ${Math.round(data.metrics.blocked_requests.values.rate * data.metrics.http_reqs.values.count)}
Avg Duration: ${data.metrics.http_req_duration.values.avg.toFixed(2)}ms
`;
}
