<script lang="ts">
  import { invoke } from '@tauri-apps/api/core';
  import { listen } from '@tauri-apps/api/event';
  import { getCurrentWebview } from '@tauri-apps/api/webview';
  import { onMount } from 'svelte';
  import Mascot from './components/Mascot.svelte';
  import Visualizer from './components/Visualizer.svelte';
  import Home from './components/Home.svelte';
  import Chat from './components/Chat.svelte';
  import Shelf from './components/Shelf.svelte';
  import Today from './components/Today.svelte';
  import Settings from './components/Settings.svelte';
  import { tr } from './lib/i18n.svelte';
  import { chat, attachPath, refreshAuth } from './lib/claude.svelte';
  import { lyrics, lineAt, loadLyrics } from './lib/lyrics.svelte';
  import { refreshWeather } from './lib/weather.svelte';
  import {
    settings, ui, shelf, stats, timer, timerRunning, timerRemaining, cancelTimer, currentMood, tint, level, position,
    showPeek, flash, say, chime, reward, addClip, extractAlbumColor, pet, type MediaInfo, type Tab,
  } from './lib/store.svelte';

  const WIN_W = 760;
  const CLOSED_H = 34;

  // ----- derived view state -----
  const mood = $derived(currentMood(chat.busy, chat.streaming));
  const color = $derived(tint());
  const liveLine = $derived(
    settings.lyricsEnabled && settings.liveLyrics && ui.media?.playing && lyrics.status === 'synced' ? lineAt(position()) : null,
  );

  const measure = (() => {
    const c = document.createElement('canvas').getContext('2d')!;
    return (s: string) => { c.font = '600 12.5px system-ui, -apple-system, "Segoe UI", sans-serif'; return c.measureText(s).width; };
  })();

  const size = $derived.by(() => {
    if (ui.open) return { w: 700, h: 410 };
    if (ui.peek) return { w: 420, h: 72 };
    if (liveLine) return { w: Math.min(Math.max(measure(liveLine) + 120, 220), 480), h: CLOSED_H };
    if (ui.media || timer.endAt || timer.pausedRemaining) return { w: 220, h: CLOSED_H };
    return { w: 180, h: 30 };
  });
  const overflow = $derived(liveLine ? measure(liveLine) > size.w - 100 : false);

  $effect(() => {
    invoke('set_hit_rect', { x: (WIN_W - size.w) / 2, y: 0, w: size.w, h: size.h });
  });

  // ----- open / close -----
  let openTimer: ReturnType<typeof setTimeout> | undefined;
  let closeTimer: ReturnType<typeof setTimeout> | undefined;
  function setHover(inside: boolean) {
    ui.hover = inside;
    clearTimeout(openTimer); clearTimeout(closeTimer);
    if (inside && !ui.open) openTimer = setTimeout(() => (ui.open = true), settings.hoverDelay * 1000);
    if (!inside && ui.open && !ui.pinned) closeTimer = setTimeout(() => close(), 220);
  }
  function close() { ui.open = false; ui.pinned = false; }
  function openTab(tab: Tab, pin = true) {
    ui.tab = tab; ui.open = true; ui.pinned = pin;
    invoke('focus_window');
  }

  // ----- media -----
  let lastTrack = '';
  function onMedia(m: MediaInfo | null) {
    const prevPlaying = ui.media?.playing;
    ui.media = m;
    const key = m ? `${m.artist}|${m.title}` : '';
    if (key !== lastTrack) {
      lastTrack = key;
      if (m) {
        stats.songs += 1;
        loadLyrics(m, settings.lyricsEnabled);
        if (settings.peekOnTrack && m.playing && !ui.open) showPeek({ kind: 'track', title: m.title, subtitle: m.artist, icon: '🎵' });
        if (settings.reactions && Math.random() < 0.35) {
          const lines = [tr('Ooh, I like this one!', 'Ó, ezt szeretem!'), tr('Banger alert 🔥', 'Ez egy bomba 🔥'), tr('*starts dancing*', '*táncolni kezd*'), tr('Turn it up!', 'Hangosabban!')];
          setTimeout(() => say(lines[Math.floor(Math.random() * lines.length)], 2.5), 1200);
        }
      } else {
        ui.artwork = null; ui.albumColor = null;
      }
    } else if (m && settings.lyricsEnabled && lyrics.status === 'idle') {
      loadLyrics(m, true);
    }
    if (m && prevPlaying === false && m.playing) flash('happy', 1);
  }

  // ----- drops -----
  async function onDrop(paths: string[]) {
    if (!paths.length) return;
    if (ui.open && ui.tab === 'claude') {
      for (const p of paths) await attachPath(p);
      return;
    }
    for (const p of paths) {
      if (shelf.some((f) => f.path === p)) continue;
      try {
        const f = await invoke<{ name: string; size: number }>('read_file', { path: p, withData: false });
        shelf.unshift({ path: p, name: f.name, size: f.size });
      } catch { /* folders or unreadable */ shelf.unshift({ path: p, name: p.split(/[\\/]/).pop() || p, size: 0 }); }
    }
    flash('happy', 1.2);
    showPeek({ kind: 'info', title: tr(`${paths.length} on the shelf`, `${paths.length} a polcon`), subtitle: tr('Open the Shelf to use them', 'A Polcon éred el őket'), icon: '📥' }, 2.5);
  }

  // ----- tick -----
  let breakCounter = 0;
  function tick() {
    ui.now = Date.now();
    if (timer.endAt && timerRemaining() <= 0) {
      const label = timer.label;
      cancelTimer();
      stats.focus += 1;
      reward(2);
      chime('done');
      flash('surprised', 2);
      showPeek({ kind: 'timer', title: tr("Time's up!", 'Lejárt az idő!'), subtitle: label, icon: '⏰' }, 6);
    }
  }

  onMount(() => {
    const unsubs: Promise<() => void>[] = [];
    unsubs.push(listen<boolean>('hover', (e) => setHover(e.payload)));
    unsubs.push(listen<boolean>('tracking', (e) => (ui.tracking = e.payload)));
    unsubs.push(listen<MediaInfo | null>('media', (e) => onMedia(e.payload)));
    unsubs.push(listen<string | null>('media-art', (e) => { ui.artwork = e.payload; extractAlbumColor(e.payload); }));
    unsubs.push(listen<string>('clipboard', (e) => addClip(e.payload)));
    unsubs.push(listen<string>('hotkey', (e) => {
      if (e.payload === 'claude') ui.open && ui.tab === 'claude' ? close() : openTab('claude');
      else if (e.payload === 'toggle') ui.open ? close() : openTab(ui.tab);
      else if (e.payload === 'playpause') flash('happy', 0.8);
    }));
    unsubs.push(listen<string>('tray', (e) => {
      const map: Record<string, Tab> = { open: 'home', claude: 'claude', today: 'today', settings: 'settings' };
      openTab(map[e.payload] ?? 'home');
    }));
    unsubs.push(getCurrentWebview().onDragDropEvent((e) => {
      if (e.payload.type === 'drop') onDrop(e.payload.paths);
      else if (e.payload.type === 'enter' || e.payload.type === 'over') ui.hover = true;
    }));

    const t = setInterval(tick, 250);
    const slow = setInterval(() => {
      if (settings.weatherCity) refreshWeather(settings.weatherCity, settings.tempUnit);
      if (settings.breakMinutes > 0 && ++breakCounter >= settings.breakMinutes) {
        breakCounter = 0;
        showPeek({ kind: 'break', title: tr('Time for a short break', 'Ideje egy kis szünetnek'), subtitle: tr('Stretch, drink some water, look away from the screen 👀', 'Nyújtózz, igyál vizet, nézz el a képernyőről 👀'), icon: '🧘' }, 8);
      }
    }, 60_000);
    if (settings.weatherCity) refreshWeather(settings.weatherCity, settings.tempUnit);
    refreshAuth();

    if (!settings.welcomed) {
      settings.welcomed = true;
      setTimeout(() => showPeek({ kind: 'info', title: tr(`Hi! I'm ${settings.name} 👋`, `Szia! ${settings.name} vagyok 👋`), subtitle: tr('Hover here to open me · Ctrl+Alt+Space for Claude', 'Vidd ide az egeret · Ctrl+Alt+Space: Claude'), icon: '✨' }, 7), 800);
    }

    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape' && ui.open) close(); };
    window.addEventListener('keydown', onKey);
    return () => {
      clearInterval(t); clearInterval(slow);
      window.removeEventListener('keydown', onKey);
      unsubs.forEach((u) => u.then((f) => f()));
    };
  });

  const tabs: { id: Tab; icon: string; label: () => string }[] = [
    { id: 'home', icon: '🎵', label: () => tr('Music', 'Zene') },
    { id: 'claude', icon: '✨', label: () => 'Claude' },
    { id: 'shelf', icon: '📥', label: () => tr('Shelf', 'Polc') },
    { id: 'today', icon: '📅', label: () => tr('Today', 'Ma') },
    { id: 'settings', icon: '⚙️', label: () => tr('Settings', 'Beállítások') },
  ];
