// Runs the server against a throwaway data folder and checks that two devices
// converge: new records travel both ways, newer edits win, stale edits are
// rejected and corrected, deletes propagate, and a wrong token is refused.
//
//   node test/sync.test.js

'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'health-sync-test-'));
process.env.DATA_DIR = dataDir;
process.env.SYNC_TOKEN = 'test-token';
const { server, db } = require('../server/server.js');

async function main() {
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${server.address().port}`;

  const sync = async (device, changes, token = 'test-token') => {
    const res = await fetch(`${base}/api/sync`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
      body: JSON.stringify({ deviceId: device.id, lastSeq: device.lastSeq, changes }),
    });
    const body = await res.json();
    if (res.ok) {
      for (const r of [...body.records, ...body.rejected]) device.store.set(r.id, r);
      device.lastSeq = body.lastSeq;
    }
    return { status: res.status, body };
  };
  const laptop = { id: 'laptop', lastSeq: 0, store: new Map() };
  const phone = { id: 'phone', lastSeq: 0, store: new Map() };

  // Wrong token is refused.
  assert.equal((await sync(laptop, [], 'nope')).status, 401);

  // Laptop creates a record; phone receives it.
  const t = Date.now();
  await sync(laptop, [{ id: 'checkin:2026-11-29', type: 'checkin', data: { mood: 3 }, updatedAt: t, deviceId: 'laptop' }]);
  await sync(phone, []);
  assert.equal(phone.store.get('checkin:2026-11-29').data.mood, 3);

  // Phone edits it later; laptop receives the newer version.
  await sync(phone, [{ id: 'checkin:2026-11-29', type: 'checkin', data: { mood: 4 }, updatedAt: t + 1000, deviceId: 'phone' }]);
  await sync(laptop, []);
  assert.equal(laptop.store.get('checkin:2026-11-29').data.mood, 4);

  // Laptop sends a stale edit (older timestamp): rejected, and laptop is corrected.
  const stale = await sync(laptop, [{ id: 'checkin:2026-11-29', type: 'checkin', data: { mood: 1 }, updatedAt: t + 500, deviceId: 'laptop' }]);
  assert.equal(stale.body.accepted, 0);
  assert.equal(stale.body.rejected.length, 1);
  assert.equal(laptop.store.get('checkin:2026-11-29').data.mood, 4);

  // Delete propagates as a tombstone.
  await sync(phone, [{ id: 'note:1', type: 'note', data: { title: 'x' }, updatedAt: t, deviceId: 'phone' }]);
  await sync(laptop, []);
  assert.ok(laptop.store.has('note:1'));
  await sync(laptop, [{ id: 'note:1', type: 'note', deleted: true, updatedAt: t + 2000, deviceId: 'laptop' }]);
  await sync(phone, []);
  assert.equal(phone.store.get('note:1').deleted, true);

  // Pulling again with an up-to-date cursor returns nothing new.
  const idle = await sync(phone, []);
  assert.equal(idle.body.records.length, 0);

  // Both stores agree.
  const view = (d) => JSON.stringify([...d.store.values()].map((r) => [r.id, r.deleted, r.data]).sort());
  assert.equal(view(laptop), view(phone));

  // Static app shell is served.
  const shell = await fetch(`${base}/`);
  assert.equal(shell.status, 200);
  assert.match(await shell.text(), /<html/i);

  console.log('sync test: all checks passed');
}

main()
  .catch((err) => { console.error(err); process.exitCode = 1; })
  .finally(() => {
    server.close();
    db.close();
    fs.rmSync(dataDir, { recursive: true, force: true });
  });
