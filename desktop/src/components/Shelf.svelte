<script lang="ts">
  import { invoke } from '@tauri-apps/api/core';
  import { flip } from 'svelte/animate';
  import Icon, { type IconName } from './Icon.svelte';
  import { blurScale } from '../lib/motion';
  import { tr } from '../lib/i18n.svelte';
  import { attachPath, send } from '../lib/claude.svelte';
  import { shelf, clips, settings, ui, addTask, copyText, say } from '../lib/store.svelte';

  const sorted = $derived([...clips].sort((a, b) => Number(b.pinned) - Number(a.pinned) || b.at - a.at));
  const icon = (name: string): { name: IconName; color: string } => {
    const ext = name.split('.').pop()?.toLowerCase() ?? '';
    if (['png', 'jpg', 'jpeg', 'gif', 'webp', 'heic', 'bmp', 'svg'].includes(ext)) return { name: 'fileImage', color: '#74c0fc' };
    if (ext === 'pdf') return { name: 'fileText', color: '#ff6b6b' };
    if (['mp3', 'wav', 'flac', 'm4a', 'ogg'].includes(ext)) return { name: 'fileAudio', color: '#f783ac' };
    if (['mp4', 'mov', 'mkv', 'webm'].includes(ext)) return { name: 'fileVideo', color: '#b197fc' };
    if (['zip', 'rar', '7z', 'tar', 'gz'].includes(ext)) return { name: 'fileArchive', color: '#ffd43b' };
    if (['txt', 'md', 'doc', 'docx', 'rtf'].includes(ext)) return { name: 'fileText', color: '#dee2e6' };
    if (!name.includes('.')) return { name: 'folder', color: '#4dabf7' };
    return { name: 'file', color: '#adb5bd' };
  };
  const fmtSize = (b: number) => (b > 1e6 ? `${(b / 1e6).toFixed(1)} MB` : b > 1e3 ? `${Math.round(b / 1e3)} KB` : b ? `${b} B` : '');
  async function ask(path: string) {
    await attachPath(path);
    ui.tab = 'claude';
  }
  function remove(path: string) {
    const i = shelf.findIndex((f) => f.path === path);
    if (i >= 0) shelf.splice(i, 1);
  }
  function copy(text: string) {
    copyText(text);
    say(tr('Copied!', 'Kimásolva!'), 1.2);
  }
</script>

