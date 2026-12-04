// Health Timeline: the UI. Plain JavaScript with no build step, rendered from
// the local Store, which syncs in the background. See store.js and catalog.js.

'use strict';

// ---------- small helpers ----------
const $ = (s, el = document) => el.querySelector(s);
const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const pad = (n) => String(n).padStart(2, '0');
const dayKey = (d = new Date()) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
const parseDay = (k) => { const [y, m, d] = k.split('-').map(Number); return new Date(y, m - 1, d); };
const addDays = (k, n) => { const d = parseDay(k); d.setDate(d.getDate() + n); return dayKey(d); };
const fmtDay = (k, opts = { weekday: 'short', day: 'numeric', month: 'short' }) => parseDay(k).toLocaleDateString(undefined, opts);
const hm = (min) => `${pad(Math.floor(min / 60) % 24)}:${pad(min % 60)}`;
const nowInput = () => { const d = new Date(); return `${dayKey(d)}T${pad(d.getHours())}:${pad(d.getMinutes())}`; };
const isNum = (v) => typeof v === 'number' && Number.isFinite(v);
const avg = (xs) => xs.length ? xs.reduce((a, b) => a + b, 0) / xs.length : null;
const round = (v, p = 1) => (v == null ? '–' : Number(v.toFixed(p)).toString());

