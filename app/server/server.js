// Health app sync server.
//
// One process does two jobs:
//   1. serves the web app in ../client (so a phone on the same Wi-Fi can open it), and
//   2. runs the sync API that keeps every device's copy of the data in step.
//
// Storage is a single SQLite file (Node's built-in node:sqlite, no npm install).
// Every record is an opaque JSON blob with an id, a type and an updatedAt time;
// the server does not need to understand health data to sync it.
//
// Sync model: last write wins per record, ordered by (updatedAt, deviceId).
// Each accepted write gets a new server sequence number, and a device asks for
// "everything after the last sequence number I saw". That keeps pulls cheap and
// makes the server's clock, not the phone's, decide what is new.

'use strict';

const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const os = require('node:os');

// node:sqlite prints an "experimental" warning on Node 22; it is stable enough
// for a single-user store, so keep the console clean.
const originalEmit = process.emitWarning;
process.emitWarning = (warning, ...rest) => {
  if (String(warning).includes('SQLite')) return;
  return originalEmit.call(process, warning, ...rest);
};
const { DatabaseSync } = require('node:sqlite');

// Options: environment variables, or --port / --data / --host on the command line.
const arg = (name) => { const i = process.argv.indexOf('--' + name); return i > 0 ? process.argv[i + 1] : undefined; };
const PORT = Number(arg('port') || process.env.PORT || 8787);
const HOST = arg('host') || process.env.HOST || '0.0.0.0';
const DATA_DIR = path.resolve(arg('data') || process.env.DATA_DIR || path.join(__dirname, '..', 'data'));
const CLIENT_DIR = path.resolve(__dirname, '..', 'client');
const MAX_BODY = 20 * 1024 * 1024;

fs.mkdirSync(DATA_DIR, { recursive: true });

// ---------- access token ----------
// The data is health information and the server listens on the local network,
// so every API call needs a token. It is generated once and kept in data/.
const TOKEN_FILE = path.join(DATA_DIR, 'token.txt');
function loadToken() {
  if (process.env.SYNC_TOKEN) return process.env.SYNC_TOKEN.trim();
  if (fs.existsSync(TOKEN_FILE)) return fs.readFileSync(TOKEN_FILE, 'utf8').trim();
  const token = crypto.randomBytes(18).toString('base64url');
  fs.writeFileSync(TOKEN_FILE, token + '\n', { mode: 0o600 });
  return token;
}
const TOKEN = loadToken();

