<script lang="ts">
  import { onMount } from 'svelte';
  import { flip } from 'svelte/animate';
  import qrcode from 'qrcode-generator';
  import Icon, { type IconName } from './Icon.svelte';
  import { blurScale } from '../lib/motion';
  import { tr } from '../lib/i18n.svelte';
  import { send } from '../lib/claude.svelte';
  import { settings, ui } from '../lib/store.svelte';
  import {
    box, canPickColor, city, clipboardText, copy, drink, grabText, pickColor, queryChanged, refreshApps, removeReminder,
    resetToolbox, results, setAwake, showQR, toggleMirror, when, ZONES, zoneTime,
  } from '../lib/toolbox.svelte';
  import { say } from '../lib/store.svelte';

  let input: HTMLInputElement;
  let list = $state<HTMLElement>();
  const found = $derived(results(send));

  onMount(() => {
    refreshApps();
    input.focus();
    return resetToolbox;
  });

  function onKey(e: KeyboardEvent) {
    if (e.key === 'ArrowDown') box.selected = Math.min(box.selected + 1, Math.max(0, found.length - 1));
    else if (e.key === 'ArrowUp') box.selected = Math.max(0, box.selected - 1);
    else if (e.key === 'Enter' && !e.isComposing) found[box.selected]?.run();
    else if (e.key === 'Escape' && box.query) { box.query = ''; queryChanged(); e.stopPropagation(); }
    else return;
    e.preventDefault();
    requestAnimationFrame(() => list?.querySelector('.sel')?.scrollIntoView({ block: 'nearest' }));
  }

  const qrSvg = $derived.by(() => {
    if (!box.qr) return '';
    const code = qrcode(0, 'M');
    // The library works on Latin-1 characters, so hand it the UTF-8 bytes.
    code.addData(String.fromCharCode(...new TextEncoder().encode(box.qr)), 'Byte');
    code.make();
    return `data:image/svg+xml,${encodeURIComponent(code.createSvgTag({ cellSize: 4, margin: 8 }))}`;
  });

  async function askClipboard() {
    const t = await clipboardText();
    if (!t) { say(tr('The clipboard is empty', 'Üres a vágólap'), 2); return; }
    ui.tab = 'claude';
    send(tr('Help me with this:', 'Segíts ezzel:') + '\n\n' + t.slice(0, 50_000));
  }
  async function translateClipboard() {
    const t = await clipboardText();
    if (!t) { say(tr('The clipboard is empty', 'Üres a vágólap'), 2); return; }
    ui.tab = 'claude';
    send(tr('Translate to English (if it is already English, to Hungarian). Return only the translation:', 'Fordítsd le magyarra (ha már magyar, akkor angolra). Csak a fordítást add vissza:') + '\n\n' + t.slice(0, 50_000));
  }
  function tidyNotes() {
    const t = box.notes;
    ui.tab = 'claude';
    send(tr('Tidy up these notes into a clear, short list and point out anything I should do:', 'Rendezd ezt a jegyzetet áttekinthető, rövid listába, és emeld ki, mi a teendőm:') + '\n\n' + t);
  }

  interface Tile { icon: IconName; label: string; title: string; on?: boolean; run: () => void }
  const tiles = $derived.by(() => {
    const t: Tile[] = [{
      icon: 'coffee', on: box.awake, run: () => setAwake(!box.awake),
      label: box.awakeUntil ? '→ ' + when(box.awakeUntil) : tr('Awake', 'Ébren'),
      title: tr('Keep the computer awake', 'Ne aludjon el a gép'),
    }];
    if (box.os === 'windows') t.push({ icon: 'grab', label: tr('Grab text', 'Szöveg'), title: tr('Copy text from anywhere on the screen (Ctrl+Alt+T)', 'Szöveg kimásolása bárhonnan a képernyőről (Ctrl+Alt+T)'), run: grabText });
    if (canPickColor) t.push({ icon: 'pipette', label: tr('Color', 'Szín'), title: tr('Pick a color from the screen', 'Szín felvétele a képernyőről'), run: pickColor });
    t.push({ icon: 'qr', label: tr('QR code', 'QR-kód'), on: !!box.qr, title: tr('QR code from the clipboard, to open a link on your phone', 'QR-kód a vágólapról, hogy telefonon megnyisd'), run: () => (box.qr ? (box.qr = null) : showQR()) });
    if (box.os === 'windows') t.push({ icon: 'mirror', label: tr('Mirror', 'Tükör'), on: !!box.mirror, title: tr('Quick look in the camera before a call', 'Gyors pillantás a kamerába hívás előtt'), run: toggleMirror });
    t.push({ icon: 'translate', label: tr('Translate', 'Fordítás'), title: tr('Translate the clipboard with Claude', 'A vágólap lefordítása Claude-dal'), run: translateClipboard });
    if (t.length % 3) t.push({ icon: 'sparkles', label: tr('Ask clip', 'Vágólap'), title: tr('Ask Claude about the clipboard', 'Kérdezd Claude-ot a vágólapról'), run: askClipboard });
    return t;
  });
  const srcObject = (node: HTMLVideoElement, s: MediaStream) => { node.srcObject = s; };