function fmtWhen(v) {
  if (!v) return '';
  if (v.includes('T')) {
    return new Date(v).toLocaleString(undefined, { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' });
  }
  return parseDay(v).toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' });
}
const whenMs = (v) => (v ? (v.includes('T') ? new Date(v).getTime() : parseDay(v).getTime()) : 0);

function toast(msg) {
  const el = $('#toast');
  el.textContent = msg;
  el.classList.add('show');
  clearTimeout(toast.t);
  toast.t = setTimeout(() => el.classList.remove('show'), 2200);
}

// ---------- UI state ----------
const ui = {
  tab: Store.kv.get('tab', 'today'),
  day: dayKey(),
  recordsTab: Store.kv.get('recordsTab', 'medication'),
  range: Store.kv.get('range', 30),
  status: null,
};

const ICONS = {
  today: '<path d="M12 3v2m0 14v2m9-9h-2M5 12H3m15.4-6.4-1.4 1.4M7 17l-1.4 1.4m12.8 0L17 17M7 7 5.6 5.6"/><circle cx="12" cy="12" r="4"/>',
  routine: '<rect x="4" y="5" width="16" height="16" rx="2"/><path d="M8 3v4m8-4v4M4 10h16m-11 4 2 2 4-4"/>',
  mind: '<path d="M12 21c-4-3-8-6-8-11a4.5 4.5 0 0 1 8-2.8A4.5 4.5 0 0 1 20 10c0 5-4 8-8 11z"/>',
  records: '<path d="M7 3h7l5 5v13H7z"/><path d="M14 3v5h5M10 13h6m-6 4h6"/>',
  trends: '<path d="M4 19h16M5 15l4-5 4 3 6-7"/>',
  settings: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>',
};
const TABS = [
  { id: 'today', label: 'Today' },
  { id: 'routine', label: 'Routine' },
  { id: 'mind', label: 'Mind' },
  { id: 'records', label: 'Records' },
  { id: 'trends', label: 'Trends' },
  { id: 'settings', label: 'Settings' },
];
const svgIcon = (id) => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICONS[id]}</svg>`;

// ---------- record schemas (drive the generic editor and lists) ----------
const SCHEMAS = {
  medication: {
    label: 'Medications', one: 'medication or supplement', icon: '💊',
    fields: [
      { k: 'name', label: 'Name', type: 'text', req: true, full: true },
      { k: 'dose', label: 'Dose', type: 'text', ph: 'e.g. 500 mg' },
      { k: 'frequency', label: 'How often', type: 'text', ph: 'e.g. once at night' },
      { k: 'kind', label: 'Type', type: 'select', options: [['medication', 'Medication'], ['supplement', 'Supplement'], ['topical', 'Skin / topical']], def: 'medication' },
      { k: 'status', label: 'Status', type: 'select', options: [['active', 'Taking now'], ['paused', 'Paused'], ['stopped', 'Stopped']], def: 'active' },
      { k: 'startDate', label: 'Started', type: 'date', def: () => dayKey() },
      { k: 'endDate', label: 'Stopped', type: 'date' },
      { k: 'reason', label: 'What it is for', type: 'text', full: true },
      { k: 'notes', label: 'Notes / side effects', type: 'textarea', full: true },
    ],
    title: (d) => d.name,
    sub: (d) => [d.dose, d.frequency, d.reason].filter(Boolean).join(' · '),
    badge: (d) => ({ active: 'Taking', paused: 'Paused', stopped: 'Stopped' }[d.status] || ''),
    sort: (d) => (d.status === 'active' ? 2e13 : 0) + whenMs(d.startDate),
  },
  appointment: {
    label: 'Appointments', one: 'appointment', icon: '🩺',
    fields: [
      { k: 'when', label: 'When', type: 'datetime', req: true, def: nowInput },
      { k: 'doctor', label: 'Doctor / clinic', type: 'text' },
      { k: 'place', label: 'Where', type: 'text' },
      { k: 'reason', label: 'Reason', type: 'text', full: true },
      { k: 'questions', label: 'Questions to ask', type: 'textarea', full: true, ph: 'One per line' },
      { k: 'outcome', label: 'What was said / decided', type: 'textarea', full: true },
    ],
    title: (d) => d.reason || d.doctor || 'Appointment',
    sub: (d) => [fmtWhen(d.when), d.doctor, d.place].filter(Boolean).join(' · '),
    badge: (d) => (whenMs(d.when) > Date.now() ? 'Upcoming' : ''),
    sort: (d) => whenMs(d.when),
  },
  symptom: {
    label: 'Symptoms', one: 'symptom', icon: '🤒',
    fields: [
      { k: 'when', label: 'When', type: 'datetime', req: true, def: nowInput },
      { k: 'title', label: 'What', type: 'text', req: true, ph: 'e.g. headache, hair fall, acne flare' },
      { k: 'severity', label: 'Severity', type: 'range', min: 0, max: 10, def: 4 },
      { k: 'area', label: 'Body area', type: 'text' },
      { k: 'notes', label: 'Notes / possible trigger', type: 'textarea', full: true },
    ],
    title: (d) => d.title,
    sub: (d) => [fmtWhen(d.when), d.area].filter(Boolean).join(' · '),
    badge: (d) => (isNum(d.severity) ? `${d.severity}/10` : ''),
    sort: (d) => whenMs(d.when),
  },
  lab: {
    label: 'Lab results', one: 'lab result', icon: '🧪',
    fields: [
      { k: 'date', label: 'Date', type: 'date', req: true, def: () => dayKey() },
      { k: 'name', label: 'Test', type: 'text', req: true, ph: 'e.g. Vitamin D, Ferritin, TSH', list: 'lab-names' },
      { k: 'value', label: 'Value', type: 'number', req: true },
      { k: 'unit', label: 'Unit', type: 'text' },
      { k: 'low', label: 'Range low', type: 'number' },
      { k: 'high', label: 'Range high', type: 'number' },
      { k: 'notes', label: 'Notes', type: 'textarea', full: true },
    ],
    title: (d) => d.name,
    sub: (d) => [fmtWhen(d.date), rangeText(d)].filter(Boolean).join(' · '),
    badge: (d) => `${d.value ?? ''} ${d.unit || ''}`.trim(),
    sort: (d) => whenMs(d.date),
  },
  note: {
    label: 'Notes', one: 'note', icon: '📝',
    fields: [
      { k: 'date', label: 'Date', type: 'date', def: () => dayKey() },
      { k: 'title', label: 'Title', type: 'text', req: true },
      { k: 'body', label: 'Note', type: 'textarea', full: true },
    ],
    title: (d) => d.title,
    sub: (d) => [fmtWhen(d.date), (d.body || '').slice(0, 90)].filter(Boolean).join(' · '),
    sort: (d) => whenMs(d.date),
  },
  thought: {
    label: 'Thought records', one: 'thought record', icon: '🧠',
    intro: 'Catch a loop, look at it on paper, and write a more balanced version. Takes about five minutes.',
    fields: [
      { k: 'when', label: 'When', type: 'datetime', def: nowInput },
      { k: 'situation', label: 'Situation: what happened?', type: 'textarea', full: true, req: true },
      { k: 'thought', label: 'The automatic thought', type: 'textarea', full: true, ph: 'What went through your mind?' },
      { k: 'emotion', label: 'Feeling', type: 'text', ph: 'e.g. anxious, jealous, ashamed' },
      { k: 'before', label: 'How strong (before)', type: 'range', min: 0, max: 100, step: 5, def: 60 },
      { k: 'patterns', label: 'Thinking patterns', type: 'chips', options: CATALOG.patterns.map((p) => [p.id, p.label]), full: true },
      { k: 'evidenceFor', label: 'Evidence for the thought', type: 'textarea', full: true },
      { k: 'evidenceAgainst', label: 'Evidence against it', type: 'textarea', full: true },
      { k: 'friend', label: 'What would I tell a friend in this situation?', type: 'textarea', full: true },
      { k: 'balanced', label: 'A more balanced thought', type: 'textarea', full: true },
      { k: 'after', label: 'How strong (after)', type: 'range', min: 0, max: 100, step: 5, def: 40 },
    ],
    title: (d) => d.thought || d.situation,
    sub: (d) => [fmtWhen(d.when), (d.patterns || []).map(patternLabel).join(', ')].filter(Boolean).join(' · '),
    badge: (d) => (isNum(d.before) && isNum(d.after) ? `${d.before} → ${d.after}` : ''),
    sort: (d) => whenMs(d.when),
  },
  woop: {
    label: 'WOOP plans', one: 'WOOP plan', icon: '🎯',
    intro: 'Turn a daydream into a real step: Wish, Outcome, Obstacle, Plan. Imagine the best outcome briefly, then face what is in the way.',
    fields: [
      { k: 'wish', label: 'Wish: what do you want?', type: 'text', req: true, full: true },
      { k: 'outcome', label: 'Outcome: the best result, pictured briefly', type: 'textarea', full: true },
      { k: 'obstacle', label: 'Obstacle: what in you stands in the way?', type: 'textarea', full: true },
      { k: 'plan', label: 'Plan: "If [obstacle], then I will …"', type: 'textarea', full: true },
      { k: 'status', label: 'Status', type: 'select', options: [['active', 'Working on it'], ['done', 'Done'], ['dropped', 'Let go']], def: 'active' },
      { k: 'date', label: 'Created', type: 'date', def: () => dayKey() },
    ],
    title: (d) => d.wish,
    sub: (d) => d.plan || '',
    badge: (d) => ({ active: 'Active', done: 'Done', dropped: 'Let go' }[d.status] || ''),
    sort: (d) => (d.status === 'active' ? 2e13 : 0) + whenMs(d.date),
  },
};
const RECORD_TABS = ['medication', 'appointment', 'symptom', 'lab', 'note'];

function patternLabel(id) { return (CATALOG.patterns.find((p) => p.id === id) || { label: id }).label; }
function rangeText(d) {
  if (isNum(d.low) && isNum(d.high)) return `range ${d.low}–${d.high}`;
  if (isNum(d.low)) return `range ≥ ${d.low}`;
  if (isNum(d.high)) return `range ≤ ${d.high}`;
  return '';
}

function sortedRecords(type) {
  const s = SCHEMAS[type];
  return Store.all(type).sort((a, b) => s.sort(b.data) - s.sort(a.data));
}

// ---------- day data ----------
const checkin = (k) => (Store.get('checkin:' + k) || { data: {} }).data;
const tally = (k) => (Store.get('tally:' + k) || { data: {} }).data;
const dayLog = (k) => (Store.get('routine:' + k) || { data: {} }).data;
const doneSet = (k) => new Set(dayLog(k).done || []);
const routineConfig = () => ({ ...CATALOG.routineDefaults, ...((Store.get('config:routine') || {}).data || {}) });

function toggleDone(k, id, on) {
  const done = doneSet(k);
  if (on) done.add(id); else done.delete(id);
  return Store.patch('routine', 'routine:' + k, { done: [...done] });
}

function studyMinutes(k) {
  const done = doneSet(k);
  return CATALOG.items.filter((i) => i.kind === 'study' && done.has(i.id)).reduce((a, i) => a + i.dur, 0);
}

function nowAndNext(date = new Date()) {
  const items = itemsForDate(date);
  const m = date.getHours() * 60 + date.getMinutes();
  const now = [...items].reverse().find((i) => i.start <= m) || items[items.length - 1];
  const next = items.find((i) => i.start > m) || items[0];
  return { now, next };
}

// ---------- form rendering ----------
function fieldHtml(f, v) {
  const id = 'f-' + f.k;
  const val = v ?? '';
  const wrap = (inner, extra = '') => `<label class="field ${f.full ? 'full' : ''}" for="${id}"><span>${esc(f.label)}${extra}</span>${inner}</label>`;
  switch (f.type) {
    case 'textarea':
      return wrap(`<textarea id="${id}" name="${f.k}" placeholder="${esc(f.ph || '')}">${esc(val)}</textarea>`);
    case 'number':
      return wrap(`<input id="${id}" name="${f.k}" type="number" step="any" inputmode="decimal" value="${esc(val)}">`);
    case 'date':
      return wrap(`<input id="${id}" name="${f.k}" type="date" value="${esc(val)}">`);
    case 'datetime':
      return wrap(`<input id="${id}" name="${f.k}" type="datetime-local" value="${esc(val)}">`);
    case 'select':
      return wrap(`<select id="${id}" name="${f.k}">${f.options.map(([o, l]) => `<option value="${esc(o)}" ${o === val ? 'selected' : ''}>${esc(l)}</option>`).join('')}</select>`);
    case 'range':
      return wrap(`<input id="${id}" name="${f.k}" type="range" min="${f.min}" max="${f.max}" step="${f.step || 1}" value="${esc(val === '' ? f.min : val)}" data-out="${id}-out">`,
        `: <b id="${id}-out">${esc(val === '' ? f.min : val)}</b>`);
    case 'chips': {
      const set = new Set(val || []);
      return `<div class="field full"><span class="small muted" style="font-weight:500">${esc(f.label)}</span>
        <div class="chips" data-chips="${f.k}" style="margin-top:6px">${f.options.map(([o, l]) => `<button type="button" class="chip" data-action="chip" data-v="${esc(o)}" aria-pressed="${set.has(o)}">${esc(l)}</button>`).join('')}</div></div>`;
    }
    default:
      return wrap(`<input id="${id}" name="${f.k}" type="text" value="${esc(val)}" placeholder="${esc(f.ph || '')}" ${f.list ? `list="${f.list}"` : ''} autocomplete="off">`);
  }
}

function readForm(root, fields) {
  const out = {};
  for (const f of fields) {
    if (f.type === 'chips') {
      out[f.k] = [...root.querySelectorAll(`[data-chips="${f.k}"] [aria-pressed="true"]`)].map((b) => b.dataset.v);
      continue;
    }
    const el = root.querySelector(`[name="${f.k}"]`);
    if (!el) continue;
    const raw = el.value.trim();
    if (f.type === 'number' || f.type === 'range') out[f.k] = raw === '' ? null : Number(raw);
    else out[f.k] = raw;
  }
  return out;
}

// ---------- sheet (modal) ----------
function openSheet({ title, body, foot, onMount }) {
  const root = $('#sheet-root');
  root.innerHTML = `<div class="backdrop" data-sheet-backdrop>
    <div class="sheet" role="dialog" aria-modal="true" aria-label="${esc(title)}">
      <div class="sheet-head"><h2>${esc(title)}</h2><button class="btn icon" data-action="close-sheet" aria-label="Close">✕</button></div>
      <div class="sheet-body">${body}</div>
      ${foot ? `<div class="sheet-foot">${foot}</div>` : ''}
    </div></div>`;
  const sheet = root.querySelector('.sheet');
  onMount && onMount(sheet);
  const first = sheet.querySelector('input:not([type=range]), textarea, select');
  if (first && matchMedia('(min-width: 761px)').matches) first.focus();
  return sheet;
}
function closeSheet() { $('#sheet-root').innerHTML = ''; if (pendingRender) render(); }

function editRecord(type, id, preset = {}) {
  const s = SCHEMAS[type];
  const rec = id ? Store.get(id) : null;
  const data = rec ? rec.data : Object.fromEntries(s.fields.map((f) => [f.k, typeof f.def === 'function' ? f.def() : f.def]).filter(([, v]) => v !== undefined));
  Object.assign(data, preset);
  const labNames = type === 'lab' ? `<datalist id="lab-names">${[...new Set(Store.all('lab').map((r) => r.data.name))].map((n) => `<option value="${esc(n)}">`).join('')}</datalist>` : '';
  const sheet = openSheet({
    title: (rec ? 'Edit ' : 'New ') + s.one,
    body: `${s.intro && !rec ? `<p class="muted small" style="margin-top:0">${esc(s.intro)}</p>` : ''}
      <form class="fields" data-form onsubmit="return false">${s.fields.map((f) => fieldHtml(f, data[f.k])).join('')}</form>${labNames}`,
    foot: `${rec ? '<button class="btn danger" data-action="delete-record">Delete</button>' : ''}<span class="spacer"></span>
      <button class="btn" data-action="close-sheet">Cancel</button><button class="btn primary" data-action="save-record">Save</button>`,
  });
  sheet.dataset.type = type;
  sheet.dataset.id = id || '';
}

async function saveRecordFromSheet(sheet) {
  const type = sheet.dataset.type;
  const s = SCHEMAS[type];
  const data = readForm(sheet, s.fields);
  const missing = s.fields.filter((f) => f.req && (data[f.k] === '' || data[f.k] == null));
  if (missing.length) {
    toast('Please fill in: ' + missing.map((f) => f.label.replace(/:.*$/, '')).join(', '));
    const el = sheet.querySelector(`[name="${missing[0].k}"]`);
    el && el.focus();
    return;
  }
  await Store.put(type, data, sheet.dataset.id || undefined);
  closeSheet();
  toast('Saved');
}

// ---------- charts ----------
// series: [{ label, color, values: (number|null)[] }] aligned with xs (numbers).
function lineChart(xs, series, opts = {}) {
  const W = 640, H = opts.height || 170, L = 34, R = 10, T = 10, B = 24;
  const all = series.flatMap((s) => s.values.filter(isNum));
  if (!all.length) return '<div class="empty">No data in this range yet.</div>';
  let min = opts.min ?? Math.min(...all), max = opts.max ?? Math.max(...all);
  if (opts.band) { min = Math.min(min, opts.band[0] ?? min); max = Math.max(max, opts.band[1] ?? max); }
  if (min === max) { min -= 1; max += 1; }
  if (opts.min == null) { const p = (max - min) * 0.1; min -= p; max += p; }
  const x0 = Math.min(...xs), x1 = Math.max(...xs);
  const X = (x) => L + (x1 === x0 ? 0.5 : (x - x0) / (x1 - x0)) * (W - L - R);
  const Y = (v) => T + (1 - (v - min) / (max - min)) * (H - T - B);
  const ticks = 4;
  let g = '';
  for (let i = 0; i <= ticks; i++) {
    const v = min + ((max - min) * i) / ticks;
    g += `<line class="grid-line" x1="${L}" x2="${W - R}" y1="${Y(v)}" y2="${Y(v)}"/><text x="${L - 6}" y="${Y(v) + 4}" text-anchor="end">${round(v, Math.abs(max - min) < 10 ? 1 : 0)}</text>`;
  }
  if (opts.band) {
    const [lo, hi] = [opts.band[0] ?? min, opts.band[1] ?? max];
    g = `<rect class="band" x="${L}" width="${W - L - R}" y="${Y(hi)}" height="${Math.max(0, Y(lo) - Y(hi))}"/>` + g;
  }
  const labels = opts.xLabels || [];
  for (const [x, text, anchor] of labels) g += `<text x="${X(x)}" y="${H - 6}" text-anchor="${anchor || 'middle'}">${esc(text)}</text>`;
  for (const s of series) {
    let d = '', pen = false;
    s.values.forEach((v, i) => {
      if (!isNum(v)) { pen = false; return; }
      d += `${pen ? 'L' : 'M'}${X(xs[i]).toFixed(1)},${Y(v).toFixed(1)}`;
      pen = true;
    });
    g += `<path class="line" d="${d}" stroke="${s.color}"/>`;
    s.values.forEach((v, i) => { if (isNum(v)) g += `<circle cx="${X(xs[i])}" cy="${Y(v)}" r="2.8" fill="${s.color}"><title>${esc(s.label)}: ${round(v)}</title></circle>`; });
  }
  const legend = series.length > 1 ? `<div class="legend">${series.map((s) => `<span><i style="background:${s.color}"></i>${esc(s.label)}</span>`).join('')}</div>` : '';
  return `<svg class="chart" viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(series.map((s) => s.label).join(', '))} chart">${g}</svg>${legend}`;
}