</script>

<div
  class="island"
  class:open={ui.open}
  class:peeking={!ui.open && !!ui.peek}
  style="width:{size.w}px;height:{size.h}px;--tint:{color}"
  onmouseenter={() => !ui.tracking && setHover(true)}
  onmouseleave={() => !ui.tracking && setHover(false)}
  role="region"
  aria-label="Notchling"
>
  {#if ui.open}
    <div class="panel">
      <header class="row">
        <div class="tabs row">
          {#each tabs as t}
            <button class="tab" class:on={ui.tab === t.id} onclick={() => (ui.tab = t.id)} title={t.label()}>
              <span>{t.icon}</span>{#if ui.tab === t.id}<b>{t.label()}</b>{/if}
            </button>
          {/each}
        </div>
        <div class="grow"></div>
        <span class="lvl">Lvl {level()}</span>
        <button class="icon-btn" title={ui.pinned ? tr('Unpin', 'Rögzítés ki') : tr('Keep open', 'Nyitva tart')} onclick={() => (ui.pinned = !ui.pinned)}>
          {ui.pinned ? '📌' : '📍'}
        </button>
        <button class="icon-btn" title={tr('Close (Esc)', 'Bezár (Esc)')} onclick={close}>✕</button>
      </header>
      <main>
        {#if ui.tab === 'home'}<Home {mood} />
        {:else if ui.tab === 'claude'}<Chat {mood} />
        {:else if ui.tab === 'shelf'}<Shelf />
        {:else if ui.tab === 'today'}<Today />
        {:else}<Settings {mood} />{/if}
      </main>
    </div>
  {:else if ui.peek}
    {@const p = ui.peek}
    <div class="peek row">
      {#if p.kind === 'track' && ui.artwork}
        <img class="art" src={ui.artwork} alt="" />
      {:else}
        <Mascot {mood} {color} shape={settings.shape} eyes={settings.eyes} accessory={settings.accessory} size={42} headphones={!!ui.media?.playing} />
      {/if}
      <div class="grow col" style="gap:2px">
        <div class="peek-title ellipsis">{p.icon ?? ''} {p.title}</div>
        {#if p.subtitle}<div class="small muted ellipsis">{p.subtitle}</div>{/if}
      </div>
      {#if p.kind === 'track'}<Visualizer {color} playing={!!ui.media?.playing} style={settings.visualizer} />{/if}
    </div>
  {:else}
    <div class="closed row">
      <Mascot {mood} {color} shape={settings.shape} eyes={settings.eyes} accessory={settings.accessory} size={24} headphones={!!ui.media?.playing} onclick={pet} />
      <div class="middle grow">
        {#if liveLine}
          {#key liveLine}
            <div class="lyric" class:scroll={overflow} style="--shift:{overflow ? -(measure(liveLine) - (size.w - 100)) : 0}px">{liveLine}</div>
          {/key}
        {:else if timerRunning()}
          <div class="timer-mini">⏱ {Math.floor(timerRemaining() / 60)}:{String(Math.floor(timerRemaining() % 60)).padStart(2, '0')}</div>
        {:else if ui.speech}
          <div class="speech ellipsis">{ui.speech}</div>
        {/if}
      </div>
      {#if ui.media}
        {#if ui.artwork && !liveLine}<img class="mini-art" src={ui.artwork} alt="" />{/if}
        <Visualizer {color} playing={ui.media.playing} style={settings.visualizer} width={18} height={12} />
      {:else if chat.busy}
        <span class="spark">✨</span>
      {/if}
    </div>
  {/if}
</div>

<style>
  .island {
    position: absolute; top: 0; left: 50%; transform: translateX(-50%);
    background: #000; color: #fff; overflow: hidden;
    border-radius: 0 0 16px 16px;
    transition: width .42s cubic-bezier(.32,1.3,.5,1), height .42s cubic-bezier(.32,1.3,.5,1), border-radius .3s;
    box-shadow: 0 6px 24px rgba(0,0,0,.35);
  }
  .island.peeking { border-radius: 0 0 22px 22px; }
  .island.open { border-radius: 0 0 26px 26px; box-shadow: 0 12px 40px rgba(0,0,0,.5); }
  .closed { height: 100%; padding: 0 12px 0 10px; gap: 8px; }
  .middle { display: flex; justify-content: center; align-items: center; overflow: hidden; height: 100%; position: relative; }
  .lyric {
    font-weight: 600; font-size: 12.5px; white-space: nowrap;
    color: color-mix(in srgb, var(--tint) 55%, white);
    animation: rise .3s ease-out;
  }
  .lyric.scroll {
    align-self: flex-start; margin-right: auto;
    animation: rise .3s ease-out, marquee calc(max(2.5s, -1 * var(--shift) / 40px * 1s)) linear .9s forwards;
  }
  .middle:has(.scroll) {
    justify-content: flex-start;
    mask-image: linear-gradient(90deg, transparent, #000 6%, #000 94%, transparent);
  }
  @keyframes rise { from { opacity: 0; transform: translateY(8px); } to { opacity: 1; transform: none; } }
  @keyframes marquee { to { transform: translateX(var(--shift)); } }
  .timer-mini { font-weight: 700; font-variant-numeric: tabular-nums; color: #ff8787; }
  .speech { font-size: 11px; color: rgba(255,255,255,.8); }
  .mini-art { width: 18px; height: 18px; border-radius: 4px; object-fit: cover; }
  .spark { animation: pulse 1s infinite alternate; }
  @keyframes pulse { from { opacity: .4; } to { opacity: 1; } }
  .peek { height: 100%; padding: 8px 18px 10px; gap: 12px; animation: fade .25s ease-out; }
  .peek-title { font-weight: 700; font-size: 13px; }
  .art { width: 46px; height: 46px; border-radius: 9px; object-fit: cover; }
  @keyframes fade { from { opacity: 0; } to { opacity: 1; } }
  .panel { display: flex; flex-direction: column; height: 100%; padding: 10px 14px 14px; gap: 10px; animation: fade .25s ease-out .05s both; }
  header { gap: 6px; }
  .tabs { gap: 4px; }
  .tab { display: flex; align-items: center; gap: 5px; padding: 5px 9px; border-radius: 999px; font-size: 13px; opacity: .65; }
  .tab b { font-size: 11px; }
  .tab.on { background: rgba(255,255,255,.14); opacity: 1; }
  .tab:hover { opacity: 1; }
  .lvl { font-size: 10px; font-weight: 800; color: color-mix(in srgb, var(--tint) 60%, white); margin-right: 4px; }
  main { flex: 1; min-height: 0; }
</style>
