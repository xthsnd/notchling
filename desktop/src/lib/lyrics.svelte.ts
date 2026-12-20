// Synced lyrics from LRCLIB (https://lrclib.net) – free, no key.
import type { MediaInfo } from './store.svelte';

export interface Line { t: number; text: string }

export const lyrics = $state({
  key: '',
  status: 'idle' as 'idle' | 'loading' | 'synced' | 'plain' | 'none' | 'error',
  lines: [] as Line[],
  plain: '',
});

const cache = new Map<string, { lines: Line[]; plain: string }>();

export function parseLRC(lrc: string): Line[] {
  const out: Line[] = [];
  for (const raw of lrc.split('\n')) {
    const stamps = [...raw.matchAll(/\[(\d+):(\d+(?:[.:]\d+)?)\]/g)];
    if (!stamps.length) continue;
    const text = raw.replace(/\[[^\]]*\]/g, '').trim();
    for (const s of stamps) out.push({ t: +s[1] * 60 + parseFloat(s[2].replace(':', '.')), text });
  }
  return out.sort((a, b) => a.t - b.t);
}

export function lineIndex(pos: number): number {
  const ls = lyrics.lines;
  let lo = 0, hi = ls.length - 1, ans = -1;
  while (lo <= hi) {
    const mid = (lo + hi) >> 1;
    if (ls[mid].t <= pos + 0.25) { ans = mid; lo = mid + 1; } else hi = mid - 1;
  }
  return ans;
}

export function lineAt(pos: number): string | null {
  const i = lineIndex(pos);
  if (i < 0) return lyrics.lines.length ? '♪' : null;
  return lyrics.lines[i].text || '♪';
}

export async function loadLyrics(m: MediaInfo | null, enabled: boolean) {
  if (!m || !enabled) {
    if (!enabled) Object.assign(lyrics, { key: '', status: 'idle', lines: [], plain: '' });
    return;
  }
  const key = `${m.artist}|${m.title}`.toLowerCase();
  if (key === lyrics.key && lyrics.status !== 'idle' && lyrics.status !== 'error') return;
  lyrics.key = key;
  const cached = cache.get(key);
  if (cached) {
    Object.assign(lyrics, { lines: cached.lines, plain: cached.plain, status: cached.lines.length ? 'synced' : cached.plain ? 'plain' : 'none' });
    return;
  }
  Object.assign(lyrics, { status: 'loading', lines: [], plain: '' });
  const artist = m.artist.split(/,| & | feat\.? | ft\.? /i)[0].trim();
  const title = m.title.replace(/\s*[\(\[](feat|ft|with|remaster|live|explicit)[^\)\]]*[\)\]]/gi, '').replace(/\s+-\s+.*remaster.*$/i, '').trim();
  try {
    let rec: any = null;
    const params = new URLSearchParams({ track_name: title, artist_name: artist });
    if (m.album) params.set('album_name', m.album);
    if (m.duration > 0) params.set('duration', String(Math.round(m.duration)));
    const r = await fetch(`https://lrclib.net/api/get?${params}`);
    if (r.ok) rec = await r.json();
    if (!rec?.syncedLyrics) {
      const s = await fetch(`https://lrclib.net/api/search?${new URLSearchParams({ track_name: title, artist_name: artist })}`);
      if (s.ok) {
        const arr: any[] = await s.json();
        rec = arr.find((x) => x.syncedLyrics) ?? arr[0] ?? rec;
      }
    }
    if (lyrics.key !== key) return;
    const lines = rec?.syncedLyrics ? parseLRC(rec.syncedLyrics) : [];
    const plain = rec?.plainLyrics ?? '';
    cache.set(key, { lines, plain });
    Object.assign(lyrics, { lines, plain, status: lines.length ? 'synced' : plain ? 'plain' : 'none' });
  } catch {
    if (lyrics.key === key) lyrics.status = 'error';
  }
}
