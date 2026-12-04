// Local-first store with background sync.
//
// Every device keeps a full copy of the data in IndexedDB, so the app opens and
// works with no connection. Edits are marked "dirty" and pushed to the server
// whenever it can be reached; the server's newer records are pulled in at the
// same time. Records are { id, type, data, updatedAt, deviceId, deleted }.

'use strict';

const Store = (() => {
  const DB_NAME = 'health-app';
  const records = new Map();
  const listeners = new Set();
  let idb = null;

  const kv = {
    get(key, fallback) {
      try { const v = localStorage.getItem('ha.' + key); return v === null ? fallback : JSON.parse(v); } catch { return fallback; }
    },
    set(key, value) {
      try { localStorage.setItem('ha.' + key, JSON.stringify(value)); } catch { /* private mode: keep in memory only */ }
    },
  };

  const deviceId = kv.get('deviceId') || (() => {
    const id = (crypto.randomUUID ? crypto.randomUUID() : String(Math.random()).slice(2)) ;
    kv.set('deviceId', id);
    return id;
  })();

  const sync = {
    state: 'idle', // idle | syncing | ok | offline | unpaired | error
    message: '',
    lastSyncAt: kv.get('lastSyncAt', 0),
  };

  // ---------- IndexedDB ----------
  function openDb() {
    return new Promise((resolve, reject) => {
      const req = indexedDB.open(DB_NAME, 1);
      req.onupgradeneeded = () => req.result.createObjectStore('records', { keyPath: 'id' });
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(req.error);
    });
  }

  function writeRecords(list) {
    if (!idb || !list.length) return Promise.resolve();
    return new Promise((resolve, reject) => {
      const tx = idb.transaction('records', 'readwrite');
      const os = tx.objectStore('records');
      for (const r of list) os.put(r);
      tx.oncomplete = resolve;
      tx.onerror = () => reject(tx.error);
    });
  }

  async function init() {
    try {
      idb = await openDb();
      const all = await new Promise((resolve, reject) => {
        const req = idb.transaction('records').objectStore('records').getAll();
        req.onsuccess = () => resolve(req.result);
        req.onerror = () => reject(req.error);
      });
      for (const r of all) records.set(r.id, r);
    } catch (err) {
      console.warn('IndexedDB unavailable, data will not persist on this device', err);
    }
    readPairingFromUrl();
    window.addEventListener('hashchange', () => { if (readPairingFromUrl()) syncSoon(50); });
    window.addEventListener('online', () => syncSoon(100));
    document.addEventListener('visibilitychange', () => { if (!document.hidden) syncSoon(100); });
    setInterval(() => syncSoon(0), 30000);
    syncSoon(300);
  }

  // ---------- reading ----------
  function get(id) {
    const r = records.get(id);
    return r && !r.deleted ? r : null;
  }

  function all(type) {
    const out = [];
    for (const r of records.values()) if (r.type === type && !r.deleted) out.push(r);
    return out;
  }

  function counts() {
    let live = 0, dirty = 0;
    for (const r of records.values()) { if (!r.deleted) live++; if (r.dirty) dirty++; }
    return { live, dirty };
  }

  // ---------- writing ----------
  function newId(type) {
    const rand = crypto.randomUUID ? crypto.randomUUID() : Date.now().toString(36) + Math.random().toString(36).slice(2);
    return `${type}:${rand}`;
  }

  function stamp(prev) {
    // Never go backwards for the same record, even if this device's clock is behind.
    return Math.max(Date.now(), prev ? prev.updatedAt + 1 : 0);
  }

  async function put(type, data, id) {
    const key = id || data.id || newId(type);
    const prev = records.get(key);
    const clean = { ...data };
    delete clean.id;
    const rec = { id: key, type, data: clean, updatedAt: stamp(prev), deviceId, deleted: false, dirty: true };
    records.set(key, rec);
    await writeRecords([rec]);
    emit();
    syncSoon(1200);
    return rec;
  }

  // Merge fields into an existing record (or create it).
  function patch(type, id, fields) {
    const prev = get(id);
    return put(type, { ...(prev ? prev.data : {}), ...fields }, id);
  }

  async function remove(id) {
    const prev = records.get(id);
    if (!prev) return;
    const rec = { ...prev, data: {}, deleted: true, updatedAt: stamp(prev), deviceId, dirty: true };
    records.set(id, rec);
    await writeRecords([rec]);
    emit();
    syncSoon(1200);
  }

  // ---------- change notification ----------
  function onChange(fn) { listeners.add(fn); return () => listeners.delete(fn); }
  let emitQueued = false;
  function emit() {
    if (emitQueued) return;
    emitQueued = true;
    queueMicrotask(() => { emitQueued = false; for (const fn of listeners) fn(); });
  }

  // ---------- sync ----------
  function config() {
    return { server: kv.get('server', ''), token: kv.get('token', ''), deviceName: kv.get('deviceName', guessDeviceName()) };
  }

  function setConfig(next) {
    if ('server' in next) kv.set('server', String(next.server || '').trim().replace(/\/+$/, ''));
    if ('token' in next) kv.set('token', String(next.token || '').trim());
    if ('deviceName' in next) kv.set('deviceName', String(next.deviceName || '').trim());
    if ('server' in next) kv.set('lastSeq', 0); // a different server means a fresh pull
    syncSoon(50);
  }

  function guessDeviceName() {
    const ua = navigator.userAgent;
    if (/Android/i.test(ua)) return 'Android phone';
    if (/Windows/i.test(ua)) return 'Windows laptop';
    if (/Mac/i.test(ua)) return 'Mac';
    return 'Device';
  }

  function baseUrl() {
    const { server } = config();
    if (server) return server;
    return location.protocol.startsWith('http') ? location.origin : '';
  }

  // A link like http://192.168.1.5:8787/#pair=TOKEN pairs a device in one tap.
  function readPairingFromUrl() {
    const m = location.hash.match(/pair=([^&]+)/);
    if (!m) return false;
    kv.set('token', decodeURIComponent(m[1]));
    history.replaceState(null, '', location.pathname + location.search);
    return true;
  }

  function setState(state, message = '') {
    sync.state = state;
    sync.message = message;
    emit();
  }

  let timer = null;
  let running = false;
  let again = false;

  function syncSoon(delay) {
    clearTimeout(timer);
    timer = setTimeout(runSync, delay);
  }

  async function runSync() {
    if (running) { again = true; return; }
    const { token, deviceName } = config();
    const base = baseUrl();
    if (!base) return setState('offline', 'No server address set');
    if (!token) return setState('unpaired', 'Enter the sync token in Settings');
    if (!navigator.onLine) return setState('offline', 'No connection');

    running = true;
    setState('syncing');
    try {
      let more = true;
      let rounds = 0;
      while (more && rounds++ < 50) {
        const sent = [...records.values()].filter((r) => r.dirty).slice(0, 500);
        const res = await fetch(base + '/api/sync', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + token },
          body: JSON.stringify({
            deviceId, deviceName, lastSeq: kv.get('lastSeq', 0),
            changes: sent.map(({ dirty, ...r }) => r),
          }),
        });
        if (res.status === 401) { running = false; return setState('unpaired', 'Sync token was not accepted'); }
        if (!res.ok) throw new Error('Server answered ' + res.status);
        const body = await res.json();

        const changed = [];
        // Records we just sent are clean now, unless they were edited again meanwhile.
        for (const s of sent) {
          const cur = records.get(s.id);
          if (cur && cur.dirty && cur.updatedAt === s.updatedAt) { cur.dirty = false; changed.push(cur); }
        }
        for (const incoming of [...body.records, ...body.rejected]) {
          const cur = records.get(incoming.id);
          if (cur && cur.dirty && cur.updatedAt > incoming.updatedAt) continue; // our newer edit goes next round
          const rec = { id: incoming.id, type: incoming.type, data: incoming.data, updatedAt: incoming.updatedAt,
            deviceId: incoming.deviceId, deleted: incoming.deleted, dirty: false };
          records.set(rec.id, rec);
          changed.push(rec);
        }
        await writeRecords(changed);
        kv.set('lastSeq', body.lastSeq);
        more = body.more || [...records.values()].some((r) => r.dirty) && sent.length === 500;
      }
      sync.lastSyncAt = Date.now();
      kv.set('lastSyncAt', sync.lastSyncAt);
      running = false;
      setState('ok');
    } catch (err) {
      running = false;
      setState('offline', 'Server not reachable');
    }
    if (again) { again = false; syncSoon(200); }
  }

  // ---------- backup ----------
  function exportAll() {
    return {
      app: 'health-app', version: 1, exportedAt: new Date().toISOString(),
      records: [...records.values()].filter((r) => !r.deleted).map(({ dirty, ...r }) => r),
    };
  }

  async function importAll(payload) {
    if (!payload || !Array.isArray(payload.records)) throw new Error('Not a Health app backup file');
    const list = [];
    for (const r of payload.records) {
      if (!r.id || !r.type) continue;
      const cur = records.get(r.id);
      if (cur && cur.updatedAt >= r.updatedAt) continue;
      const rec = { id: r.id, type: r.type, data: r.data || {}, updatedAt: stamp(cur), deviceId, deleted: false, dirty: true };
      records.set(rec.id, rec);
      list.push(rec);
    }
    await writeRecords(list);
    emit();
    syncSoon(100);
    return list.length;
  }

  return { init, get, all, put, patch, remove, onChange, counts, sync, syncNow: () => syncSoon(0),
    config, setConfig, baseUrl, deviceId, exportAll, importAll, kv };
})();