// ---------- views ----------
function scaleHtml(k, label, value, lowText, highText, emoji) {
  return `<div class="scale"><div class="scale-head"><span>${esc(label)}</span><span>${value ? `<b>${value}/5</b>` : `${esc(lowText)} → ${esc(highText)}`}</span></div>
    <div class="scale-btns">${[1, 2, 3, 4, 5].map((n) => `<button type="button" data-action="scale" data-k="${k}" data-v="${n}" aria-pressed="${value === n}" aria-label="${esc(label)} ${n} of 5">${emoji ? emoji[n - 1] : n}</button>`).join('')}</div></div>`;
}

function numField(k, label, value, ph = '', step = 'any') {
  return `<label class="field"><span>${esc(label)}</span><input type="number" inputmode="decimal" step="${step}" data-ci="${k}" value="${value ?? ''}" placeholder="${esc(ph)}"></label>`;
}

function viewToday() {
  const k = ui.day;
  const isToday = k === dayKey();
  const c = checkin(k);
  const t = tally(k);
  const done = doneSet(k);
  const date = parseDay(k);

  let html = `<div class="row" style="margin-bottom:14px">
      <button class="btn icon" data-action="day" data-d="-1" aria-label="Previous day">‹</button>
      <div style="flex:1;text-align:center"><b>${isToday ? 'Today' : fmtDay(k, { weekday: 'long' })}</b><div class="muted small">${fmtDay(k, { day: 'numeric', month: 'long', year: 'numeric' })}</div></div>
      <button class="btn icon" data-action="day" data-d="1" aria-label="Next day" ${isToday ? 'disabled' : ''}>›</button>
    </div>`;

  // Supportive nudge if mood has been low on most recent days.
  const recent = [0, 1, 2, 3, 4, 5, 6].map((i) => checkin(addDays(dayKey(), -i)).mood).filter(isNum);
  if (recent.length >= 3 && recent.filter((m) => m <= 2).length >= 3) {
    html += `<div class="card warn" style="margin-bottom:14px"><h2>You've had several low days</h2>
      <p style="margin:8px 0 0">That's worth taking seriously, not pushing through alone. Talk to someone you trust this week, or your college counsellor or a doctor. Low mood is very treatable. If you ever feel unsafe, call Tele-MANAS on <b>14416</b> (free, 24/7, India).</p></div>`;
  }

  html += '<div class="grid">';

  // Now / next (today only)
  if (isToday) {
    const { now, next } = nowAndNext();
    html += `<div class="card highlight"><div class="card-head"><h2>Right now</h2><span class="tag accent">${hm(now.start)}</span></div>
      <div class="row"><span style="font-size:26px">${KIND_ICON[now.kind]}</span><div><b>${esc(now.title)}</b><div class="muted small">${esc(now.detail)}</div></div></div>
      <div class="muted small" style="margin-top:10px">Next at ${hm(next.start)}: ${esc(next.title)}</div></div>`;
  }

  // Check-in
  html += `<div class="card"><div class="card-head"><h2>Check-in</h2>${c.mood ? '<span class="tag accent">saved</span>' : ''}</div><div class="stack">
    ${scaleHtml('mood', 'Mood', c.mood, 'low', 'great', ['😞', '😕', '😐', '🙂', '😄'])}
    ${scaleHtml('energy', 'Energy', c.energy, 'drained', 'full')}
    ${scaleHtml('stress', 'Stress / anxiety', c.stress, 'calm', 'very high')}
    ${scaleHtml('connected', 'Felt connected to people', c.connected, 'lonely', 'connected')}
  </div></div>`;

  // Body & time
  html += `<div class="card"><h2>Sleep, movement, time</h2><div class="fields">
    ${numField('sleepHours', 'Sleep (hours)', c.sleepHours, '7.5', '0.25')}
    ${numField('exerciseMin', 'Exercise (min)', c.exerciseMin, '45', '5')}
    ${numField('socialMin', 'Time with people (min)', c.socialMin, '30', '5')}
    ${numField('daydreamMin', 'Daydreaming (min, rough)', c.daydreamMin, '0', '5')}
    ${numField('screenMin', 'Scrolling / screen (min)', c.screenMin, '', '5')}
  </div></div>`;

  html += `<div class="card"><h2>Body</h2><div class="fields">
    ${numField('weight', 'Weight (kg)', c.weight, '', '0.1')}
    ${numField('waist', 'Waist (cm)', c.waist, '', '0.5')}
    ${numField('restingHR', 'Resting HR (bpm)', c.restingHR, '', '1')}
    ${numField('bpSys', 'BP systolic', c.bpSys, '120', '1')}
    ${numField('bpDia', 'BP diastolic', c.bpDia, '80', '1')}
  </div></div>`;

  // Counters
  html += `<div class="card"><h2>Caught it</h2><p class="muted small" style="margin:-6px 0 6px">Tap when you notice a loop. Noticing is the skill, not a failure.</p>
    ${CATALOG.counters.map((ct) => `<div class="counter"><span style="font-size:20px">${ct.icon}</span><span class="label">${esc(ct.label)}</span>
      <button class="btn icon small" data-action="count" data-k="${ct.id}" data-d="-1" aria-label="Decrease">−</button>
      <span class="num">${t[ct.id] || 0}</span>
      <button class="btn icon small" data-action="count" data-k="${ct.id}" data-d="1" aria-label="Increase">+</button></div>`).join('')}
  </div>`;

  // Habits
  html += `<div class="card"><div class="card-head"><h2>Habits</h2><span class="tag">${CATALOG.habits.filter((h) => done.has(h.id)).length}/${CATALOG.habits.length}</span></div>
    ${CATALOG.habits.map((h) => `<label class="check ${done.has(h.id) ? 'done' : ''}"><input type="checkbox" data-done="${h.id}" ${done.has(h.id) ? 'checked' : ''}>
      <div><div class="c-title">${esc(h.title)}</div><div class="c-detail">${esc(h.detail)}</div></div></label>`).join('')}
  </div>`;

  // Medications taken
  const meds = Store.all('medication').filter((r) => r.data.status === 'active');
  html += `<div class="card"><div class="card-head"><h2>Medications & supplements</h2><button class="btn small" data-action="new" data-type="medication">+ Add</button></div>
    ${meds.length ? meds.map((r) => `<label class="check ${done.has('med:' + r.id) ? 'done' : ''}"><input type="checkbox" data-done="med:${esc(r.id)}" ${done.has('med:' + r.id) ? 'checked' : ''}>
      <div><div class="c-title">${esc(r.data.name)}</div><div class="c-detail">${esc([r.data.dose, r.data.frequency].filter(Boolean).join(' · '))}</div></div></label>`).join('')
    : '<div class="empty">Nothing you are currently taking. Add one to tick it off daily.</div>'}
  </div>`;

  // Upcoming appointment
  const upcoming = Store.all('appointment').filter((r) => whenMs(r.data.when) > Date.now()).sort((a, b) => whenMs(a.data.when) - whenMs(b.data.when))[0];
  if (upcoming) {
    html += `<div class="card"><h2>Next appointment</h2><button class="list-item" data-action="edit" data-type="appointment" data-id="${esc(upcoming.id)}">
      <span class="li-icon">🩺</span><span class="li-main"><span class="li-title">${esc(SCHEMAS.appointment.title(upcoming.data))}</span><div class="li-sub">${esc(SCHEMAS.appointment.sub(upcoming.data))}</div></span></button></div>`;
  }

  // Reflection
  html += `<div class="card"><h2>Reflection</h2><div class="stack">
    <label class="field"><span>One real win today (however small)</span><textarea data-ci="win" placeholder="e.g. finished Block 3, called a friend">${esc(c.win || '')}</textarea></label>
    <label class="field"><span>Notes</span><textarea data-ci="note">${esc(c.note || '')}</textarea></label>
    <div class="row wrap"><button class="btn small" data-action="new" data-type="symptom">+ Log symptom</button><button class="btn small" data-action="new" data-type="thought">+ Thought record</button></div>
  </div></div>`;

  html += '</div>';
  return html;
}

