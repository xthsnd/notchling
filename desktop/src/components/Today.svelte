<script lang="ts">
  import { invoke } from '@tauri-apps/api/core';
  import { onMount } from 'svelte';
  import { flip } from 'svelte/animate';
  import Icon from './Icon.svelte';
  import { blurScale } from '../lib/motion';
  import { tr, loc } from '../lib/i18n.svelte';
  import { weather, weatherIcon, weatherText, refreshWeather } from '../lib/weather.svelte';
  import {
    settings, tasks, stats, timer, tint, ui, addTask, toggleTask, removeTask, startTimer, pauseTimer, resumeTimer, cancelTimer,
    extendTimer, timerActive, timerRunning, timerRemaining, formatTime,
  } from '../lib/store.svelte';

  let draft = $state('');
  let label = $state('');
  let sys = $state<{ cpu: number; memory: number; uptime_minutes: number } | null>(null);
  const open = $derived(tasks.filter((t) => !t.done));
  const done = $derived(tasks.filter((t) => t.done));
  const progress = $derived(timer.total ? 1 - timerRemaining() / timer.total : 0);
  const unit = $derived(settings.tempUnit === 'f' ? '°F' : '°C');
  const locale = $derived(loc.lang === 'hu' ? 'hu-HU' : 'en-US');

  onMount(() => {
    const load = async () => (sys = await invoke('system_stats'));
    load();
    const t = setInterval(load, 3000);
    if (settings.weatherCity) refreshWeather(settings.weatherCity, settings.tempUnit);
    return () => clearInterval(t);
  });

  function add() { addTask(draft); draft = ''; }
  const presets: [string, number][] = [['5m', 5], ['15m', 15], ['25m', 25], ['45m', 45], ['60m', 60], ['90m', 90]];
</script>