function tokenMatches(given) {
  const a = Buffer.from(String(given || ''));
  const b = Buffer.from(TOKEN);
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

// ---------- database ----------
const db = new DatabaseSync(path.join(DATA_DIR, 'health.db'));
db.exec(`
  PRAGMA journal_mode = WAL;
  CREATE TABLE IF NOT EXISTS records (
    id         TEXT PRIMARY KEY,
    type       TEXT NOT NULL,
    data       TEXT NOT NULL,
    updatedAt  INTEGER NOT NULL,
    deviceId   TEXT NOT NULL,
    deleted    INTEGER NOT NULL DEFAULT 0,
    seq        INTEGER NOT NULL
  );
  CREATE INDEX IF NOT EXISTS records_seq ON records(seq);
  CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS devices (
    deviceId TEXT PRIMARY KEY,
    name     TEXT,
    lastSeen INTEGER NOT NULL
  );
`);

const stmt = {
  getSeq: db.prepare(`SELECT value FROM meta WHERE key = 'seq'`),
  setSeq: db.prepare(`INSERT INTO meta(key, value) VALUES('seq', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value`),
  get: db.prepare(`SELECT * FROM records WHERE id = ?`),
  upsert: db.prepare(`
    INSERT INTO records(id, type, data, updatedAt, deviceId, deleted, seq)
    VALUES(?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
      type = excluded.type, data = excluded.data, updatedAt = excluded.updatedAt,
      deviceId = excluded.deviceId, deleted = excluded.deleted, seq = excluded.seq`),
  since: db.prepare(`SELECT * FROM records WHERE seq > ? ORDER BY seq LIMIT ?`),
  count: db.prepare(`SELECT COUNT(*) AS n, SUM(deleted) AS d FROM records`),
  touchDevice: db.prepare(`
    INSERT INTO devices(deviceId, name, lastSeen) VALUES(?, ?, ?)
    ON CONFLICT(deviceId) DO UPDATE SET name = COALESCE(excluded.name, devices.name), lastSeen = excluded.lastSeen`),
  devices: db.prepare(`SELECT * FROM devices ORDER BY lastSeen DESC`),
};

function currentSeq() {
  const row = stmt.getSeq.get();
  return row ? Number(row.value) : 0;
}

function rowToRecord(row) {
  return {
    id: row.id,
    type: row.type,
    data: JSON.parse(row.data),
    updatedAt: Number(row.updatedAt),
    deviceId: row.deviceId,
    deleted: !!row.deleted,
    seq: Number(row.seq),
  };
}

// True when `incoming` should replace `existing`. Ties on time are broken by
// device id so two devices always agree on the winner.
function wins(incoming, existing) {
  if (!existing) return true;
  if (incoming.updatedAt !== Number(existing.updatedAt)) return incoming.updatedAt > Number(existing.updatedAt);
  return String(incoming.deviceId) > String(existing.deviceId);
}

function validRecord(r) {
  return r && typeof r.id === 'string' && r.id.length > 0 && r.id.length <= 200
    && typeof r.type === 'string' && r.type.length > 0 && r.type.length <= 50
    && Number.isFinite(r.updatedAt)
    && (r.deleted || (r.data !== undefined && typeof r.data === 'object'));
}

// Apply a batch of changes inside one transaction. Returns the records that
// were rejected because the server already holds a newer version, so the
// client can replace its stale copy.
function applyChanges(changes, deviceId) {
  const rejected = [];
  let accepted = 0;
  let seq = currentSeq();
  db.exec('BEGIN');
  try {
    for (const c of changes) {
      if (!validRecord(c)) continue;
      const rec = { ...c, deviceId: String(c.deviceId || deviceId) };
      const existing = stmt.get.get(rec.id);
      if (wins(rec, existing)) {
        seq += 1;
        stmt.upsert.run(rec.id, rec.type, JSON.stringify(rec.deleted ? {} : rec.data),
          Math.trunc(rec.updatedAt), rec.deviceId, rec.deleted ? 1 : 0, seq);
        accepted += 1;
      } else {
        rejected.push(rowToRecord(existing));
      }
    }
    stmt.setSeq.run(String(seq));
    db.exec('COMMIT');
  } catch (err) {
    db.exec('ROLLBACK');
    throw err;
  }
  return { accepted, rejected };
}

// ---------- HTTP helpers ----------
function send(res, status, body, headers = {}) {
  const payload = typeof body === 'string' || Buffer.isBuffer(body) ? body : JSON.stringify(body);
  res.writeHead(status, {
    'Content-Type': typeof body === 'object' && !Buffer.isBuffer(body) ? 'application/json; charset=utf-8' : 'text/plain; charset=utf-8',
    ...headers,
  });
  res.end(payload);
}

function readJson(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > MAX_BODY) {
        reject(Object.assign(new Error('Request too large'), { status: 413 }));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      try {
        resolve(chunks.length ? JSON.parse(Buffer.concat(chunks).toString('utf8')) : {});
      } catch {
        reject(Object.assign(new Error('Invalid JSON'), { status: 400 }));
      }
    });
    req.on('error', reject);
  });
}

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'Authorization, Content-Type',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
};

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.webmanifest': 'application/manifest+json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.ico': 'image/x-icon',
};

function serveStatic(req, res, pathname) {
  let rel = decodeURIComponent(pathname);
  if (rel === '/' || rel === '') rel = '/index.html';
  const file = path.resolve(CLIENT_DIR, '.' + rel);
  if (!file.startsWith(CLIENT_DIR + path.sep)) return send(res, 403, 'Forbidden');
  fs.stat(file, (err, stat) => {
    if (err || !stat.isFile()) {
      // Single-page app: unknown paths fall back to the shell.
      if (!path.extname(rel)) return serveStatic(req, res, '/index.html');
      return send(res, 404, 'Not found');
    }
    res.writeHead(200, {
      'Content-Type': MIME[path.extname(file)] || 'application/octet-stream',
      // The service worker handles offline caching; the network copy is always fresh.
      'Cache-Control': 'no-cache',
    });
    fs.createReadStream(file).pipe(res);
  });
}

