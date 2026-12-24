// State and actions of the Tools tab: quick bar, reminders, notes, water, clocks, colours, keep-awake.
import { invoke } from '@tauri-apps/api/core';
import { loc, tr } from './i18n.svelte';
import * as q from './quickparse';
import { addTask, chime, copyText, flash, formatTime, reward, say, settings, showPeek, startTimer, ui, uid } from './store.svelte';
import type { IconName } from '../components/Icon.svelte';

export interface Reminder { id: string; text: string; at: number }
export interface QuickResult { id: string; icon: IconName; title: string; subtitle: string; hint?: string; run: () => void }

function load<T>(key: string, fallback: T): T {
  try { return (JSON.parse(localStorage.getItem(key) ?? 'null') as T) ?? fallback; } catch { return fallback; }
}
const day = () => new Date().toDateString();

export const box = $state({
  query: '',
  selected: 0,
  notes: load('notes', ''),
  reminders: load('reminders', [] as Reminder[]),
  colors: load('colors', [] as string[]),
  zones: load('zones', ['America/New_York', 'Europe/London', 'Asia/Tokyo']),
  water: load('water', { day: day(), count: 0 }),
  awake: false,
  awakeUntil: 0,
  qr: null as string | null,
  mirror: null as MediaStream | null,
  fx: null as { query: string; title: string; plain: string; date: string } | null,
  os: '',
});

$effect.root(() => {
  $effect(() => localStorage.setItem('notes', JSON.stringify(box.notes)));
  $effect(() => localStorage.setItem('reminders', JSON.stringify(box.reminders)));
  $effect(() => localStorage.setItem('colors', JSON.stringify(box.colors)));
  $effect(() => localStorage.setItem('zones', JSON.stringify(box.zones)));
  $effect(() => localStorage.setItem('water', JSON.stringify(box.water)));
});

const hu = () => loc.lang === 'hu';
const locale = () => (hu() ? 'hu-HU' : 'en-US');

invoke<string>('platform').then((os) => (box.os = os ?? '')).catch(() => {});

export function copy(text: string) {
  copyText(text);
  say(tr('Copied!', 'Kimásolva!'), 1.5);
}

// ---------- reminders ----------
export function when(at: number): string {
  const d = new Date(at);
  const time = d.toLocaleTimeString(locale(), { hour: 'numeric', minute: '2-digit' });
  if (d.toDateString() === day()) return time;
  const tomorrow = new Date();
  tomorrow.setDate(tomorrow.getDate() + 1);
  if (d.toDateString() === tomorrow.toDateString()) return tr('tomorrow ', 'holnap ') + time;
  return d.toLocaleDateString(locale(), { month: 'short', day: 'numeric' }) + ' ' + time;
}
export function addReminder(text: string, at: number): Reminder {
  const r = { id: uid(), text: text.trim() || tr('Reminder', 'Emlékeztető'), at };
  box.reminders.push(r);
  box.reminders.sort((a, b) => a.at - b.at);
  return r;
}
export function removeReminder(id: string) {
  const i = box.reminders.findIndex((r) => r.id === id);
  if (i >= 0) box.reminders.splice(i, 1);
}
export function remind(text: string, at: number) {
  addReminder(text, at);
  say(tr('I’ll remind you: ', 'Szólok: ') + when(at), 2.5);
}

// ---------- water ----------
let lastDrink = Date.now();
let lastEvery = settings.waterEvery;
export function rollover() {
  if (box.water.day !== day()) box.water = { day: day(), count: 0 };
}
export function drink(n: number) {
  rollover();
  box.water.count = Math.max(0, box.water.count + n);
  lastDrink = Date.now();
  if (n > 0 && box.water.count === settings.waterGoal) {
    flash('happy', 2);
    say(tr('Water goal reached!', 'Megvan a napi víz!'));
    reward(2);
  }
}

// ---------- keep awake ----------
export async function setAwake(on: boolean, minutes = 0): Promise<boolean> {
  try {
    await invoke('keep_awake', { on });
    box.awake = on;
    box.awakeUntil = on && minutes > 0 ? Date.now() + minutes * 60_000 : 0;
    return true;
  } catch {
    say(tr("Couldn't change that here", 'Ezt itt nem sikerült átállítani'), 2.5);
    return false;
  }
}