function viewRoutine() {
  const k = ui.day;
  const date = parseDay(k);
  const isToday = k === dayKey();
  const done = doneSet(k);
  const items = itemsForDate(date);
  const nowItem = isToday ? nowAndNext().now : null;
  const cfg = routineConfig();
  const studyToday = studyMinutes(k);
  const fullDay = items.filter((i) => i.kind === 'study').reduce((a, i) => a + i.dur, 0);
  let planMinutes = 0, dayIndex = null;
  for (let i = 0; i < cfg.planDays; i++) {
    const d = addDays(cfg.planStart, i);
    planMinutes += studyMinutes(d);
    if (d === k) dayIndex = i + 1;
  }
  const planPct = Math.min(100, (planMinutes / 60 / cfg.targetHours) * 100);

  let html = `<div class="row" style="margin-bottom:14px">
      <button class="btn icon" data-action="day" data-d="-1" aria-label="Previous day">‹</button>
      <div style="flex:1;text-align:center"><b>${fmtDay(k, { weekday: 'long', day: 'numeric', month: 'short' })}</b>
      <div class="muted small">${dayIndex ? `Day ${dayIndex} of ${cfg.planDays}` : 'Outside the study plan'}</div></div>
      <button class="btn icon" data-action="day" data-d="1" aria-label="Next day">›</button></div>`;

  html += `<div class="grid"><div class="card"><h2>Study</h2><div class="stat-row">
      <div class="stat"><div class="v">${round(studyToday / 60)} h</div><div class="l">today of ${round(fullDay / 60)} h</div></div>
      <div class="stat"><div class="v">${round(planMinutes / 60)} h</div><div class="l">plan total of ${cfg.targetHours} h</div></div>
    </div><div class="progress" style="margin-top:12px"><div style="width:${planPct}%"></div></div></div>
    <div class="card"><h2>Food spend</h2><label class="field"><span>Spent on food today (₹)</span>
      <input type="number" inputmode="decimal" data-rl="foodSpend" value="${dayLog(k).foodSpend ?? ''}"></label></div></div>`;

  html += `<div class="card" style="margin-top:14px"><div class="card-head"><h2>Schedule</h2><span class="tag">${items.filter((i) => done.has(i.id)).length}/${items.length}</span></div>
    ${items.map((i) => `<label class="check ${done.has(i.id) ? 'done' : ''} ${nowItem && nowItem.id === i.id ? 'now' : ''}">
      <input type="checkbox" data-done="${i.id}" ${done.has(i.id) ? 'checked' : ''}>
      <span class="time">${hm(i.start)}</span>
      <div style="flex:1"><div class="c-title">${KIND_ICON[i.kind]} ${esc(i.title)}</div><div class="c-detail">${esc(i.detail)}</div></div></label>`).join('')}
  </div>`;

  html += `<h3 class="section-title">Guide</h3><div class="card">${CATALOG.guide.map((g) => `<details class="guide"><summary>${esc(g.title)}</summary>
    <ul>${g.points.map((p) => `<li>${esc(p)}</li>`).join('')}</ul></details>`).join('')}</div>`;
  return html;
}