// ---------- API ----------
async function handleApi(req, res, url) {
  if (req.method === 'OPTIONS') return send(res, 204, '', CORS);

  if (url.pathname === '/api/ping') {
    return send(res, 200, { ok: true, app: 'health-app', time: Date.now() }, CORS);
  }

  const auth = req.headers.authorization || '';
  if (!tokenMatches(auth.replace(/^Bearer\s+/i, ''))) {
    return send(res, 401, { error: 'Missing or wrong sync token' }, CORS);
  }

  if (url.pathname === '/api/sync' && req.method === 'POST') {
    const body = await readJson(req);
    const deviceId = String(body.deviceId || 'unknown').slice(0, 100);
    const changes = Array.isArray(body.changes) ? body.changes : [];
    const lastSeq = Math.max(0, Number(body.lastSeq) || 0);
    const limit = 2000;

    const { accepted, rejected } = applyChanges(changes, deviceId);
    stmt.touchDevice.run(deviceId, body.deviceName ? String(body.deviceName).slice(0, 80) : null, Date.now());

    const rows = stmt.since.all(lastSeq, limit).map(rowToRecord);
    const newLast = rows.length ? rows[rows.length - 1].seq : Math.max(lastSeq, 0);
    return send(res, 200, {
      accepted,
      rejected,
      records: rows,
      lastSeq: rows.length === limit ? newLast : Math.max(newLast, currentSeq()),
      more: rows.length === limit,
      serverTime: Date.now(),
    }, CORS);
  }

  if (url.pathname === '/api/status' && req.method === 'GET') {
    const c = stmt.count.get();
    return send(res, 200, {
      records: Number(c.n || 0) - Number(c.d || 0),
      tombstones: Number(c.d || 0),
      seq: currentSeq(),
      devices: stmt.devices.all(),
      port: server.address() ? server.address().port : PORT,
      addresses: lanAddresses(),
    }, CORS);
  }

  return send(res, 404, { error: 'Unknown endpoint' }, CORS);
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://localhost');
  try {
    if (url.pathname.startsWith('/api/')) return await handleApi(req, res, url);
    if (req.method !== 'GET' && req.method !== 'HEAD') return send(res, 405, 'Method not allowed');
    return serveStatic(req, res, url.pathname);
  } catch (err) {
    const status = err.status || 500;
    if (status === 500) console.error(err);
    if (!res.headersSent) send(res, status, { error: err.message }, CORS);
  }
});

// LAN addresses a phone could use, Wi-Fi first. Virtual adapters (VirtualBox,
// WSL, Hyper-V, VPNs) are listed last because a phone can't reach them.
function lanAddresses() {
  const out = [];
  for (const [name, list] of Object.entries(os.networkInterfaces())) {
    for (const a of list || []) {
      if (a.family === 'IPv4' && !a.internal) out.push({ name, address: a.address });
    }
  }
  const score = (a) => (/wi-?fi|wlan|wireless/i.test(a.name) ? 0 : /virtual|vbox|vethernet|wsl|hyper-v|vmware|docker|loopback/i.test(a.name) ? 2 : 1);
  return out.sort((a, b) => score(a) - score(b));
}

if (require.main === module) {
  server.listen(PORT, HOST, () => {
    console.log(`\nHealth app running.`);
    console.log(`  On this laptop:   http://localhost:${PORT}`);
    for (const a of lanAddresses()) console.log(`  On your phone:    http://${a.address}:${PORT}   (${a.name})`);
    console.log(`\n  Sync token is in ${TOKEN_FILE}`);
    console.log(`  Data is stored in ${path.join(DATA_DIR, 'health.db')}\n`);
  });
}

module.exports = { server, db, TOKEN };