/** Called by the app clock (1–4×/s). */
export function tickToolbox() {
  if (box.awakeUntil && box.awakeUntil <= Date.now()) setAwake(false);
  // One due reminder at a time, so several overdue ones don't overwrite each other.
  if (!ui.peek && box.reminders.length && box.reminders[0].at <= Date.now()) {
    const [r] = box.reminders.splice(0, 1);
    chime('done');
    flash('surprised', 2);
    showPeek({
      kind: 'remind', title: r.text, subtitle: tr('Reminder', 'Emlékeztető'), icon: 'bell',
      action: { label: tr('+10 min', '+10 perc'), run: () => remind(r.text, Date.now() + 600_000) },
    }, 12);
  }
  if (lastEvery !== settings.waterEvery) { lastEvery = settings.waterEvery; lastDrink = Date.now(); }
  if (settings.waterEvery > 0 && !ui.open && !ui.peek && Date.now() - lastDrink > settings.waterEvery * 60_000) {
    lastDrink = Date.now();
    rollover();
    if (box.water.count < settings.waterGoal) {
      showPeek({
        kind: 'water', title: tr('Time for a glass of water', 'Ideje inni egy pohár vizet'),
        subtitle: tr(`${box.water.count} of ${settings.waterGoal} glasses today`, `Ma ${box.water.count} / ${settings.waterGoal} pohár`),
        icon: 'water', action: { label: tr('Done', 'Megittam'), run: () => drink(1) },
      }, 8);
    }
  }
}

// ---------- clocks ----------
export const ZONES = [
  'Pacific/Honolulu', 'America/Los_Angeles', 'America/Denver', 'America/Chicago', 'America/New_York', 'America/Sao_Paulo',
  'Europe/London', 'Europe/Lisbon', 'Europe/Paris', 'Europe/Berlin', 'Europe/Budapest', 'Europe/Athens', 'Europe/Istanbul',
  'Europe/Kyiv', 'Africa/Cairo', 'Africa/Johannesburg', 'Asia/Dubai', 'Asia/Kolkata', 'Asia/Bangkok', 'Asia/Singapore',
  'Asia/Shanghai', 'Asia/Seoul', 'Asia/Tokyo', 'Australia/Sydney', 'Pacific/Auckland',
];
export const city = (id: string) => (id.split('/').pop() ?? id).replace(/_/g, ' ');
export function zoneTime(id: string, now: number): { time: string; diff: string } {
  const minute = Math.floor(now / 60_000) * 60_000;
  const d = new Date(minute);
  const p = Object.fromEntries(new Intl.DateTimeFormat('en-US', {
    timeZone: id, hourCycle: 'h23', year: 'numeric', month: 'numeric', day: 'numeric', hour: 'numeric', minute: 'numeric',
  }).formatToParts(d).map((x) => [x.type, Number(x.value)]));
  const offset = (Date.UTC(p.year, p.month - 1, p.day, p.hour, p.minute) - minute) / 60_000 + d.getTimezoneOffset();
  return {
    time: d.toLocaleTimeString(locale(), { timeZone: id, hour: 'numeric', minute: '2-digit' }),
    diff: `${offset >= 0 ? '+' : ''}${q.formatNumber(offset / 60)}${tr(' h', ' ó')}`,
  };
}

// ---------- tiles ----------
export const canPickColor = 'EyeDropper' in window;
export async function pickColor() {
  try {
    const { sRGBHex } = await new (window as any).EyeDropper().open();
    const hex = String(sRGBHex).toUpperCase();
    box.colors = [hex, ...box.colors.filter((c) => c !== hex)].slice(0, 8);
    copy(hex);
  } catch { /* cancelled */ }
}