function recordList(type, list, emptyText) {
  const s = SCHEMAS[type];
  if (!list.length) return `<div class="empty">${esc(emptyText || `No ${s.label.toLowerCase()} yet.`)}</div>`;
  return `<div class="list">${list.map((r) => {
    const badge = s.badge ? s.badge(r.data) : '';
    return `<button class="list-item" data-action="edit" data-type="${type}" data-id="${esc(r.id)}">
      <span class="li-icon">${s.icon}</span>
      <span class="li-main"><span class="li-title">${esc(s.title(r.data) || 'Untitled')}</span><div class="li-sub">${esc(s.sub(r.data))}</div></span>
      ${badge ? `<span class="tag">${esc(badge)}</span>` : ''}</button>`;
  }).join('')}</div>`;
}

function viewMind() {
  const thoughts = sortedRecords('thought');
  const woops = sortedRecords('woop');
  const since = Date.now() - 30 * 864e5;
  const counts = {};
  for (const r of thoughts) if (whenMs(r.data.when) >= since) for (const p of r.data.patterns || []) counts[p] = (counts[p] || 0) + 1;
  const top = Object.entries(counts).sort((a, b) => b[1] - a[1]);
  const week = [0, 1, 2, 3, 4, 5, 6].map((i) => tally(addDays(dayKey(), -i)));
  const weekSum = (id) => week.reduce((a, t) => a + (t[id] || 0), 0);
  const drops = thoughts.filter((r) => isNum(r.data.before) && isNum(r.data.after)).map((r) => r.data.before - r.data.after);

  let html = `<div class="row wrap" style="margin-bottom:14px">
    <button class="btn primary" data-action="new" data-type="thought">+ Thought record</button>
    <button class="btn" data-action="new" data-type="woop">+ WOOP plan</button></div>`;

  html += `<div class="grid">
    <div class="card"><h2>Last 7 days</h2><div class="stat-row">
      ${CATALOG.counters.map((ct) => `<div class="stat"><div class="v">${weekSum(ct.id)}</div><div class="l">${ct.icon} ${esc(ct.label)}</div></div>`).join('')}
    </div>${drops.length ? `<p class="muted small" style="margin:12px 0 0">Thought records lowered the feeling's strength by <b>${round(avg(drops), 0)} points</b> on average (${drops.length} records).</p>` : ''}</div>
    <div class="card"><h2>Your common patterns (30 days)</h2>
      ${top.length ? `<div class="chips">${top.map(([p, n]) => `<span class="chip" aria-pressed="true">${esc(patternLabel(p))} · ${n}</span>`).join('')}</div>`
        : '<div class="empty">Tag patterns in your thought records and they will show up here.</div>'}</div>
  </div>`;

  html += `<h3 class="section-title">WOOP plans</h3><div class="card">${recordList('woop', woops, 'No plans yet. Next time a daydream pulls you in, turn it into a WOOP.')}</div>`;
  html += `<h3 class="section-title">Thought records</h3><div class="card">${recordList('thought', thoughts, 'No thought records yet.')}</div>`;
  html += `<h3 class="section-title">Quick tools</h3><div class="grid">
    <div class="card"><h3>Friend test</h3><p class="muted" style="margin:6px 0 0">"What would I say to a friend who was in exactly this situation?" Say that to yourself.</p></div>
    <div class="card"><h3>Worry time</h3><p class="muted" style="margin:6px 0 0">Write the worry down, postpone it to a fixed 15 minutes later today, and go back to the task.</p></div>
    <div class="card"><h3>80% rule</h3><p class="muted" style="margin:6px 0 0">Decide what "done" means before starting. At 80%, submit. Nobody else sees the last 20%.</p></div>
    <div class="card"><h3>Pause</h3><p class="muted" style="margin:6px 0 0">When ego or anger flares: breathe out slowly three times, then decide whether to reply at all.</p></div>
  </div>`;
  return html;
}

function viewRecords() {
  const type = ui.recordsTab;
  const s = SCHEMAS[type];
  let list = sortedRecords(type);
  let html = `<div class="seg" role="group" aria-label="Record type" style="margin-bottom:14px">${RECORD_TABS.map((t) =>
    `<button data-action="records-tab" data-t="${t}" aria-pressed="${t === type}">${SCHEMAS[t].icon} ${esc(SCHEMAS[t].label)}</button>`).join('')}</div>`;
  html += `<div class="row" style="margin-bottom:10px"><input type="text" placeholder="Search ${esc(s.label.toLowerCase())}" data-search value="${esc(ui.search || '')}">
    <button class="btn primary" data-action="new" data-type="${type}">+ Add</button></div>`;
  if (ui.search) {
    const q = ui.search.toLowerCase();
    list = list.filter((r) => JSON.stringify(r.data).toLowerCase().includes(q));
  }
  html += `<div class="card">${recordList(type, list)}</div>`;
  return html;
}

function insights(keys) {
  const days = keys.map((k) => checkin(k)).filter((c) => isNum(c.mood));
  const out = [];
  const compare = (label, test, yes, no) => {
    const a = days.filter((c) => test(c) === true).map((c) => c.mood);
    const b = days.filter((c) => test(c) === false).map((c) => c.mood);
    if (a.length >= 3 && b.length >= 3) {
      const diff = avg(a) - avg(b);
      out.push({ diff, html: `${esc(label)}: mood averaged <b>${round(avg(a))}</b> ${esc(yes)} vs <b>${round(avg(b))}</b> ${esc(no)} <span class="muted small">(${a.length} vs ${b.length} days)</span>` });
    }
  };
  const has = (v) => isNum(v);
  compare('Sleep', (c) => (has(c.sleepHours) ? c.sleepHours >= 7 : null), 'after 7h+ sleep', 'after shorter nights');
  compare('Exercise', (c) => (has(c.exerciseMin) ? c.exerciseMin >= 20 : null), 'on days you exercised', 'on days you did not');
  compare('People', (c) => (has(c.socialMin) ? c.socialMin >= 30 : null), 'with 30+ min with people', 'with less');
  compare('Daydreaming', (c) => (has(c.daydreamMin) ? c.daydreamMin >= 60 : null), 'on heavy daydream days (1h+)', 'on lighter days');
  compare('Scrolling', (c) => (has(c.screenMin) ? c.screenMin >= 120 : null), 'on 2h+ scrolling days', 'on lighter days');
  return out.sort((x, y) => Math.abs(y.diff) - Math.abs(x.diff));
}

function viewTrends() {
  const n = ui.range;
  const keys = Array.from({ length: n }, (_, i) => addDays(dayKey(), i - n + 1));
  const xs = keys.map((k) => parseDay(k).getTime());
  const xLabels = [[xs[0], fmtDay(keys[0], { day: 'numeric', month: 'short' }), 'start'], [xs[Math.floor(n / 2)], fmtDay(keys[Math.floor(n / 2)], { day: 'numeric', month: 'short' })], [xs[n - 1], fmtDay(keys[n - 1], { day: 'numeric', month: 'short' }), 'end']];
  const col = (f) => keys.map((k) => { const v = checkin(k)[f]; return isNum(v) ? v : null; });
  const filled = (f) => col(f).filter(isNum);
  const summary = (f, unit, p = 1) => { const v = filled(f); return v.length ? `avg ${round(avg(v), p)}${unit}` : ''; };

  let html = `<div class="seg" role="group" aria-label="Range" style="margin-bottom:14px;max-width:360px">${[14, 30, 90, 365].map((r) =>
    `<button data-action="range" data-r="${r}" aria-pressed="${r === n}">${r === 365 ? '1 year' : r + ' days'}</button>`).join('')}</div>`;

  const ins = insights(keys);
  html += `<div class="card" style="margin-bottom:14px"><h2>What your data suggests</h2>
    ${ins.length ? ins.map((i) => `<div class="insight">${i.html}</div>`).join('') + '<p class="muted small" style="margin:10px 0 0">These are patterns in your own entries, not proof of cause, but they are a good hint about what helps you.</p>'
      : '<div class="empty">Fill in a few check-ins (mood plus sleep, exercise or time with people) and comparisons will appear here.</div>'}</div>`;

  const chartCard = (title, sub, chart) => `<div class="card"><div class="card-head"><h2>${esc(title)}</h2><span class="muted small">${esc(sub)}</span></div>${chart}</div>`;
  html += '<div class="grid">';
  html += chartCard('Mood & energy', summary('mood', '/5'), lineChart(xs, [
    { label: 'Mood', color: 'var(--c1)', values: col('mood') },
    { label: 'Energy', color: 'var(--c4)', values: col('energy') },
    { label: 'Stress', color: 'var(--c3)', values: col('stress') },
    { label: 'Connected', color: 'var(--c2)', values: col('connected') },
  ], { min: 1, max: 5, xLabels }));
  html += chartCard('Sleep', summary('sleepHours', ' h'), lineChart(xs, [{ label: 'Sleep hours', color: 'var(--c2)', values: col('sleepHours') }], { xLabels, band: [7, 9] }));
  html += chartCard('Exercise & people', summary('exerciseMin', ' min exercise', 0), lineChart(xs, [
    { label: 'Exercise min', color: 'var(--c1)', values: col('exerciseMin') },
    { label: 'Time with people min', color: 'var(--c2)', values: col('socialMin') },
  ], { xLabels, min: 0 }));
  html += chartCard('Daydreaming & scrolling', summary('daydreamMin', ' min daydreaming', 0), lineChart(xs, [
    { label: 'Daydream min', color: 'var(--c5)', values: col('daydreamMin') },
    { label: 'Scrolling min', color: 'var(--c3)', values: col('screenMin') },
  ], { xLabels, min: 0 }));
  html += chartCard('Weight', summary('weight', ' kg'), lineChart(xs, [{ label: 'Weight kg', color: 'var(--c4)', values: col('weight') }], { xLabels }));
  html += chartCard('Waist', summary('waist', ' cm'), lineChart(xs, [{ label: 'Waist cm', color: 'var(--c3)', values: col('waist') }], { xLabels }));
  html += chartCard('Resting heart rate', summary('restingHR', ' bpm', 0), lineChart(xs, [{ label: 'Resting HR', color: 'var(--c3)', values: col('restingHR') }], { xLabels }));
  html += chartCard('Blood pressure', '', lineChart(xs, [
    { label: 'Systolic', color: 'var(--c3)', values: col('bpSys') },
    { label: 'Diastolic', color: 'var(--c4)', values: col('bpDia') },
  ], { xLabels }));
  html += '</div>';

  // Labs: one sparkline per test, all-time.
  const groups = {};
  for (const r of Store.all('lab')) {
    const key = String(r.data.name || '').toLowerCase().replace(/[^a-z0-9]/g, '');
    if (!key || !isNum(r.data.value)) continue;
    (groups[key] = groups[key] || []).push(r.data);
  }
  const labKeys = Object.keys(groups).sort();
  html += `<h3 class="section-title">Lab results over time</h3>`;
  if (!labKeys.length) {
    html += `<div class="card"><div class="empty">Add lab results (Records → Lab results) to see trends per test.</div></div>`;
  } else {
    html += '<div class="grid">' + labKeys.map((key) => {
      const rows = groups[key].sort((a, b) => whenMs(a.date) - whenMs(b.date));
      const last = rows[rows.length - 1];
      const lxs = rows.map((r) => whenMs(r.date));
      const band = isNum(last.low) || isNum(last.high) ? [isNum(last.low) ? last.low : null, isNum(last.high) ? last.high : null] : null;
      const labels = rows.length > 1 ? [[lxs[0], fmtWhen(rows[0].date), 'start'], [lxs[lxs.length - 1], fmtWhen(last.date), 'end']] : [[lxs[0], fmtWhen(last.date)]];
      return chartCard(last.name, `latest ${last.value} ${last.unit || ''}`, lineChart(lxs, [{ label: last.name, color: 'var(--c1)', values: rows.map((r) => r.value) }], { xLabels: labels, band, height: 140 })
        + (band ? '<div class="muted small">Shaded band: the reference range you entered.</div>' : ''));
    }).join('') + '</div>';
  }
  return html;
}

function viewSettings() {
  const cfg = Store.config();
  const st = ui.status;
  const base = Store.baseUrl();
  const rc = routineConfig();
  const { live, dirty } = Store.counts();
  const port = st && st.port;
  const phoneLinks = st && st.addresses ? st.addresses.map((a) => ({ ...a, url: `http://${a.address}:${port}/#pair=${encodeURIComponent(cfg.token)}` })) : [];

  let html = `<div class="grid">
  <div class="card"><h2>Sync</h2><div class="stack">
    <div class="row"><span class="muted">Status</span><span class="spacer"></span><b>${esc(syncLabel())}</b></div>
    <div class="row"><span class="muted">Records on this device</span><span class="spacer"></span><b>${live}</b></div>
    <div class="row"><span class="muted">Waiting to upload</span><span class="spacer"></span><b>${dirty}</b></div>
    ${Store.sync.message ? `<div class="muted small">${esc(Store.sync.message)}</div>` : ''}
    <label class="field"><span>Server address (leave blank when this page is served by the server)</span>
      <input type="url" data-cfg="server" value="${esc(cfg.server)}" placeholder="${esc(base || 'http://192.168.1.10:8787')}"></label>
    <label class="field"><span>Sync token</span><input type="password" data-cfg="token" value="${esc(cfg.token)}" autocomplete="off" placeholder="From data/token.txt on the laptop"></label>
    <label class="field"><span>This device's name</span><input type="text" data-cfg="deviceName" value="${esc(cfg.deviceName)}"></label>
    <button class="btn primary" data-action="sync-now">Sync now</button>
  </div></div>`;

  html += `<div class="card"><h2>Connect your phone</h2>`;
  if (!cfg.token) {
    html += `<p class="muted">Enter the sync token first. It is in <span class="code">app/data/token.txt</span> on the laptop.</p>`;
  } else if (!phoneLinks.length) {
    html += `<p class="muted">Open this page on the laptop running the server to see a link and QR code for your phone.</p>`;
  } else {
    html += `<p class="muted small" style="margin-top:0">Phone and laptop on the same Wi-Fi: scan this with the phone camera, or open the link in Chrome. It pairs the phone automatically.</p>
      <div id="qr" class="qr" data-url="${esc(phoneLinks[0].url)}"></div>
      ${phoneLinks.map((l) => `<div style="margin-top:10px"><div class="small muted">${esc(l.name)}</div><div class="code">${esc(l.url)}</div></div>`).join('')}
      <p class="muted small">If the first one does not work, try the others; one of them is your Wi-Fi adapter.</p>`;
  }
  html += `</div>`;

  html += `<div class="card"><h2>Devices</h2>${st && st.devices ? `<div class="list">${st.devices.map((d) => `<div class="list-item" style="cursor:default">
      <span class="li-icon">${/android|phone/i.test(d.name || '') ? '📱' : '💻'}</span><span class="li-main"><span class="li-title">${esc(d.name || 'Device')}${d.deviceId === Store.deviceId ? ' (this one)' : ''}</span>
      <div class="li-sub">Last synced ${new Date(d.lastSeen).toLocaleString()}</div></span></div>`).join('')}</div>`
    : '<div class="empty">Shown once this device has synced.</div>'}</div>`;

  html += `<div class="card"><h2>Study plan</h2><div class="fields">
    <label class="field"><span>Plan start</span><input type="date" data-plan="planStart" value="${esc(rc.planStart)}"></label>
    <label class="field"><span>Length (days)</span><input type="number" data-plan="planDays" value="${rc.planDays}" min="1"></label>
    <label class="field"><span>Target hours</span><input type="number" data-plan="targetHours" value="${rc.targetHours}" min="1"></label>
  </div></div>`;

  html += `<div class="card"><h2>Backup</h2><p class="muted small" style="margin-top:0">The server keeps everything in <span class="code">app/data/health.db</span>. A backup file is a second copy you can keep anywhere.</p>
    <div class="row wrap"><button class="btn" data-action="export">Download backup (.json)</button>
    <label class="btn">Restore from backup<input type="file" accept="application/json,.json" data-import hidden></label></div></div>`;

  html += `<div class="card"><h2>About</h2><p class="muted small" style="margin:0">Your data stays on your own devices and your own laptop; nothing is sent anywhere else. This app is for tracking and reflection. It is not medical advice and doesn't replace a doctor or counsellor.</p></div>`;
  html += '</div>';
  return html;
}

