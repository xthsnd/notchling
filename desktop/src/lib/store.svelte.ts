import { invoke } from '@tauri-apps/api/core';
import { tr } from './i18n.svelte';

// ---------- types ----------
export type Mood = 'idle' | 'happy' | 'dancing' | 'thinking' | 'talking' | 'sleeping' | 'surprised' | 'love' | 'focused' | 'sad';
export type Tab = 'home' | 'claude' | 'shelf' | 'today' | 'tools' | 'settings';
export type Shape = 'blob' | 'round' | 'boxy';
export type Eyes = 'classic' | 'cute' | 'dot';
export type Accessory = 'none' | 'sunglasses' | 'bow' | 'beanie' | 'partyHat' | 'crown' | 'halo';
export type Visualizer = 'bars' | 'wave' | 'dots';
export type Personality = 'chill' | 'hype' | 'sarcastic' | 'pro' | 'poet' | 'pirate';
export type ReplyLength = 'short' | 'normal' | 'detailed';

export interface MediaInfo {
  source: string; title: string; artist: string; album: string;
  playing: boolean; position: number; duration: number; sampled_at: number; can_seek: boolean;
}
export interface Task { id: string; text: string; done: boolean; doneAt?: number }
export interface ShelfFile { path: string; name: string; size: number }
export interface Clip { id: string; text: string; pinned: boolean; at: number }
export type PeekKind = 'track' | 'timer' | 'claude' | 'info' | 'levelUp' | 'break' | 'remind' | 'water' | 'grab';
import type { IconName } from '../components/Icon.svelte';
export interface Peek { kind: PeekKind; title: string; subtitle?: string; icon?: IconName; action?: { label: string; run: () => void } }

export const ACCESSORIES: { id: Accessory; level: number; en: string; hu: string }[] = [
  { id: 'none', level: 1, en: 'None', hu: 'Semmi' },
  { id: 'sunglasses', level: 1, en: 'Sunglasses', hu: 'Napszemüveg' },
  { id: 'bow', level: 2, en: 'Bow', hu: 'Masni' },
  { id: 'beanie', level: 3, en: 'Beanie', hu: 'Sapka' },
  { id: 'partyHat', level: 5, en: 'Party hat', hu: 'Buli-sapka' },
  { id: 'crown', level: 7, en: 'Crown', hu: 'Korona' },
  { id: 'halo', level: 10, en: 'Halo', hu: 'Glória' },
];
export const COLOR_PRESETS = ['#8b6cff', '#ff6b9a', '#ff9f43', '#ffd43b', '#4cd964', '#2ec4b6', '#4dabf7', '#f1f3f5'];
export const MODELS = [
  { id: 'claude-opus-5-5', label: 'Claude Opus 5.5' },
  { id: 'claude-sonnet-5-5', label: 'Claude Sonnet 5.5' },
  { id: 'claude-haiku-5-5', label: 'Claude Haiku 5.5' },
];
export const XP_PER_LEVEL = 20;

// ---------- persisted settings ----------
const defaults = {
  name: 'Notchi',
  colorFromAlbum: true,
  color: '#8b6cff',
  shape: 'blob' as Shape,
  eyes: 'classic' as Eyes,
  accessory: 'none' as Accessory,
  xp: 0,
  pets: 0,
  lyricsEnabled: true,
  liveLyrics: true,
  visualizer: 'bars' as Visualizer,
  peekOnTrack: true,
  reactions: true,
  model: 'claude-opus-5-5',
  personality: 'chill' as Personality,
  replyLength: 'short' as ReplyLength,
  customInstructions: '',
  weatherCity: '',
  tempUnit: 'c' as 'c' | 'f',
  hoverDelay: 0.15,
  clipboardHistory: true,
  sounds: true,
  breakMinutes: 0,
  waterGoal: 8,
  waterEvery: 0,
  welcomed: false,
  performance: 'auto' as 'auto' | 'full' | 'lite',
};
export type Settings = typeof defaults;

function load<T>(key: string, fallback: T): T {
  try {
    const raw = localStorage.getItem(key);
    if (!raw) return fallback;
    const v = JSON.parse(raw);
    return (typeof fallback === 'object' && !Array.isArray(fallback) ? { ...fallback, ...v } : v) as T;
  } catch {
    return fallback;
  }
}

export const settings = $state<Settings>(load('settings', defaults));
export const tasks = $state<Task[]>(load('tasks', [] as Task[]));
export const shelf = $state<ShelfFile[]>(load('shelf', [] as ShelfFile[]));
export const clips = $state<Clip[]>(load('pinnedClips', [] as Clip[]));

const today = () => new Date().toDateString();
export const stats = $state(load('stats', { date: today(), songs: 0, focus: 0, tasks: 0, chats: 0 }));
if (stats.date !== today()) Object.assign(stats, { date: today(), songs: 0, focus: 0, tasks: 0, chats: 0 });

