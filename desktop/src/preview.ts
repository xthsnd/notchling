// Browser preview with mocked Tauri APIs (development only; not part of the app build).
import { mockIPC, mockWindows } from '@tauri-apps/api/mocks';
import { emit } from '@tauri-apps/api/event';

mockWindows('main');
mockIPC((cmd) => {
  if (cmd === 'system_stats') return { cpu: 0.23, memory: 0.61, uptime_minutes: 300 };
  if (cmd === 'secret_get' || cmd === 'ant_token') return null;
  if (cmd === 'platform') return new URLSearchParams(location.search).get('os') ?? 'windows';
  if (cmd === 'list_apps') return ['Spotify', 'Firefox', 'Notepad', 'Paint'].map((name) => ({ name, path: name }));
  if (cmd === 'clipboard_text') return 'https://github.com/xthsnd/notchling';
  return null;
}, { shouldMockEvents: true });

await import('./main');
const params = new URLSearchParams(location.search);
setTimeout(async () => {
  await emit('tracking', false);
  if (params.has('music')) {
    await emit('media', {
      source: 'Spotify', title: 'Blinding Lights', artist: 'The Weeknd', album: 'After Hours',
      playing: true, position: Number(params.get('pos') ?? 40), duration: 200, sampled_at: Date.now(), can_seek: true,
    });
  }
  const store = await import('./lib/store.svelte');
  if (params.get('open')) { store.ui.tab = params.get('open') as any; store.ui.open = true; store.ui.pinned = true; }
  (window as any).store = store;
}, 300);