function syncLabel() {
  const s = Store.sync;
  if (s.state === 'syncing') return 'Syncing…';
  if (s.state === 'ok') {
    const mins = Math.round((Date.now() - s.lastSyncAt) / 60000);
    return mins < 1 ? 'Synced' : `Synced ${mins} min ago`;
  }
  if (s.state === 'unpaired') return 'Not paired';
  if (s.state === 'offline') return s.lastSyncAt ? 'Offline · saved locally' : 'Offline';
  return 'Starting…';
}

// ---------- rendering ----------
let pendingRender = false;
function render() {
  // Never re-render under the user's fingers: a background sync must not wipe
  // text being typed. Render later, when focus leaves the field or the sheet closes.
  const active = document.activeElement;
  if ((active && $('#view').contains(active) && /^(INPUT|TEXTAREA|SELECT)$/.test(active.tagName) && active.type !== 'checkbox') || $('#sheet-root').children.length) {
    pendingRender = true;
    renderChrome();
    return;
  }
  pendingRender = false;
  renderChrome();
  const views = { today: viewToday, routine: viewRoutine, mind: viewMind, records: viewRecords, trends: viewTrends, settings: viewSettings };
  const scroll = window.scrollY;
  $('#view').innerHTML = views[ui.tab]();
  if (renderedTab === ui.tab) window.scrollTo(0, scroll);
  renderedTab = ui.tab;
  if (ui.tab === 'settings') drawQr();
}
let renderedTab = null;

