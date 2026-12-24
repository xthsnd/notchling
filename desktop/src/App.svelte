<script lang="ts">
  import { invoke } from '@tauri-apps/api/core';
  import { listen } from '@tauri-apps/api/event';
  import { getCurrentWebview } from '@tauri-apps/api/webview';
  import { onMount } from 'svelte';
  import { Spring } from 'svelte/motion';
  import { slide } from 'svelte/transition';
  import Icon, { type IconName } from './components/Icon.svelte';
  import { blurScale, sendPill, receivePill, perfFlags, detectLowEnd } from './lib/motion';
  import Mascot from './components/Mascot.svelte';
  import Visualizer from './components/Visualizer.svelte';
  import Home from './components/Home.svelte';
  import Chat from './components/Chat.svelte';
  import Shelf from './components/Shelf.svelte';
  import Today from './components/Today.svelte';
  import Toolbox from './components/Toolbox.svelte';
  import Settings from './components/Settings.svelte';
  import { box, grabText, setAwake, tickToolbox } from './lib/toolbox.svelte';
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
    const cache = new Map<string, number>();
    return (s: string) => {
      let w = cache.get(s);
      if (w === undefined) {
        c.font = '600 12.5px "Inter Variable", system-ui, sans-serif';
        w = c.measureText(s).width;
        if (cache.size > 300) cache.clear();
        cache.set(s, w);
      }
      return w;
    };
  })();

  // Low-power mode: auto-detected on weak machines, or chosen in Settings.
  const lowEnd = detectLowEnd();
  $effect(() => {
    const lite = settings.performance === 'lite' || (settings.performance === 'auto' && lowEnd);
    perfFlags.lite = lite;
    document.documentElement.classList.toggle('lite', lite);
  });

  const size = $derived.by(() => {
    if (ui.open) return { w: 700, h: 410 };
    if (ui.peek) return { w: 420, h: 72 };
    if (liveLine) return { w: Math.min(Math.max(measure(liveLine) + 120, 220), 480), h: CLOSED_H };
    if (ui.media || timer.endAt || timer.pausedRemaining) return { w: 220, h: CLOSED_H };
    return { w: 180, h: 30 };
  });
  const overflow = $derived(liveLine ? measure(liveLine) > size.w - 100 : false);
  const radius = $derived(ui.open ? 28 : ui.peek ? 24 : 15);
  // Hovering the closed island makes it "breathe out" a little, like the Mac notch.
  const grow = $derived(!ui.open && !ui.peek && ui.hover ? { w: 18, h: 5 } : { w: 0, h: 0 });
  const shape = new Spring({ w: 180, h: 30, r: 15 }, { stiffness: 0.13, damping: 0.62, precision: 0.3 });
  $effect(() => {
    shape.target = { w: size.w + grow.w, h: size.h + grow.h, r: radius };
  });

  $effect(() => {
    invoke('set_hit_rect', { x: (WIN_W - size.w - 24) / 2, y: 0, w: size.w + 24, h: size.h + 6 });
  });

  // ----- open / close -----
  let openTimer: ReturnType<typeof setTimeout> | undefined;
  let closeTimer: ReturnType<typeof setTimeout> | undefined;
  function setHover(inside: boolean) {
    ui.hover = inside;
    clearTimeout(openTimer); clearTimeout(closeTimer);
    // A pop-up with a button must stay put while the cursor travels to it.
    if (inside && !ui.open && !ui.peek?.action) openTimer = setTimeout(() => (ui.open = true), settings.hoverDelay * 1000);
    if (!inside && ui.open && !ui.pinned && !(ui.tab === 'tools' && (box.query || box.qr || box.mirror))) closeTimer = setTimeout(() => close(), 220);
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
        if (settings.peekOnTrack && m.playing && !ui.open) showPeek({ kind: 'track', title: m.title, subtitle: m.artist, icon: 'music' });
        if (settings.reactions && Math.random() < 0.35) {
          const lines = [tr('Ooh, I like this one!', 'Ó, ezt szeretem!'), tr('Banger alert', 'Ez egy bomba'), tr('*starts dancing*', '*táncolni kezd*'), tr('Turn it up!', 'Hangosabban!')];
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
    showPeek({ kind: 'info', title: tr(`${paths.length} on the shelf`, `${paths.length} a polcon`), subtitle: tr('Open the Shelf to use them', 'A Polcon éred el őket'), icon: 'inbox' }, 2.5);
  }

  // ----- tick -----
  let breakCounter = 0;
  function tick() {
    ui.now = Date.now();
    tickToolbox();
    if (timer.endAt && timerRemaining() <= 0) {
      const label = timer.label;
      cancelTimer();
      stats.focus += 1;
      reward(2);
      chime('done');
      flash('surprised', 2);
      showPeek({ kind: 'timer', title: tr("Time's up!", 'Lejárt az idő!'), subtitle: label, icon: 'alarm' }, 6);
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
      else if (e.payload === 'tools') ui.open && ui.tab === 'tools' ? close() : openTab('tools');
      else if (e.payload === 'grab') grabText();
      else if (e.payload === 'playpause') flash('happy', 0.8);
    }));
    unsubs.push(listen<string>('tray', (e) => {
      const map: Record<string, Tab> = { open: 'home', claude: 'claude', today: 'today', tools: 'tools', settings: 'settings' };
      openTab(map[e.payload] ?? 'home');
    }));
    unsubs.push(getCurrentWebview().onDragDropEvent((e) => {
      if (e.payload.type === 'drop') onDrop(e.payload.paths);
      else if (e.payload.type === 'enter' || e.payload.type === 'over') ui.hover = true;
    }));

    // Adaptive clock: 4×/s only while something on screen needs it (lyrics, timer, open panel), else 1×/s.
    let t: ReturnType<typeof setTimeout>;
    const loop = () => {
      tick();
      const busy = ui.open || timer.endAt > 0 || (ui.media?.playing && settings.lyricsEnabled && settings.liveLyrics && lyrics.status === 'synced');
      t = setTimeout(loop, busy ? 250 : 1000);
    };
    loop();
    const slow = setInterval(() => {
      if (settings.weatherCity) refreshWeather(settings.weatherCity, settings.tempUnit);
      if (settings.breakMinutes > 0 && ++breakCounter >= settings.breakMinutes) {
        breakCounter = 0;
        showPeek({ kind: 'break', title: tr('Time for a short break', 'Ideje egy kis szünetnek'), subtitle: tr('Stretch, drink some water, look away from the screen', 'Nyújtózz, igyál vizet, nézz el a képernyőről'), icon: 'coffee' }, 8);
      }
    }, 60_000);
    if (settings.weatherCity) refreshWeather(settings.weatherCity, settings.tempUnit);
    refreshAuth();

    if (!settings.welcomed) {
      settings.welcomed = true;
      setTimeout(() => showPeek({ kind: 'info', title: tr(`Hi! I'm ${settings.name}`, `Szia! ${settings.name} vagyok`), subtitle: tr('Hover here to open me · Ctrl+Alt+Space for Claude', 'Vidd ide az egeret · Ctrl+Alt+Space: Claude'), icon: 'hand' }, 7), 800);
    }

    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape' && ui.open) close(); };
    window.addEventListener('keydown', onKey);
    return () => {
      clearTimeout(t); clearInterval(slow);
      window.removeEventListener('keydown', onKey);
      unsubs.forEach((u) => u.then((f) => f()));
    };
  });

  const tabs: { id: Tab; icon: IconName; label: () => string }[] = [
    { id: 'home', icon: 'music', label: () => tr('Music', 'Zene') },
    { id: 'claude', icon: 'sparkles', label: () => 'Claude' },
    { id: 'shelf', icon: 'inbox', label: () => tr('Shelf', 'Polc') },
    { id: 'today', icon: 'calendar', label: () => tr('Today', 'Ma') },
    { id: 'tools', icon: 'tools', label: () => tr('Tools', 'Eszköztár') },
    { id: 'settings', icon: 'settings', label: () => tr('Settings', 'Beállítások') },
  ];