$effect.root(() => {
  $effect(() => localStorage.setItem('settings', JSON.stringify(settings)));
  $effect(() => localStorage.setItem('tasks', JSON.stringify(tasks)));
  $effect(() => localStorage.setItem('shelf', JSON.stringify(shelf)));
  $effect(() => localStorage.setItem('pinnedClips', JSON.stringify(clips.filter((c) => c.pinned))));
  $effect(() => localStorage.setItem('stats', JSON.stringify(stats)));
});

// ---------- live UI state ----------
export const ui = $state({
  open: false,
  pinned: false,
  hover: false,
  tracking: true,
  tab: 'home' as Tab,
  peek: null as Peek | null,
  flashMood: null as Mood | null,
  media: null as MediaInfo | null,
  artwork: null as string | null,
  albumColor: null as string | null,
  now: Date.now(),
  speech: null as string | null,
});

export const timer = $state({
  endAt: 0,
  total: 0,
  label: '',
  pausedRemaining: 0,
});

// ---------- helpers ----------
export const uid = () => Math.random().toString(36).slice(2, 10);
export const level = () => Math.floor(settings.xp / XP_PER_LEVEL) + 1;
export const levelProgress = () => (settings.xp % XP_PER_LEVEL) / XP_PER_LEVEL;
export const tint = () => (settings.colorFromAlbum && ui.albumColor) || settings.color;

export function position(): number {
  const m = ui.media;
  if (!m) return 0;
  const elapsed = m.playing ? (ui.now - m.sampled_at) / 1000 : 0;
  const p = m.position + Math.max(0, elapsed);
  return m.duration > 0 ? Math.min(p, m.duration) : p;
}

let peekTimer: ReturnType<typeof setTimeout> | undefined;
export function showPeek(p: Peek, seconds = 3.5) {
  ui.peek = p;
  clearTimeout(peekTimer);
  peekTimer = setTimeout(() => (ui.peek = null), seconds * 1000);
}

let flashTimer: ReturnType<typeof setTimeout> | undefined;
export function flash(m: Mood, seconds = 1.6) {
  ui.flashMood = m;
  clearTimeout(flashTimer);
  flashTimer = setTimeout(() => (ui.flashMood = null), seconds * 1000);
}

let speechTimer: ReturnType<typeof setTimeout> | undefined;
export function say(text: string, seconds = 3) {
  ui.speech = text;
  clearTimeout(speechTimer);
  speechTimer = setTimeout(() => (ui.speech = null), seconds * 1000);
}

export function reward(xp: number) {
  const before = level();
  settings.xp += xp;
  if (level() > before) {
    const unlocked = ACCESSORIES.find((a) => a.level === level());
    flash('love', 2.5);
    showPeek({
      kind: 'levelUp',
      title: tr(`Level ${level()}!`, `${level()}. szint!`),
      subtitle: unlocked ? tr(`Unlocked: ${unlocked.en}`, `Feloldva: ${unlocked.hu}`) : tr('Keep it up!', 'Csak így tovább!'),
      icon: 'star',
    }, 4);
  }
}

export function pet() {
  settings.pets += 1;
  flash(Math.random() < 0.5 ? 'love' : 'happy', 1.5);
  const lines = [
    tr('Hehe, that tickles!', 'Hihi, ez csikis!'),
    tr('More pets please', 'Még simit kérek'),
    tr('You are my favourite human.', 'Te vagy a kedvenc emberem.'),
    tr('*happy wiggle*', '*boldog izgés*'),
    tr('Purr… wait, I am not a cat.', 'Dorombolás… várj, nem vagyok macska.'),
  ];
  say(lines[Math.floor(Math.random() * lines.length)], 2.2);
  if (settings.pets % 5 === 0) reward(1);
}

export function currentMood(busy: boolean, streaming: boolean): Mood {
  if (ui.flashMood) return ui.flashMood;
  if (streaming) return 'talking';
  if (busy) return 'thinking';
  if (timerActive()) return 'focused';
  if (ui.media?.playing) return 'dancing';
  const h = new Date(ui.now).getHours();
  if (h >= 1 && h < 6) return 'sleeping';
  return 'idle';
}

export function moodCaption(m: Mood): string {
  const n = settings.name;
  switch (m) {
    case 'dancing': return tr(`${n} is vibing`, `${n} bulizik`);
    case 'thinking': return tr(`${n} is thinking…`, `${n} gondolkodik…`);
    case 'talking': return tr(`${n} is talking`, `${n} beszél`);
    case 'sleeping': return tr(`${n} is sleeping`, `${n} alszik`);
    case 'focused': return tr(`${n} is focusing with you`, `${n} veled fókuszál`);
    case 'love': return tr(`${n} loves you`, `${n} imád téged`);
    case 'happy': return tr(`${n} is happy`, `${n} boldog`);
    case 'surprised': return tr(`${n} is surprised!`, `${n} meglepődött!`);
    case 'sad': return tr(`${n} is a bit sad`, `${n} kicsit szomorú`);
    default: return tr(`${n} is chilling`, `${n} lazul`);
  }
}

