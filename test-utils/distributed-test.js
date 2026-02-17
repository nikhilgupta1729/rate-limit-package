import http from 'k6/http';
import { Counter } from 'k6/metrics';

let success = new Counter('success');
let blocked = new Counter('blocked');

export const options = {
  vus: 10,
  duration: '10s',
};

export default function () {
  const port = Math.random() > 0.5 ? '8080' : '8081';

  const res = http.get(`http://localhost:${port}/api/hello`);

  if (res.status === 200) success.add(1);
  if (res.status === 429) blocked.add(1);
}