<div class="shelf">
  <div class="card files">
    <div class="card-title"><Icon name="inbox" size={12} /> {tr('Shelf', 'Polc')} <span class="faint">· {shelf.length}</span>
      <div class="grow"></div>
      {#if shelf.length}<button class="tiny muted" onclick={() => shelf.splice(0)}>{tr('Clear', 'Ürítés')}</button>{/if}
    </div>
    {#if !shelf.length}
      <div class="empty muted small">
        <div class="drop-hint"><Icon name="inbox" size={26} /></div>
        {tr('Drop files on the island – they wait here so you can open them, find them or show them to Claude.',
            'Húzz fájlokat a szigetre – itt várnak, hogy megnyisd, megkeresd vagy megmutasd őket Claude-nak.')}
      </div>
    {:else}
      <div class="grid">
        {#each shelf as f (f.path)}
          {@const ic = icon(f.name)}
          <div class="file" title={f.path} animate:flip={{ duration: 300 }} in:blurScale={{ scale: 0.7, blur: 8 }} out:blurScale={{ scale: 0.7, duration: 180 }}>
            <button class="big-icon" style="color:{ic.color}" ondblclick={() => invoke('open_path', { path: f.path })}><Icon name={ic.name} size={30} stroke={1.6} /></button>
            <div class="name ellipsis">{f.name}</div>
            <div class="tiny faint">{fmtSize(f.size)}</div>
            <div class="actions row">
              <button title={tr('Open', 'Megnyitás')} onclick={() => invoke('open_path', { path: f.path })}><Icon name="open" size={12} /></button>
              <button title={tr('Show in folder', 'Mutasd a mappában')} onclick={() => invoke('reveal_path', { path: f.path })}><Icon name="reveal" size={12} /></button>
              <button title={tr('Ask Claude', 'Kérdezd Claude-ot')} onclick={() => ask(f.path)}><Icon name="sparkles" size={12} /></button>
              <button title={tr('Remove', 'Eltávolítás')} onclick={() => remove(f.path)}><Icon name="x" size={12} /></button>
            </div>
          </div>
        {/each}
      </div>
    {/if}
  </div>

  <div class="card clips">
    <div class="card-title"><Icon name="clipboard" size={12} /> {tr('Clipboard', 'Vágólap')}</div>
    {#if !settings.clipboardHistory}
      <div class="muted small">{tr('Clipboard history is off (Settings → General).', 'A vágólap-előzmény ki van kapcsolva (Beállítások → Általános).')}</div>
    {:else if !sorted.length}
      <div class="muted small">{tr('Copy some text (Ctrl+C) and it shows up here.', 'Másolj szöveget (Ctrl+C), és itt megjelenik.')}</div>
    {/if}
    <div class="clip-list">
      {#each sorted as c (c.id)}
        <div class="clip" class:pinned={c.pinned} animate:flip={{ duration: 300 }} in:blurScale={{ y: -6, blur: 6 }} out:blurScale={{ duration: 150 }}>
          <button class="clip-text" onclick={() => copy(c.text)} title={tr('Click to copy', 'Kattints a másoláshoz')}>{c.text.slice(0, 160)}</button>
          <div class="clip-actions">
            <button title={c.pinned ? tr('Unpin', 'Levétel') : tr('Pin', 'Rögzítés')} onclick={() => (c.pinned = !c.pinned)}><Icon name={c.pinned ? 'unpin' : 'pin'} size={11} /></button>
            <button title={tr('Make it a task', 'Legyen feladat')} onclick={() => { addTask(c.text.slice(0, 200)); say(tr('Added to tasks', 'Feladatok közé téve'), 1.5); }}><Icon name="tasks" size={11} /></button>
            <button title={tr('Ask Claude', 'Kérdezd Claude-ot')} onclick={() => { ui.tab = 'claude'; send(tr(`Help me with this:\n\n${c.text}`, `Segíts ezzel:\n\n${c.text}`)); }}><Icon name="sparkles" size={11} /></button>
            <button title={tr('Remove', 'Eltávolítás')} onclick={() => clips.splice(clips.indexOf(c), 1)}><Icon name="x" size={11} /></button>
          </div>
        </div>
      {/each}
    </div>
  </div>
</div>

<style>
  .shelf { display: grid; grid-template-columns: 1fr 260px; gap: 10px; height: 100%; }
  .files { overflow-y: auto; }
  .empty { flex: 1; display: flex; flex-direction: column; align-items: center; justify-content: center; text-align: center; gap: 8px; padding: 0 40px; }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(92px, 1fr)); gap: 8px; }
  .file { background: rgba(255,255,255,.05); border-radius: 10px; padding: 8px 6px; display: flex; flex-direction: column; align-items: center; gap: 2px; }
  .big-icon { display: grid; place-items: center; width: 46px; height: 46px; border-radius: 12px; background: rgba(255,255,255,.06); }
  .drop-hint { width: 56px; height: 56px; border-radius: 18px; display: grid; place-items: center; background: rgba(255,255,255,.07);
    border: 1.5px dashed rgba(255,255,255,.25); color: rgba(255,255,255,.6); }
  .clip-actions button, .actions button { display: grid; place-items: center; }
  .clip-pin { position: absolute; right: 6px; bottom: 5px; opacity: .6; }
  .name { font-size: 10.5px; font-weight: 600; max-width: 100%; }
  .actions { gap: 2px; opacity: 0; transition: opacity .15s; }
  .file:hover .actions { opacity: 1; }
  .actions button { font-size: 11px; padding: 2px 4px; border-radius: 5px; }
  .actions button:hover { background: rgba(255,255,255,.15); }
  .clip-list { overflow-y: auto; display: flex; flex-direction: column; gap: 5px; }
  .clip { background: rgba(255,255,255,.05); border-radius: 9px; padding: 6px 8px; position: relative; }
  .clip.pinned { outline: 1px solid color-mix(in srgb, var(--tint) 60%, transparent); }
  .clip-text { text-align: left; font-size: 10.5px; color: rgba(255,255,255,.85); display: -webkit-box; -webkit-line-clamp: 2; line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; word-break: break-word; }
  .clip-actions { position: absolute; right: 4px; top: 3px; display: none; gap: 1px; background: #222; border-radius: 6px; padding: 1px; }
  .clip:hover .clip-actions { display: flex; }
  .clip-actions button { font-size: 10px; padding: 2px 4px; }
</style>