let grabbing = false;
export async function grabText() {
  if (grabbing) return;
  grabbing = true;
  ui.open = false;
  ui.pinned = false;
  try {
    const text = await invoke<string | null>('grab_text');
    if (text === null) return;
    if (!text.trim()) { showPeek({ kind: 'info', title: tr('No text found there', 'Ott nem találtam szöveget') }); return; }
    await copyText(text);
    showPeek({ kind: 'grab', title: tr('Text copied', 'Szöveg kimásolva'), subtitle: text.replace(/\s+/g, ' ').slice(0, 120), icon: 'grab' }, 5);
    reward(1);
  } catch (e) {
    showPeek({ kind: 'info', title: tr("Couldn't read text", 'Nem sikerült szöveget olvasni'), subtitle: String(e) }, 5);
  } finally { grabbing = false; }
}

export const clipboardText = async () => ((await invoke<string | null>('clipboard_text').catch(() => null)) ?? '').trim();

export async function showQR(text?: string) {
  const t = (text ?? (await clipboardText())).trim();
  if (!t || new TextEncoder().encode(t).length > 1200) {
    say(t ? tr('Too long for a QR code', 'Ez túl hosszú QR-kódnak') : tr('Copy a link first', 'Előbb másolj ki egy linket'), 2.5);
    return;
  }
  stopMirror();
  box.qr = t;
}

export async function toggleMirror() {
  if (box.mirror) return stopMirror();
  box.qr = null;
  try {
    const s = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'user' } });
    if (!ui.open || ui.tab !== 'tools') { s.getTracks().forEach((t) => t.stop()); return; }
    box.mirror = s;
  } catch { say(tr('No camera, or access was denied', 'Nincs kamera, vagy nincs engedélyezve'), 3); }
}
export function stopMirror() {
  box.mirror?.getTracks().forEach((t) => t.stop());
  box.mirror = null;
}

export function addNote(text: string) {
  const t = text.trim();
  if (t) box.notes = box.notes ? `${box.notes}\n${t}` : t;
}
export function resetToolbox() {
  box.query = '';
  box.selected = 0;
  box.qr = null;
  stopMirror();
}

// ---------- app launcher ----------
let apps: { name: string; path: string }[] = [];
let appsAt = 0;
export async function refreshApps() {
  if (Date.now() - appsAt < 120_000) return;
  appsAt = Date.now();
  apps = (await invoke<typeof apps>('list_apps').catch(() => null)) ?? [];
}
function findApps(query: string) {
  const s = query.toLowerCase();
  if (s.length < 2) return [];
  const score = (name: string) => {
    const n = name.toLowerCase();
    if (n === s) return 0;
    if (n.startsWith(s)) return 1;
    if (n.split(/[^\p{L}\d]+/u).some((w) => w.startsWith(s))) return 2;
    return n.includes(s) && s.length >= 3 ? 3 : 9;
  };
  return apps.map((a) => ({ a, k: score(a.name) })).filter((x) => x.k < 9)
    .sort((x, y) => x.k - y.k || x.a.name.length - y.a.name.length).slice(0, 3).map((x) => x.a);
}

// ---------- currency (European Central Bank via frankfurter.dev, no key) ----------
type Fx = { date: string; rates: Record<string, number>; at: number };
let fx = load<Fx | null>('fx', null);
async function convert(amount: number, from: string, to: string) {
  if (!fx || Date.now() - fx.at > 6 * 3600_000) {
    try {
      const r = await fetch('https://api.frankfurter.dev/v1/latest?base=EUR', { signal: AbortSignal.timeout(8000) });
      if (r.ok) {
        const j = await r.json();
        fx = { date: j.date, rates: j.rates, at: Date.now() };
        localStorage.setItem('fx', JSON.stringify(fx));
      }
    } catch { /* offline: use the saved rates if there are any */ }
  }
  const a = from === 'EUR' ? 1 : fx?.rates[from], b = to === 'EUR' ? 1 : fx?.rates[to];
  return a && b ? { value: (amount / a) * b, date: fx?.date ?? '' } : null;
}
let fxTimer: ReturnType<typeof setTimeout> | undefined;
/** Call when the query changes. */
export function queryChanged() {
  box.selected = 0;
  clearTimeout(fxTimer);
  const query = box.query;
  const c = q.currency(query, hu() ? 'HUF' : 'USD', hu());
  if (!c) { box.fx = null; return; }
  fxTimer = setTimeout(async () => {
    const r = await convert(c.amount, c.from, c.to);
    if (!r || box.query !== query) return;
    const plain = q.formatNumber(Math.round(r.value * 100) / 100);
    box.fx = { query, title: `${plain} ${c.to}`, plain, date: r.date };
  }, 150);
}