</script>

<div class="tools">
  <div class="bar">
    <Icon name="command" size={14} color="var(--tint)" stroke={2.4} />
    <input bind:this={input} bind:value={box.query} oninput={queryChanged} onkeydown={onKey} spellcheck="false"
      placeholder={tr('Calculate, convert, remind, open an app, ask…', 'Számolj, válts át, emlékeztess, nyiss appot, kérdezz…')} />
    {#if box.query}
      <button class="icon-btn" onclick={() => { box.query = ''; queryChanged(); input.focus(); }}><Icon name="x" size={13} /></button>
    {:else}<span class="tiny faint">Ctrl+Alt+K</span>{/if}
  </div>

  {#if box.query}
    <div class="results" bind:this={list} in:blurScale={{ y: 8, blur: 4, scale: 0.99, duration: 200 }}>
      {#each found as r, i (r.id)}
        <button class="res" class:sel={i === box.selected} onmousemove={() => (box.selected = i)} onclick={() => { r.run(); input?.focus(); }}>
          <Icon name={r.icon} size={16} color="var(--tint)" />
          <b class="ellipsis">{r.title}</b>
          <span class="sub ellipsis">{r.subtitle}</span>
          {#if i === box.selected && r.hint}<span class="faint">{r.hint}</span>{/if}
        </button>
      {/each}
    </div>
  {:else}
    <div class="grid" in:blurScale={{ blur: 4, scale: 0.99, duration: 200 }}>
      <div class="col" style="gap:8px;min-height:0">
        <div class="tiles">
          {#each tiles as t (t.icon)}
            <button class="tile" class:on={t.on} title={t.title} onclick={t.run}><Icon name={t.icon} size={18} /><span class="ellipsis">{t.label}</span></button>
          {/each}
        </div>
        {#if box.awake}
          <div class="seg" in:blurScale={{ duration: 200 }}>
            {#each [30, 60, 120, 0] as m}<button onclick={() => setAwake(true, m)}>{m ? (m < 60 ? `${m}m` : `${m / 60}h`) : '∞'}</button>{/each}
          </div>
        {/if}
        <div class="water">
          <Icon name="water" size={13} color="#66d9e8" fill />
          <div class="track"><div style="width:{Math.min(100, (box.water.count / Math.max(1, settings.waterGoal)) * 100)}%"></div></div>
          <b class="small">{box.water.count}/{settings.waterGoal}</b>
          <button title={tr('One less', 'Eggyel kevesebb')} onclick={() => drink(-1)}><Icon name="minus" size={12} /></button>
          <button title={tr('I drank a glass', 'Ittam egy pohárral')} onclick={() => drink(1)}><Icon name="plus" size={13} /></button>
        </div>
        {#if box.colors.length}
          <div class="row" style="gap:6px;padding:0 4px">
            {#each box.colors as c (c)}<button class="dot" style="background:{c}" title={c} aria-label={c} onclick={() => copy(c)}></button>{/each}
          </div>
        {/if}
      </div>

      {#if box.qr}
        <div class="card" in:blurScale>
          <div class="card-title"><Icon name="qr" size={12} /> {tr('Scan with your phone', 'Olvasd be a telefonoddal')}</div>
          <img class="qr" src={qrSvg} alt="QR" />
          <div class="tiny muted ellipsis">{box.qr}</div>
          <button class="chip" style="align-self:center" onclick={() => (box.qr = null)}>{tr('Close', 'Bezárás')}</button>
        </div>
      {:else if box.mirror}
        <!-- svelte-ignore a11y_media_has_caption -->
        <video class="mirror" autoplay playsinline muted use:srcObject={box.mirror}></video>
      {:else}
        <div class="col" style="gap:8px;min-height:0">
          <div class="card grow">
            <div class="card-title"><Icon name="bell" size={12} /> {tr('Reminders', 'Emlékeztetők')}</div>
            <div class="scroll">
              {#each box.reminders as r (r.id)}
                <div class="rem" animate:flip={{ duration: 250 }} in:blurScale={{ y: -6 }} out:blurScale={{ duration: 140 }}>
                  <b class="small" style="color:var(--tint)">{when(r.at)}</b><span class="grow ellipsis">{r.text}</span>
                  <button title={tr('Remove', 'Törlés')} onclick={() => removeReminder(r.id)}><Icon name="x" size={11} /></button>
                </div>
              {:else}
                <div class="small faint">{tr('Type above: “call mom in 20 min” or “18:30 dinner”', 'Írd be fent: „hívni anyát 20 perc múlva” vagy „18:30 vacsora”')}</div>
              {/each}
            </div>
          </div>
          <div class="card grow">
            <div class="card-title"><Icon name="note" size={12} /> {tr('Notes', 'Jegyzet')}<span class="grow"></span>
              {#if box.notes}
                <button title={tr('Tidy up with Claude', 'Rendezd Claude-dal')} onclick={tidyNotes}><Icon name="sparkles" size={12} /></button>
                <button title={tr('Copy', 'Másolás')} onclick={() => copy(box.notes)}><Icon name="copy" size={12} /></button>
              {/if}
            </div>
            <textarea bind:value={box.notes} placeholder={tr('Jot something down…', 'Írj fel valamit…')}></textarea>
          </div>
        </div>
      {/if}

      <div class="card">
        <div class="card-title"><Icon name="globe" size={12} /> {tr('World clock', 'Világóra')}</div>
        <div class="scroll">
          {#each box.zones as z (z)}
            {@const t = zoneTime(z, ui.now)}
            <div class="zone" animate:flip={{ duration: 250 }}>
              <div class="grow"><div class="ellipsis small"><b>{city(z)}</b></div><div class="tiny faint">{t.diff}</div></div>
              <b>{t.time}</b>
              <button class="rm" title={tr('Remove', 'Eltávolítás')} onclick={() => (box.zones = box.zones.filter((x) => x !== z))}><Icon name="x" size={10} /></button>
            </div>
          {/each}
        </div>
        <select value="" onchange={(e) => { const v = e.currentTarget.value; if (v) box.zones.push(v); e.currentTarget.value = ''; }}>
          <option value="">{tr('Add a city…', 'Város hozzáadása…')}</option>
          {#each ZONES.filter((z) => !box.zones.includes(z)) as z}<option value={z}>{city(z)}</option>{/each}
        </select>
      </div>
    </div>
  {/if}
</div>

<style>
  .tools { height: 100%; display: flex; flex-direction: column; gap: 10px; }
  .bar { display: flex; align-items: center; gap: 9px; height: 38px; padding: 0 12px; border-radius: 13px; background: rgba(255,255,255,.09); flex: none; }
  .bar:focus-within { box-shadow: 0 0 0 1px color-mix(in srgb, var(--tint) 50%, transparent); }
  .bar input { flex: 1; background: none; border: 0; padding: 0; font-size: 13.5px; font-weight: 550; }
  .results { flex: 1; min-height: 0; overflow-y: auto; display: flex; flex-direction: column; gap: 3px; }
  .res { display: flex; align-items: center; gap: 10px; height: 34px; padding: 0 11px; border-radius: 10px; text-align: left; flex: none; }
  .res.sel { background: rgba(255,255,255,.14); }
  .res b { font-size: 13px; max-width: 60%; }
  .res .sub { flex: 1; font-size: 11px; color: rgba(255,255,255,.5); }
  .res:active:not(:disabled) { transform: scale(.985); }
  .grid { flex: 1; min-height: 0; display: grid; grid-template-columns: 206px 1fr 168px; gap: 10px; }
  .tiles { display: grid; grid-template-columns: repeat(3, 1fr); gap: 7px; }
  .tile { height: 56px; border-radius: 13px; background: rgba(255,255,255,.06); display: flex; flex-direction: column; align-items: center; justify-content: center;
    gap: 5px; font-size: 10px; font-weight: 600; min-width: 0; padding: 0 3px; }
  .tile span { max-width: 100%; }
  .tile:hover { background: rgba(255,255,255,.13); transform: scale(1.03); }
  .tile.on { color: color-mix(in srgb, var(--tint) 60%, white); background: color-mix(in srgb, var(--tint) 24%, transparent); }
  .seg button { flex: 1; }
  .water { display: flex; align-items: center; gap: 7px; height: 32px; padding: 0 10px; border-radius: 11px; background: rgba(255,255,255,.06); }
  .water button { display: grid; place-items: center; opacity: .8; }
  .track { flex: 1; height: 5px; border-radius: 9px; background: rgba(255,255,255,.12); overflow: hidden; }
  .track div { height: 100%; border-radius: 9px; background: #66d9e8; transition: width .35s cubic-bezier(.34,1.3,.64,1); }
  .dot { width: 17px; height: 17px; border-radius: 50%; border: 1px solid rgba(255,255,255,.3); }
  .scroll { flex: 1; min-height: 0; overflow-y: auto; display: flex; flex-direction: column; gap: 7px; }
  .rem { display: flex; align-items: center; gap: 7px; font-size: 11.5px; }
  .rem button, .zone button { opacity: 0; display: grid; }
  .rem:hover button, .zone:hover button { opacity: .7; }
  .zone { display: flex; align-items: center; gap: 5px; }
  .card.grow { flex: 1 1 0; }
  .card textarea { flex: 1; min-height: 0; resize: none; background: none; border: 0; padding: 0; font-size: 11.5px; line-height: 1.45; user-select: text; }
  .card select { padding: 4px 6px; font-size: 10.5px; }
  .card-title button { display: grid; }
  .qr { flex: 1; min-height: 0; margin: 0 auto; border-radius: 10px; background: #fff; object-fit: contain; }
  .mirror { width: 100%; height: 100%; min-height: 0; object-fit: cover; border-radius: 14px; transform: scaleX(-1); background: #111; }
</style>
