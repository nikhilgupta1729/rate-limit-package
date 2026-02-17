import http from 'k6/http';
import { Counter } from 'k6/metrics';

let success = new Counter('success');
let blocked = new Counter('blocked');

export const options = {
  vus: 5,
  duration: '10s',
};

export default function () {
  const res = http.get('http://localhost:8081/api/hello', {
    headers: {
      'X-Forwarded-For': '10.10.10.10'
    }
  });

  if (res.status === 200) success.add(1);
  if (res.status === 429) blocked.add(1);
}
