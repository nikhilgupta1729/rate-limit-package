export default function () {
  const res = http.get('http://localhost:8081/api/hello', {
    headers: { 'X-Client-Id': 'premium-client' }
  });

  if (res.status === 200) success.add(1);
  if (res.status === 429) blocked.add(1);
}
