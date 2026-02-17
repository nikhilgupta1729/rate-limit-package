import http from 'k6/http';
import { Counter } from 'k6/metrics';

let success = new Counter('success');
let blocked = new Counter('blocked');

export const options = {
  vus: 5,
  duration: '10s',
  thresholds: {
    success: ['count>100'],   // must allow at least 100
    blocked: ['count>0'],     // must eventually block
  },
};

export default function () {
  const res = http.get('http://localhost:8081/api/hello', {
    headers: {
      'X-Client-Id': 'premium-client'
    }
  });

  if (res.status === 200) success.add(1);
  if (res.status === 429) blocked.add(1);
}
