import http from 'k6/http';
import { Counter } from 'k6/metrics';
import { check } from 'k6';

let success = new Counter('success');
let unexpected429 = new Counter('unexpected_429');

export const options = {
  vus: 10,
  duration: '10s',
  thresholds: {
    unexpected_429: ['count==0'], // ZERO 429 allowed
    http_req_failed: ['rate==0'], // no transport errors
  },
};

export default function () {
  const res = http.get('http://localhost:8081/api/orders');

  if (res.status === 200) {
    success.add(1);
  }

  if (res.status === 429) {
    unexpected429.add(1);
  }

  check(res, {
    'status is 200': (r) => r.status === 200,
  });
}