function renderChrome() {
  $('#nav').innerHTML = `<div class="brand"><span style="font-size:22px">🌱</span> Health Timeline</div>` + TABS.map((t) =>
    `<button data-action="tab" data-t="${t.id}" ${t.id === ui.tab ? 'aria-current="page"' : ''}>${svgIcon(t.id)}<span>${t.label}</span></button>`).join('');
  $('#page-title').textContent = TABS.find((t) => t.id === ui.tab).label;
  $('#sync-pill').dataset.state = Store.sync.state;
  $('#sync-text').textContent = syncLabel();
}

async function loadStatus() {
  const { token } = Store.config();
  const base = Store.baseUrl();
  if (!token || !base) return;
  try {
    const res = await fetch(base + '/api/status', { headers: { Authorization: 'Bearer ' + token } });
    if (res.ok) { ui.status = await res.json(); if (ui.tab === 'settings') render(); }
  } catch { /* offline */ }
}

function drawQr() {
  const el = $('#qr');
  if (!el || el.dataset.drawn) return;
  el.dataset.drawn = '1';
  const draw = () => { try { new QRCode(el, { text: el.dataset.url, width: 180, height: 180 }); } catch { el.remove(); } };
  if (window.QRCode) return draw();
  const s = document.createElement('script');
  s.src = 'https://cdnjs.cloudflare.com/ajax/libs/qrcodejs/1.0.0/qrcode.min.js';
  s.onload = draw;
  s.onerror = () => el.remove();
  document.head.appendChild(s);
}