// ---------- results ----------
export function results(ask: (text: string) => void): QuickResult[] {
  const s = box.query.trim();
  if (!s) return [];
  const out: QuickResult[] = [];
  const add = (id: string, icon: IconName, title: string, subtitle: string, run: () => void) =>
    out.push({ id, icon, title, subtitle, hint: '↵', run: () => { run(); box.query = ''; queryChanged(); } });
  const tip = (icon: IconName, title: string, subtitle: string) => out.push({ id: 'tip', icon, title, subtitle, run: () => {} });
  const close = () => { ui.open = false; ui.pinned = false; };

  const v = q.math(s, hu());
  if (v !== null) add('math', 'equal', q.formatNumber(v), tr('Copy result', 'Eredmény másolása'), () => copy(q.formatNumber(v)));
  const u = q.unit(s, hu());
  if (u) add('unit', 'ruler', `${q.formatNumber(u.result)} ${u.to}`, `${q.formatNumber(u.value)} ${u.from}`, () => copy(q.formatNumber(u.result)));
  const f = box.fx;
  if (f && f.query === box.query) add('fx', 'money', f.title, tr(`ECB reference rate, ${f.date}`, `EKB középárfolyam, ${f.date}`), () => copy(f.plain));

  const cmd = q.command(s);
  if (cmd) {
    const [c, rest] = cmd;
    if (c === 'timer') {
      const t = q.time(rest) ?? q.time(rest.replace(/^(\d+)/, '$1m'));
      const minutes = t ? (+t.date - Date.now()) / 60_000 : 0;
      if (t && minutes <= 600) add('timer', 'timer', tr('Start timer: ', 'Időzítő: ') + formatTime(minutes * 60), t.rest, () => startTimer(Math.round(minutes * 60) / 60, t.rest));
      else tip('timer', tr('Timer', 'Időzítő'), tr('e.g. timer 10 tea', 'pl. időzítő 10 tea'));
    } else if (c === 'remind') {
      const t = q.time(rest);
      if (t) add('remind', 'bell', t.rest || tr('Reminder', 'Emlékeztető'), when(+t.date), () => remind(t.rest, +t.date));
      else tip('bell', tr('When?', 'Mikor?'), tr('e.g. remind call mom in 20 min · 18:30 · tomorrow 9:00', 'pl. emlékeztess hívni anyát 20 perc múlva · 18:30 · holnap 9:00'));
    } else if (rest && c === 'task') add('task', 'tasks', rest, tr('Add task', 'Új feladat'), () => { addTask(rest); say(tr('Added to tasks', 'Feladatokhoz adva'), 1.5); });
    else if (rest && c === 'note') add('note', 'note', rest, tr('Add to notes', 'Jegyzethez adás'), () => { addNote(rest); say(tr('Noted', 'Felírtam'), 1.5); });
    else if (rest && c === 'qr') add('qr', 'qr', rest, tr('Show QR code', 'QR-kód mutatása'), () => showQR(rest));
  } else {
    const t = q.time(s);
    if (t?.rest) add('remind', 'bell', t.rest, tr('Remind me ', 'Emlékeztető: ') + when(+t.date), () => remind(t.rest, +t.date));
  }
  const url = q.link(s);
  if (url) add('url', 'globe', s, tr('Open in browser', 'Megnyitás böngészőben'), () => { invoke('open_url', { url }); close(); });
  for (const a of findApps(s)) {
    add('app-' + a.path, 'app', a.name, tr('Open app', 'App megnyitása'), () => {
      invoke('launch_app', { path: a.path }).catch(() => say(tr("Couldn't open it", 'Nem sikerült megnyitni'), 2.5));
      close();
    });
  }
  add('claude', 'sparkles', s, tr('Ask Claude', 'Kérdezd Claude-ot'), () => { ui.tab = 'claude'; ask(s); });
  add('web', 'search', s, tr('Search the web', 'Keresés a weben'), () => { invoke('open_url', { url: 'https://www.google.com/search?q=' + encodeURIComponent(s) }); close(); });
  return out;
}
