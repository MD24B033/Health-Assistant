# Health Timeline: laptop + Android

The cross-platform version of the app. It runs on your Windows laptop and your
Android phone, both use the same backend, and they stay in sync.

```
app/
├── server/server.js     sync server + serves the app (Node 22, no npm install)
├── client/              the app itself (works offline, installable)
│   ├── app.js           screens: Today, Routine, Mind, Records, Trends, Settings
│   ├── store.js         local database (IndexedDB) + background sync
│   └── catalog.js       your routine, habits, guide, thinking patterns: edit freely
├── test/sync.test.js    two-device sync test
├── data/                created on first run: health.db + token.txt (git-ignored)
└── start.cmd            double-click to start
```

## Start it

Double-click `start.cmd`, or run:

```powershell
cd app; node server/server.js
```

The first time, Windows asks whether Node may use the network. Allow it on
**private networks**, otherwise your phone can't connect.

Then open <http://localhost:8787> on the laptop. Go to **Settings** and paste the
token from `app/data/token.txt` into **Sync token**. This only needs doing once.

## Connect your phone

1. Phone on the same Wi-Fi as the laptop.
2. On the laptop, open **Settings → Connect your phone** and scan the QR code with
   the phone's camera, or type the link it shows into Chrome on the phone. The
   link carries the token, so the phone pairs itself.
3. In Chrome's menu, tap **Add to Home screen**.

## How sync works

- Each device keeps a **full copy** of your data, so the app works without a
  connection. Edits made while away from Wi-Fi are uploaded the next time the
  phone can reach the laptop.
- The laptop's server is the meeting point: `app/data/health.db` (SQLite).
- Sync runs on every change, every 30 s, and when the app comes back to the
  foreground. The pill at the top right shows the state; tap it to sync now.
- If the same record is edited on both devices before they sync, the later edit
  wins for that record.
- Deletes sync too.

## Known limits

- **The laptop has to be on, with the server running, for the phone to sync.**
  The phone still works offline and catches up later.
- **On the phone over plain Wi-Fi (http)**, Chrome won't treat the app as fully
  offline-capable: your data is stored on the phone, but the page itself needs
  the laptop to load. To get a proper installed app that opens anywhere (and sync
  away from home), use [Tailscale](https://tailscale.com) (free): install it on
  both devices, then run `tailscale serve --bg 8787` on the laptop and open the
  `https://…ts.net` address it prints on the phone.
- The QR code is drawn with a small script from cdnjs, so it needs internet. The
  link below it works without one.

## Backups

**Settings → Download backup** saves a `.json` copy of everything. You can also
just copy `app/data/health.db` (stop the server first).

## Test

```powershell
cd app; node test/sync.test.js
```