<div class="today">
  <div class="card">
    <div class="card-title"><Icon name="timer" size={12} /> {tr('Focus timer', 'Fókusz időzítő')}</div>
    {#if timerActive()}
      <div class="ring" style="--p:{progress};--c:{tint()}">
        <div class="inner">
          <div class="big">{formatTime(timerRemaining())}</div>
          <div class="tiny muted ellipsis">{timer.label}</div>
        </div>
      </div>
      <div class="row" style="justify-content:center">
        {#if timerRunning()}<button class="icon-btn" onclick={pauseTimer}><Icon name="pause" size={14} fill /></button>{:else}<button class="icon-btn" onclick={resumeTimer}><Icon name="play" size={14} fill /></button>{/if}
        <button class="chip" onclick={() => extendTimer(5)}><Icon name="plus" size={11} />5m</button>
        <button class="icon-btn" onclick={cancelTimer}><Icon name="x" size={14} /></button>
      </div>
    {:else}
      <input bind:value={label} placeholder={tr('What are you focusing on?', 'Mire fókuszálsz?')} />
      <div class="presets">
        {#each presets as [l, m]}
          <button class="chip" onclick={() => startTimer(m, label || (m === 25 ? 'Pomodoro' : ''))}>{l}</button>
        {/each}
      </div>
      <div class="tiny faint">{stats.focus ? tr(`Focus sessions today: ${stats.focus}`, `Mai fókusz: ${stats.focus}`) : tr('Tip: ask Claude “start 10 minutes”', 'Tipp: kérd Claude-tól: „indíts 10 percet”')}</div>
    {/if}
  </div>

  <div class="card tasks">
    <div class="card-title"><Icon name="tasks" size={12} /> {tr('Tasks', 'Feladatok')} <span class="faint">· {open.length}</span>
      <div class="grow"></div>
      {#if done.length}<button class="tiny muted" onclick={() => done.forEach((t) => removeTask(t.id))}>{tr('Clear done', 'Készek törlése')}</button>{/if}
    </div>
    <div class="row">
      <input class="grow" bind:value={draft} onkeydown={(e) => e.key === 'Enter' && add()} placeholder={tr('Add a task…', 'Új feladat…')} />
    </div>
    <div class="task-list">
      {#if !tasks.length}<div class="muted small">{tr('Nothing yet. Claude can add tasks too.', 'Még üres. Claude is tud ide írni.')}</div>{/if}
      {#each [...open, ...done] as t (t.id)}
        <div class="task row" class:done={t.done} animate:flip={{ duration: 350 }} in:blurScale={{ y: -6, blur: 6 }} out:blurScale={{ duration: 160, x: 10 }}>
          <button class="check" onclick={() => toggleTask(t)} style="--c:{tint()}">
            {#if t.done}<span class="swap" in:blurScale={{ scale: 0.3, duration: 260 }}><Icon name="check" size={10} stroke={3.4} /></span>{/if}
          </button>
          <span class="grow">{t.text}</span>
          <button class="del" onclick={() => removeTask(t.id)}><Icon name="x" size={11} /></button>
        </div>
      {/each}
    </div>
  </div>

  <div class="side">
    <div class="card">
      <div class="card-title"><Icon name="cloudSun" size={12} /> {tr('Weather', 'Időjárás')}</div>
      {#if !settings.weatherCity}
        <div class="muted small">{tr('Set your city in Settings.', 'Állítsd be a városod a beállításokban.')}</div>
        <button class="chip" style="align-self:flex-start" onclick={() => (ui.tab = 'settings')}>{tr('Open settings', 'Beállítások')}</button>
      {:else if weather.temp != null}
        {@const wi = weatherIcon(weather.code)}
        <div class="row">
          <span style="color:{wi.color}"><Icon name={wi.name} size={30} stroke={1.8} /></span>
          <div class="col" style="gap:0">
            <b style="font-size:20px">{Math.round(weather.temp)}{unit}</b>
            <span class="tiny muted">{weatherText(weather.code)} · {weather.place}</span>
          </div>
        </div>
        <div class="row days">
          {#each weather.days.slice(1, 4) as d}
            {@const di = weatherIcon(d.code)}
            <div class="day">
              <div class="tiny">{d.date.toLocaleDateString(locale, { weekday: 'short' })}</div>
              <div style="color:{di.color};display:grid;place-items:center;padding:2px 0"><Icon name={di.name} size={15} /></div>
              <div class="tiny muted">{Math.round(d.max)}°/{Math.round(d.min)}°</div>
            </div>
          {/each}
        </div>
      {:else if weather.error}
        <div class="small" style="color:#ffb86b">{weather.error}</div>
      {:else}
        <div class="muted small">…</div>
      {/if}
    </div>

    <div class="card">
      <div class="card-title"><Icon name="stats" size={12} /> {tr('Today', 'Ma')}</div>
      <div class="stats">
        <span title={tr('Songs', 'Dalok')}><Icon name="music" size={12} color="#f783ac" /> {stats.songs}</span>
        <span title={tr('Focus sessions', 'Fókusz')}><Icon name="timer" size={12} color="#ff8787" /> {stats.focus}</span>
        <span title={tr('Tasks done', 'Kész feladat')}><Icon name="done" size={12} color="#69db7c" /> {stats.tasks}</span>
        <span title={tr('Chats', 'Chatek')}><Icon name="sparkles" size={12} color="#b197fc" /> {stats.chats}</span>
      </div>
      {#if sys}
        <div class="meter"><span>CPU</span><div><i style="width:{sys.cpu * 100}%;background:#ff922b"></i></div><b>{Math.round(sys.cpu * 100)}%</b></div>
        <div class="meter"><span>RAM</span><div><i style="width:{sys.memory * 100}%;background:#845ef7"></i></div><b>{Math.round(sys.memory * 100)}%</b></div>
      {/if}
    </div>
  </div>
</div>

<style>
  .today { display: grid; grid-template-columns: 180px 1fr 200px; gap: 10px; height: 100%; }
  .presets { display: grid; grid-template-columns: repeat(3, 1fr); gap: 5px; }
  .ring { width: 116px; height: 116px; border-radius: 50%; align-self: center; display: grid; place-items: center;
    background: conic-gradient(var(--c) calc(var(--p) * 360deg), rgba(255,255,255,.1) 0); }
  .inner { width: 100px; height: 100px; border-radius: 50%; background: #141418; display: flex; flex-direction: column; align-items: center; justify-content: center; padding: 0 8px; }
  .big { font-size: 20px; font-weight: 800; font-variant-numeric: tabular-nums; }
  .task-list { overflow-y: auto; display: flex; flex-direction: column; gap: 4px; }
  .task { font-size: 11.5px; gap: 8px; padding: 2px 0; user-select: text; }
  .task.done span { text-decoration: line-through; opacity: .4; }
  .check { width: 17px; height: 17px; border-radius: 50%; border: 1.5px solid rgba(255,255,255,.45); display: grid; place-items: center; flex: none;
    transition: background .25s, border-color .25s, transform .25s cubic-bezier(.34,1.56,.64,1); }
  .task span.grow { transition: opacity .3s; }
  .task.done .check { background: var(--c); border-color: var(--c); }
  .del { opacity: 0; font-size: 10px; }
  .task:hover .del { opacity: .6; }
  .side { display: flex; flex-direction: column; gap: 10px; min-height: 0; }
  .days { justify-content: space-between; }
  .day { text-align: center; }
  .stats { display: grid; grid-template-columns: 1fr 1fr; gap: 4px; font-size: 11.5px; font-weight: 650; }
  .stats span { display: inline-flex; align-items: center; gap: 5px; }
  .swap { display: grid; color: #000; }
  .ring { transition: background .5s; }
  .meter { display: grid; grid-template-columns: 30px 1fr 32px; align-items: center; gap: 6px; font-size: 10px; }
  .meter div { height: 5px; border-radius: 3px; background: rgba(255,255,255,.1); overflow: hidden; }
  .meter i { display: block; height: 100%; transition: width .5s; }
  .meter b { text-align: right; }
</style>