// ---------- tasks ----------
export function addTask(text: string) {
  const t = text.trim();
  if (!t) return;
  tasks.unshift({ id: uid(), text: t, done: false });
}
export function toggleTask(t: Task) {
  t.done = !t.done;
  t.doneAt = t.done ? Date.now() : undefined;
  if (t.done) {
    stats.tasks += 1;
    reward(1);
    flash('happy', 1.2);
  }
}
export function removeTask(id: string) {
  const i = tasks.findIndex((t) => t.id === id);
  if (i >= 0) tasks.splice(i, 1);
}
export function completeTaskMatching(text: string): Task | undefined {
  const q = text.toLowerCase();
  const t = tasks.find((t) => !t.done && t.text.toLowerCase().includes(q));
  if (t) toggleTask(t);
  return t;
}

// ---------- timer ----------
export const timerActive = () => timer.endAt > 0 || timer.pausedRemaining > 0;
export const timerRunning = () => timer.endAt > 0;
export function timerRemaining(): number {
  if (timer.endAt) return Math.max(0, (timer.endAt - ui.now) / 1000);
  return timer.pausedRemaining;
}
export function startTimer(minutes: number, label = '') {
  timer.total = minutes * 60;
  timer.endAt = Date.now() + minutes * 60_000;
  timer.pausedRemaining = 0;
  timer.label = label || tr('Timer', 'Időzítő');
}
export function pauseTimer() {
  if (!timer.endAt) return;
  timer.pausedRemaining = timerRemaining();
  timer.endAt = 0;
}
export function resumeTimer() {
  if (!timer.pausedRemaining) return;
  timer.endAt = Date.now() + timer.pausedRemaining * 1000;
  timer.pausedRemaining = 0;
}
export function cancelTimer() {
  timer.endAt = 0;
  timer.pausedRemaining = 0;
}
export function extendTimer(minutes: number) {
  timer.total += minutes * 60;
  if (timer.endAt) timer.endAt += minutes * 60_000;
  else if (timer.pausedRemaining) timer.pausedRemaining += minutes * 60;
}
export function formatTime(s: number): string {
  s = Math.max(0, Math.round(s));
  const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), sec = s % 60;
  return h ? `${h}:${String(m).padStart(2, '0')}:${String(sec).padStart(2, '0')}` : `${m}:${String(sec).padStart(2, '0')}`;
}

// ---------- sounds ----------
export function chime(kind: 'done' | 'pop' = 'pop') {
  if (!settings.sounds) return;
  try {
    const ctx = new AudioContext();
    const notes = kind === 'done' ? [880, 1108, 1318] : [1046];
    notes.forEach((f, i) => {
      const o = ctx.createOscillator(), g = ctx.createGain();
      o.type = 'sine';
      o.frequency.value = f;
      const t = ctx.currentTime + i * 0.13;
      g.gain.setValueAtTime(0.0001, t);
      g.gain.exponentialRampToValueAtTime(0.15, t + 0.02);
      g.gain.exponentialRampToValueAtTime(0.0001, t + 0.35);
      o.connect(g).connect(ctx.destination);
      o.start(t);
      o.stop(t + 0.4);
    });
    setTimeout(() => ctx.close(), 1200);
  } catch { /* no audio */ }
}

// ---------- clipboard ----------
export function addClip(text: string) {
  if (!settings.clipboardHistory) return;
  const existing = clips.findIndex((c) => c.text === text);
  if (existing >= 0) {
    const [c] = clips.splice(existing, 1);
    c.at = Date.now();
    clips.unshift(c);
    return;
  }
  clips.unshift({ id: uid(), text, pinned: false, at: Date.now() });
  const unpinned = clips.filter((c) => !c.pinned);
  if (unpinned.length > 40) {
    const drop = unpinned[unpinned.length - 1];
    clips.splice(clips.indexOf(drop), 1);
  }
}
export const copyText = (text: string) => invoke('copy_text', { text });

// ---------- album colour ----------
export function extractAlbumColor(src: string | null) {
  ui.albumColor = null;
  if (!src) return;
  const img = new Image();
  img.crossOrigin = 'anonymous';
  img.onload = () => {
    try {
      const c = document.createElement('canvas');
      c.width = c.height = 12;
      const ctx = c.getContext('2d')!;
      ctx.drawImage(img, 0, 0, 12, 12);
      const d = ctx.getImageData(0, 0, 12, 12).data;
      let best = { score: -1, r: 0, g: 0, b: 0 };
      for (let i = 0; i < d.length; i += 4) {
        const r = d[i], g = d[i + 1], b = d[i + 2];
        const max = Math.max(r, g, b), min = Math.min(r, g, b);
        const sat = max === 0 ? 0 : (max - min) / max;
        const score = sat * 0.7 + (max / 255) * 0.3 - (max < 60 ? 1 : 0);
        if (score > best.score) best = { score, r, g, b };
      }
      const boost = (v: number) => Math.min(255, Math.round(v * 1.15 + 20));
      ui.albumColor = `rgb(${boost(best.r)}, ${boost(best.g)}, ${boost(best.b)})`;
    } catch { /* tainted canvas: keep default colour */ }
  };
  img.src = src;
}
