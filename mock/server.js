/**
 * Lightweight mock server for local JMeter smoke runs.
 *
 *   node mock/server.js              # listens on :3000
 *   PORT=4000 node mock/server.js
 *
 * Endpoints:
 *   GET  /health           → 200 { status: "ok" }
 *   POST /login            → 200 { token } if body has username+password
 *                          → 401 { error } otherwise
 *   GET  /api/v1/profile   → 200 { id, name, email } (random latency 20–80ms)
 *   GET  /api/v1/products  → 200 [items...]          (random latency 30–150ms)
 *
 * No external deps. Safe to kill (no persistent state).
 */

const http = require('http');

const PORT = parseInt(process.env.PORT, 10) || 3000;

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const rand  = (min, max) => Math.floor(Math.random() * (max - min + 1)) + min;

function send(res, status, body, extraHeaders = {}) {
  const payload = typeof body === 'string' ? body : JSON.stringify(body);
  res.writeHead(status, {
    'Content-Type': 'application/json',
    'Content-Length': Buffer.byteLength(payload),
    ...extraHeaders,
  });
  res.end(payload);
}

function readBody(req) {
  return new Promise((resolve) => {
    const chunks = [];
    req.on('data', (c) => chunks.push(c));
    req.on('end', () => {
      const raw = Buffer.concat(chunks).toString('utf8');
      try { resolve(JSON.parse(raw || '{}')); } catch { resolve({}); }
    });
  });
}

const server = http.createServer(async (req, res) => {
  const url = req.url.split('?')[0];

  if (req.method === 'GET' && url === '/health') {
    return send(res, 200, { status: 'ok', uptime: process.uptime() });
  }

  if (req.method === 'POST' && url === '/login') {
    const body = await readBody(req);
    if (body.username && body.password) {
      await sleep(rand(40, 120));
      return send(res, 200, { token: `tok_${Date.now()}_${rand(1000, 9999)}` });
    }
    return send(res, 401, { error: 'missing username or password' });
  }

  if (req.method === 'GET' && url === '/api/v1/profile') {
    await sleep(rand(20, 80));
    return send(res, 200, { id: 1, name: 'Mock User', email: 'mock@example.com' });
  }

  if (req.method === 'GET' && url === '/api/v1/products') {
    await sleep(rand(30, 150));
    return send(res, 200, [
      { id: 1, name: 'Item A', price: 100 },
      { id: 2, name: 'Item B', price: 250 },
      { id: 3, name: 'Item C', price: 75 },
    ]);
  }

  send(res, 404, { error: 'not found', path: url });
});

server.listen(PORT, () => {
  console.log(`[mock] listening on http://localhost:${PORT}`);
  console.log('[mock] endpoints: GET /health, POST /login, GET /api/v1/profile, GET /api/v1/products');
});

process.on('SIGINT',  () => { console.log('\n[mock] shutting down'); server.close(() => process.exit(0)); });
process.on('SIGTERM', () => { server.close(() => process.exit(0)); });
