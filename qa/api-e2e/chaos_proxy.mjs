// Chaos proxy for network-failure tests: apps point API_HOST at http://127.0.0.1:3301
// and tests switch the failure mode at runtime:
//   GET /__chaos?mode=ok|down|500|401|html502|slow|empty[&delay=ms][&only=/api/path-prefix]
// `only` limits the failure to one path prefix (everything else passes through).
// Forwards HTTP and WebSocket (socket.io) traffic to the local test backend on :3300.
import http from 'http';
import net from 'net';

const TARGET = { host: '127.0.0.1', port: 3300 };
const PORT = Number(process.env.CHAOS_PORT || 3301);
let state = { mode: 'ok', delay: 0, only: '' };
const upgraded = new Set();

const applies = (url) => state.mode !== 'ok' && (!state.only || url.startsWith(state.only));

function forward(req, res) {
  const p = http.request({ ...TARGET, path: req.url, method: req.method, headers: req.headers }, (pr) => {
    res.writeHead(pr.statusCode, pr.headers);
    pr.pipe(res);
  });
  p.on('error', () => { if (!res.headersSent) res.writeHead(502); res.end(); });
  req.pipe(p);
}

const server = http.createServer((req, res) => {
  if (req.url.startsWith('/__chaos')) {
    const u = new URL(req.url, 'http://x');
    state = { mode: u.searchParams.get('mode') || 'ok', delay: Number(u.searchParams.get('delay') || 0), only: u.searchParams.get('only') || '' };
    if (state.mode === 'down' && !state.only) { for (const s of upgraded) s.destroy(); upgraded.clear(); }
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify(state));
  }
  if (!applies(req.url)) return forward(req, res);
  switch (state.mode) {
    case 'down': return req.socket.destroy();
    case '500':
      res.writeHead(500, { 'Content-Type': 'application/json' });
      return res.end('{"success":false,"message":"Server error"}');
    case '401':
      res.writeHead(401, { 'Content-Type': 'application/json' });
      return res.end('{"success":false,"message":"Token expired"}');
    case 'html502':
      res.writeHead(502, { 'Content-Type': 'text/html' });
      return res.end('<html><body><h1>502 Bad Gateway</h1></body></html>');
    case 'slow':
      return setTimeout(() => forward(req, res), state.delay || 8000);
    case 'empty':
      if (req.method === 'GET') {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        return res.end('{"success":true,"data":[],"total":0}');
      }
      return forward(req, res);
    default: return forward(req, res);
  }
});

server.on('upgrade', (req, sock, head) => {
  if (applies(req.url) && state.mode === 'down') return sock.destroy();
  const t = net.connect(TARGET.port, TARGET.host, () => {
    t.write(`${req.method} ${req.url} HTTP/1.1\r\n` + Object.entries(req.headers).map(([k, v]) => `${k}: ${v}`).join('\r\n') + '\r\n\r\n');
    if (head?.length) t.write(head);
    sock.pipe(t).pipe(sock);
  });
  upgraded.add(sock);
  const done = () => { upgraded.delete(sock); t.destroy(); sock.destroy(); };
  t.on('error', done); sock.on('error', done); sock.on('close', done);
});

server.listen(PORT, '0.0.0.0', () => console.log(`chaos proxy :${PORT} → :${TARGET.port}`));