</script>

{#snippet peekAction()}
  {#if ui.peek?.action}
    {@const a = ui.peek.action}
    <button class="chip" onclick={() => { a.run(); ui.peek = null; }}>{a.label}</button>
    <button class="icon-btn" title={tr('Dismiss', 'Rendben')} onclick={() => (ui.peek = null)}><Icon name="check" size={15} /></button>
  {/if}
{/snippet}

<div
  class="wrap"
  style="width:{shape.current.w}px;height:{shape.current.h}px;--tint:{color};--r:{shape.current.r}px"
  onmouseenter={() => !ui.tracking && setHover(true)}
  onmouseleave={() => !ui.tracking && setHover(false)}
  role="region"
  aria-label="Notchling"
>
  <span class="ear left"></span><span class="ear right"></span>
  <div class="island" class:open={ui.open}>
    {#if ui.open}
      <div class="panel" in:blurScale={{ delay: 70, duration: 340, scale: 0.95, blur: 12, y: -10 }} out:blurScale={{ duration: 170, scale: 0.97, blur: 8 }}>
        <header class="row">
          <div class="tabs row">
            {#each tabs as t (t.id)}
              <button class="tab" class:on={ui.tab === t.id} onclick={() => (ui.tab = t.id)} title={t.label()}>
                {#if ui.tab === t.id}<span class="pill" in:receivePill={{ key: 'pill' }} out:sendPill={{ key: 'pill' }}></span>{/if}
                <Icon name={t.icon} size={14} stroke={2.2} />
                {#if ui.tab === t.id}<span class="label" transition:slide={{ axis: 'x', duration: 260 }}>{t.label()}</span>{/if}
              </button>
            {/each}
          </div>
          <div class="grow"></div>
          {#if box.awake}<button class="icon-btn" style="color:var(--tint)" title={tr('Keeping awake – click to stop', 'Ébren tartás – kattints a leállításhoz')} onclick={() => setAwake(false)}><Icon name="coffee" size={14} /></button>{/if}
          <span class="lvl"><Icon name="star" size={10} fill color="currentColor" /> {level()}</span>
          <button class="icon-btn" title={ui.pinned ? tr('Unpin', 'Rögzítés ki') : tr('Keep open', 'Nyitva tart')} onclick={() => (ui.pinned = !ui.pinned)}>
            {#key ui.pinned}<span class="swap" in:blurScale={{ duration: 200, scale: 0.5 }}><Icon name={ui.pinned ? 'pin' : 'unpin'} size={14} /></span>{/key}
          </button>
          <button class="icon-btn" title={tr('Close (Esc)', 'Bezár (Esc)')} onclick={close}><Icon name="x" size={15} /></button>
        </header>
        {#key ui.tab}
          <main in:blurScale={{ duration: 280, y: 8, blur: 6, scale: 0.985 }}>
            {#if ui.tab === 'home'}<Home {mood} />
            {:else if ui.tab === 'claude'}<Chat {mood} />
            {:else if ui.tab === 'shelf'}<Shelf />
            {:else if ui.tab === 'today'}<Today />
            {:else if ui.tab === 'tools'}<Toolbox />
            {:else}<Settings {mood} />{/if}
          </main>
        {/key}
        {#if ui.peek?.kind === 'remind'}
          <div class="banner" in:blurScale={{ y: 14 }} out:blurScale={{ duration: 160, y: 10 }}>
            <Icon name="bell" size={16} color="#ffd43b" /><b class="grow ellipsis">{ui.peek.title}</b>{@render peekAction()}
          </div>
        {/if}
      </div>
    {:else if ui.peek}
      {@const p = ui.peek}
      <div class="peek row" in:blurScale={{ delay: 60, duration: 300, scale: 0.9, blur: 10 }} out:blurScale={{ duration: 160, scale: 0.94 }}>
        {#if p.kind === 'track' && ui.artwork}
          <img class="art" src={ui.artwork} alt="" />
        {:else if p.icon && p.kind !== 'info'}
          <div class="peek-icon" style="--c:{color}"><Icon name={p.icon} size={20} stroke={2.2} /></div>
        {:else}
          <Mascot {mood} {color} shape={settings.shape} eyes={settings.eyes} accessory={settings.accessory} size={42} headphones={!!ui.media?.playing} />
        {/if}
        <div class="grow col" style="gap:2px">
          <div class="peek-title ellipsis">{p.title}</div>
          {#if p.subtitle}<div class="small muted ellipsis">{p.subtitle}</div>{/if}
        </div>
        {@render peekAction()}
        {#if p.kind === 'track'}<Visualizer {color} playing={!!ui.media?.playing} style={settings.visualizer} />{/if}
      </div>
    {:else}
      <div class="closed row" in:blurScale={{ delay: 80, duration: 260, scale: 0.9, blur: 6 }} out:blurScale={{ duration: 120 }}>
        <Mascot {mood} {color} shape={settings.shape} eyes={settings.eyes} accessory={settings.accessory} size={24} headphones={!!ui.media?.playing} onclick={pet} />
        <div class="middle grow" class:fade-edges={overflow}>
          {#if liveLine}
            {#key liveLine}
              <div class="lyric" class:scroll={overflow}
                in:blurScale={{ duration: 340, y: 11, blur: 5, scale: 0.92 }} out:blurScale={{ duration: 220, y: -11, blur: 5, scale: 0.92 }}>
                <span style="--shift:{overflow ? -(measure(liveLine) - (size.w - 100)) : 0}px">{liveLine}</span>
              </div>
            {/key}
          {:else if timerRunning()}
            <div class="lyric timer-mini" in:blurScale><Icon name="timer" size={12} stroke={2.4} /> {Math.floor(timerRemaining() / 60)}:{String(Math.floor(timerRemaining() % 60)).padStart(2, '0')}</div>
          {:else if ui.speech}
            {#key ui.speech}<div class="lyric speech" in:blurScale={{ y: 6 }} out:blurScale={{ duration: 150 }}><span>{ui.speech}</span></div>{/key}
          {/if}
        </div>
        {#if ui.media}
          {#if ui.artwork && !liveLine}<img class="mini-art" src={ui.artwork} alt="" in:blurScale={{ scale: 0.6 }} />{/if}
          <Visualizer {color} playing={ui.media.playing} style={settings.visualizer} width={18} height={12} />
        {:else if chat.busy}
          <span class="spark"><Icon name="sparkles" size={13} color={color} /></span>
        {/if}
      </div>
    {/if}
  </div>
</div>

<style>
  .wrap { position: absolute; top: 0; left: 50%; transform: translateX(-50%); }
  .island {
    position: absolute; inset: 0; background: #000; color: #fff; overflow: hidden;
    border-radius: 0 0 var(--r) var(--r);
    box-shadow: 0 8px 26px rgba(0,0,0,.32), inset 0 -1px 0 rgba(255,255,255,.05);
    transition: box-shadow .4s;
  }
  .island.open { box-shadow: 0 18px 50px rgba(0,0,0,.55), inset 0 -1px 0 rgba(255,255,255,.06); }
  /* concave "ears" that blend the island into the top edge, like the MacBook notch */
  .ear { position: absolute; top: 0; width: 12px; height: 12px; pointer-events: none; }
  .ear.left { left: -12px; background: radial-gradient(circle at 0 100%, transparent 11.5px, #000 12px); }
  .ear.right { right: -12px; background: radial-gradient(circle at 100% 100%, transparent 11.5px, #000 12px); }

  .closed { position: absolute; inset: 0; padding: 0 13px 0 11px; gap: 8px; }
  .middle { position: relative; height: 100%; overflow: hidden; }
  .middle.fade-edges { mask-image: linear-gradient(90deg, transparent, #000 7%, #000 93%, transparent); }
  .lyric {
    position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; gap: 5px;
    font-weight: 600; font-size: 12.5px; white-space: nowrap; letter-spacing: -0.01em;
    color: color-mix(in srgb, var(--tint) 50%, white);
  }
  .lyric.scroll { justify-content: flex-start; }
  .lyric.scroll span { animation: marquee calc(max(2.5s, -1 * var(--shift) / 40px * 1s)) cubic-bezier(.45,0,.55,1) 1s forwards; }
  @keyframes marquee { to { transform: translateX(var(--shift)); } }
  .timer-mini { font-variant-numeric: tabular-nums; color: #ff8787; font-weight: 700; }
  .speech { font-size: 11px; font-weight: 500; color: rgba(255,255,255,.85); }
  .speech span { overflow: hidden; text-overflow: ellipsis; }
  .mini-art { width: 18px; height: 18px; border-radius: 5px; object-fit: cover; }
  .spark { display: grid; animation: pulse 1s ease-in-out infinite alternate; }
  @keyframes pulse { from { opacity: .4; transform: scale(.85); } to { opacity: 1; transform: scale(1.05); } }

  .peek { position: absolute; top: 0; left: calc(50% - 210px); width: 420px; height: 72px; padding: 8px 18px 10px; gap: 12px; }
  .peek-title { font-weight: 700; font-size: 13px; letter-spacing: -0.01em; }
  .peek-icon { width: 40px; height: 40px; border-radius: 12px; display: grid; place-items: center; flex: none;
    color: color-mix(in srgb, var(--c) 40%, white); background: color-mix(in srgb, var(--c) 28%, transparent); }
  .art { width: 46px; height: 46px; border-radius: 10px; object-fit: cover; box-shadow: 0 4px 14px rgba(0,0,0,.5); }

  .panel { position: absolute; top: 0; left: calc(50% - 350px); width: 700px; height: 410px;
    display: flex; flex-direction: column; padding: 10px 14px 14px; gap: 10px; }
  .banner { position: absolute; left: 50%; bottom: 16px; margin-left: -210px; width: 420px; display: flex; align-items: center; gap: 10px;
    padding: 9px 12px 9px 15px; border-radius: 16px; background: #26262e; box-shadow: 0 10px 30px rgba(0,0,0,.6); font-size: 13px; }
  header { gap: 6px; }
  .tabs { gap: 2px; }
  .tab { position: relative; isolation: isolate; display: flex; align-items: center; gap: 6px; padding: 6px 10px; border-radius: 999px;
    color: rgba(255,255,255,.55); white-space: nowrap; }
  .tab:hover { color: rgba(255,255,255,.9); }
  .tab.on { color: #fff; }
  .pill { position: absolute; inset: 0; border-radius: 999px; background: rgba(255,255,255,.15); z-index: -1; }
  .label { font-size: 11.5px; font-weight: 650; overflow: hidden; }
  .lvl { display: inline-flex; align-items: center; gap: 3px; font-size: 10.5px; font-weight: 800; margin-right: 2px;
    color: color-mix(in srgb, var(--tint) 55%, white); }
  .swap { display: grid; }
  main { flex: 1; min-height: 0; }
</style>