// Navigation always redraws. Blurring first commits any half-typed field
// (its change event saves it) and lifts the "don't redraw while typing" guard.
function navigate() {
  const a = document.activeElement;
  if (a && a !== document.body && $('#view').contains(a)) a.blur();
  pendingRender = false;
  render();
}

// ---------- actions ----------
const actions = {
  tab(el) { ui.tab = el.dataset.t; Store.kv.set('tab', ui.tab); if (ui.tab === 'settings') loadStatus(); window.scrollTo(0, 0); navigate(); },
  day(el) {
    const next = addDays(ui.day, Number(el.dataset.d));
    if (ui.tab === 'today' && next > dayKey()) return;
    ui.day = next; navigate();
  },
  scale(el) {
    const k = el.dataset.k, v = Number(el.dataset.v);
    const cur = checkin(ui.day)[k];
    Store.patch('checkin', 'checkin:' + ui.day, { [k]: cur === v ? null : v });
  },
  count(el) {
    const k = el.dataset.k;
    const v = Math.max(0, (tally(ui.day)[k] || 0) + Number(el.dataset.d));
    Store.patch('tally', 'tally:' + ui.day, { [k]: v });
  },
  new(el) { editRecord(el.dataset.type); },
  edit(el) { editRecord(el.dataset.type, el.dataset.id); },
  'save-record'(el) { saveRecordFromSheet(el.closest('.sheet')); },
  async 'delete-record'(el) {
    const sheet = el.closest('.sheet');
    if (!confirm('Delete this record? It is removed on all your devices.')) return;
    await Store.remove(sheet.dataset.id);
    closeSheet();
    toast('Deleted');
  },
  'close-sheet'() { closeSheet(); },
  chip(el) { el.setAttribute('aria-pressed', el.getAttribute('aria-pressed') !== 'true'); },
  'records-tab'(el) { ui.recordsTab = el.dataset.t; ui.search = ''; Store.kv.set('recordsTab', ui.recordsTab); navigate(); },
  range(el) { ui.range = Number(el.dataset.r); Store.kv.set('range', ui.range); navigate(); },
  'sync-now'() { Store.syncNow(); setTimeout(loadStatus, 800); },
  export() {
    const blob = new Blob([JSON.stringify(Store.exportAll(), null, 2)], { type: 'application/json' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = `health-backup-${dayKey()}.json`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  },
};

document.addEventListener('click', (e) => {
  if (e.target.matches('[data-sheet-backdrop]')) return closeSheet();
  const el = e.target.closest('[data-action]');
  if (!el || el.disabled) return;
  const fn = actions[el.dataset.action];
  if (fn) { e.preventDefault(); fn(el); }
});

document.addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && $('#sheet-root').children.length) closeSheet();
  if (e.key === 'Enter' && (e.ctrlKey || e.metaKey)) {
    const sheet = $('#sheet-root .sheet');
    if (sheet) saveRecordFromSheet(sheet);
  }
});

document.addEventListener('input', (e) => {
  const el = e.target;
  if (el.dataset.out) { const o = document.getElementById(el.dataset.out); if (o) o.textContent = el.value; }
  if (el.matches('[data-search]')) {
    ui.search = el.value;
    const pos = el.selectionStart;
    pendingRender = false;
    $('#view').innerHTML = viewRecords();
    const again = $('[data-search]');
    again.focus();
    again.setSelectionRange(pos, pos);
  }
});

document.addEventListener('change', async (e) => {
  const el = e.target;
  const num = (v) => (v.trim() === '' ? null : Number(v));
  if (el.dataset.ci) {
    const value = el.type === 'number' ? num(el.value) : el.value;
    await Store.patch('checkin', 'checkin:' + ui.day, { [el.dataset.ci]: value });
  } else if (el.dataset.done) {
    await toggleDone(ui.day, el.dataset.done, el.checked);
  } else if (el.dataset.rl) {
    await Store.patch('routine', 'routine:' + ui.day, { [el.dataset.rl]: num(el.value) });
  } else if (el.dataset.cfg) {
    Store.setConfig({ [el.dataset.cfg]: el.value });
    setTimeout(loadStatus, 800);
  } else if (el.dataset.plan) {
    const v = el.type === 'number' ? Math.max(1, Number(el.value) || 1) : el.value;
    await Store.patch('config', 'config:routine', { ...routineConfig(), [el.dataset.plan]: v });
  } else if (el.matches('[data-import]') && el.files[0]) {
    try {
      const n = await Store.importAll(JSON.parse(await el.files[0].text()));
      toast(`Restored ${n} records`);
    } catch (err) {
      toast(err.message || 'Could not read that file');
    }
    el.value = '';
  }
});

// Deferred render once the user leaves a field.
document.addEventListener('focusout', () => setTimeout(() => { if (pendingRender) render(); }, 0));

// Roll "today" over at midnight and keep the now/next card current.
setInterval(() => {
  const today = dayKey();
  if (ui.lastToday && ui.lastToday !== today && ui.day === ui.lastToday) ui.day = today;
  ui.lastToday = today;
  render();
}, 60000);
ui.lastToday = dayKey();

// ---------- boot ----------
(async function boot() {
  await Store.init();
  Store.onChange(render);
  render();
  if (ui.tab === 'settings') loadStatus();
  if ('serviceWorker' in navigator && window.isSecureContext) {
    navigator.serviceWorker.register('sw.js').catch(() => {});
  }
})();
