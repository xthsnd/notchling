<script lang="ts">
  import { invoke } from '@tauri-apps/api/core';
  import Mascot from './Mascot.svelte';
  import Visualizer from './Visualizer.svelte';
  import { tr } from '../lib/i18n.svelte';
  import { askAboutSong } from '../lib/claude.svelte';
  import { lyrics, lineIndex } from '../lib/lyrics.svelte';
  import { settings, ui, tint, level, levelProgress, moodCaption, pet, position, formatTime, copyText, say, type Mood } from '../lib/store.svelte';

  let { mood }: { mood: Mood } = $props();
  const color = $derived(tint());
  const m = $derived(ui.media);
  const pos = $derived(position());
  const idx = $derived(lyrics.status === 'synced' ? lineIndex(pos) : -1);
  let lyricBox: HTMLDivElement | undefined = $state();

  $effect(() => {
    if (idx < 0 || !lyricBox) return;
    const el = lyricBox.querySelector<HTMLElement>(`[data-i="${idx}"]`);
    el?.scrollIntoView({ block: 'center', behavior: 'smooth' });
  });

  const control = (action: string) => invoke('media_control', { action });
  function seek(e: MouseEvent) {
    if (!m?.duration || !m.can_seek) return;
    const r = (e.currentTarget as HTMLElement).getBoundingClientRect();
    invoke('media_seek', { seconds: ((e.clientX - r.left) / r.width) * m.duration });
  }
  function copyNowPlaying() {
    if (!m) return;
    copyText(`${m.title} – ${m.artist}`);
    say(tr('Copied!', 'Kimásolva!'), 1.5);
  }
</script>

<div class="home">
  <div class="mascot-col card">
    <Mascot {mood} {color} shape={settings.shape} eyes={settings.eyes} accessory={settings.accessory} size={92} headphones={!!m?.playing} onclick={pet} />
    {#if ui.speech}<div class="bubble">{ui.speech}</div>{/if}
    <b>{settings.name}</b>
    <div class="tiny muted center">{moodCaption(mood)}</div>
    <div class="xp"><div style="width:{levelProgress() * 100}%;background:{color}"></div></div>
    <div class="tiny faint">Lvl {level()} · {settings.xp} XP</div>
  </div>

  {#if m}
    <div class="player card">
      <div class="row" style="gap:12px">
        {#if ui.artwork}
          <img class="art" src={ui.artwork} alt="" />
        {:else}
          <div class="art placeholder">🎵</div>
        {/if}
        <div class="grow col" style="gap:3px">
          <div class="title ellipsis">{m.title}</div>
          <div class="muted ellipsis">{m.artist}</div>
          <div class="tiny faint ellipsis">{m.album}{m.album ? ' · ' : ''}{m.source}</div>
        </div>
        <Visualizer {color} playing={m.playing} style={settings.visualizer} width={26} height={18} />
      </div>
      {#if m.duration > 0}
        <div class="progress" class:seekable={m.can_seek} onclick={seek} role="presentation">
          <div style="width:{(pos / m.duration) * 100}%;background:{color}"></div>
        </div>
        <div class="row tiny faint" style="justify-content:space-between"><span>{formatTime(pos)}</span><span>-{formatTime(m.duration - pos)}</span></div>
      {/if}
      <div class="row controls">
        <button class="icon-btn big" onclick={() => control('previous')}>⏮</button>
        <button class="icon-btn big play" onclick={() => control('play_pause')}>{m.playing ? '⏸' : '▶️'}</button>
        <button class="icon-btn big" onclick={() => control('next')}>⏭</button>
      </div>
      <div class="row" style="justify-content:center;gap:6px">
        <button class="chip" onclick={askAboutSong}>✨ {tr('Ask Claude', 'Kérdezd Claude-ot')}</button>
        <button class="chip" onclick={copyNowPlaying}>📋 {tr('Copy', 'Másolás')}</button>
      </div>
    </div>

    <div class="lyrics card">
      <div class="card-title">🎤 {tr('Lyrics', 'Dalszöveg')}</div>
      <div class="lyric-box" bind:this={lyricBox}>
        {#if !settings.lyricsEnabled}
          <div class="muted small">{tr('Lyrics are off (⚙︎ → Music).', 'A dalszöveg ki van kapcsolva (⚙︎ → Zene).')}</div>
        {:else if lyrics.status === 'loading'}
          <div class="muted small">{tr('Looking for lyrics…', 'Dalszöveg keresése…')}</div>
        {:else if lyrics.status === 'synced'}
          {#each lyrics.lines as l, i}
            <button class="line" class:now={i === idx} class:past={i < idx} data-i={i}
              onclick={() => m?.can_seek && invoke('media_seek', { seconds: l.t })}>{l.text || '♪'}</button>
          {/each}
        {:else if lyrics.status === 'plain'}
          <pre class="plain">{lyrics.plain}</pre>
        {:else}
          <div class="muted small">{tr('No lyrics found for this song.', 'Ehhez a dalhoz nincs dalszöveg.')}</div>
        {/if}
      </div>
    </div>
  {:else}
    <div class="empty card">
      <div style="font-size:30px">🎧</div>
      <b>{tr('Nothing playing', 'Most nem szól semmi')}</b>
      <div class="muted small center">
        {tr(`Play something in Spotify, your browser or any player – ${settings.name} will start dancing, with live lyrics!`,
            `Indíts el valamit a Spotify-ban, a böngészőben vagy bármilyen lejátszóban – ${settings.name} táncolni kezd, élő dalszöveggel!`)}
      </div>
    </div>
  {/if}
</div>

<style>
  .home { display: grid; grid-template-columns: 150px 1fr 220px; gap: 10px; height: 100%; }
  .mascot-col { align-items: center; justify-content: center; text-align: center; position: relative; }
  .center { text-align: center; }
  .bubble { position: absolute; top: 8px; left: 8px; right: 8px; background: #fff; color: #111; border-radius: 10px; padding: 5px 7px; font-size: 10.5px; font-weight: 600; }
  .xp { width: 90px; height: 5px; border-radius: 3px; background: rgba(255,255,255,.12); overflow: hidden; }
  .xp div { height: 100%; }
  .player { justify-content: center; gap: 12px; }
  .art { width: 64px; height: 64px; border-radius: 12px; object-fit: cover; flex: none; }
  .placeholder { display: grid; place-items: center; background: rgba(255,255,255,.08); font-size: 26px; }
  .title { font-size: 14px; font-weight: 700; }
  .progress { height: 5px; border-radius: 3px; background: rgba(255,255,255,.12); overflow: hidden; }
  .progress.seekable { cursor: pointer; }
  .progress div { height: 100%; transition: width .25s linear; }
  .controls { justify-content: center; gap: 14px; }
  .play { background: rgba(255,255,255,.12); }
  .empty { grid-column: span 2; align-items: center; justify-content: center; text-align: center; gap: 8px; padding: 20px 60px; }
  .lyric-box { overflow-y: auto; flex: 1; display: flex; flex-direction: column; gap: 6px; padding: 30px 0; mask-image: linear-gradient(transparent, #000 18%, #000 82%, transparent); }
  .line { text-align: left; font-size: 12px; font-weight: 600; color: rgba(255,255,255,.35); transition: color .3s, transform .3s; transform-origin: left; }
  .line.past { color: rgba(255,255,255,.22); }
  .line.now { color: #fff; transform: scale(1.06); }
  .line:hover { color: rgba(255,255,255,.7); }
  .plain { white-space: pre-wrap; font: inherit; font-size: 11px; color: rgba(255,255,255,.7); margin: 0; }
</style>
