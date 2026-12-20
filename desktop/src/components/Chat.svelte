<script lang="ts">
  import Mascot from './Mascot.svelte';
  import Icon from './Icon.svelte';
  import { blurScale } from '../lib/motion';
  import { tr } from '../lib/i18n.svelte';
  import { chat, send, stop, clearChat, TOOL_INFO } from '../lib/claude.svelte';
  import { settings, tint, ui, type Mood } from '../lib/store.svelte';

  let { mood }: { mood: Mood } = $props();
  let draft = $state('');
  let list: HTMLDivElement | undefined = $state();
  let input: HTMLTextAreaElement | undefined = $state();

  $effect(() => {
    chat.view.length; chat.view.at(-1)?.text;
    queueMicrotask(() => list && (list.scrollTop = list.scrollHeight));
  });
  $effect(() => { if (ui.tab === 'claude') setTimeout(() => input?.focus(), 50); });

  const chips = $derived([
    ...(ui.media ? [tr('What is this song about?', 'Miről szól ez a dal?')] : []),
    tr('Start a 25 min focus timer', 'Indíts 25 perces fókuszt'),
    tr("What's on my task list?", 'Mi van a teendőim között?'),
    tr("How's the weather?", 'Milyen az idő?'),
    tr('Tell me a joke', 'Mondj egy viccet'),
  ]);

  function submit() {
    const t = draft;
    draft = '';
    send(t);
  }
  function onKey(e: KeyboardEvent) {
    if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); submit(); }
  }
</script>

<div class="chat">
  <div class="list" bind:this={list}>
    {#if !chat.view.length}
      <div class="hello row">
        <Mascot {mood} color={tint()} shape={settings.shape} eyes={settings.eyes} accessory={settings.accessory} size={56} />
        <div class="col" style="gap:4px">
          <b>{tr(`Hi! I'm ${settings.name}, with Claude in my head.`, `Szia! ${settings.name} vagyok, Claude-dal a fejemben.`)}</b>
          <div class="muted small">{tr('I can control music, set timers, manage tasks, check the weather – or look at files you drop here.', 'Zenét vezérlek, időzítek, feladatokat kezelek, időjárást nézek – vagy megnézem a fájlokat, amiket ide húzol.')}</div>
          {#if chat.auth === 'none'}
            <div class="warn small">{tr('Not set up yet: add an API key in Settings → Claude, or run “ant auth login”.', 'Még nincs beállítva: adj meg API kulcsot a Beállítások → Claude részben, vagy futtasd: „ant auth login”.')}</div>
          {/if}
        </div>
      </div>
      <div class="chips row">
        {#each chips as c}<button class="chip" onclick={() => send(c)}>{c}</button>{/each}
      </div>
    {/if}
    {#each chat.view as msg (msg.id)}
      <div class="msg {msg.role}" class:error={msg.error} in:blurScale={{ y: 10, blur: 6, scale: 0.96, duration: 320 }}>
        {#if msg.attachments?.length}<div class="tiny faint row" style="gap:4px"><Icon name="attach" size={10} /> {msg.attachments.join(', ')}</div>{/if}
        {#if msg.tools?.length}<div class="tools">{#each msg.tools as t}{@const info = TOOL_INFO[t]}<span in:blurScale={{ scale: 0.7 }}><Icon name={info?.icon ?? 'sparkles'} size={10} /> {info ? tr(info.en, info.hu) : t}</span>{/each}</div>{/if}
        {#if msg.text}<div class="text">{msg.text}</div>{:else if msg.role === 'assistant' && chat.busy}<div class="typing"><i></i><i></i><i></i></div>{/if}
      </div>
    {/each}
  </div>

  {#if chat.error}<div class="warn small">{chat.error}</div>{/if}
  {#if chat.pending.length}
    <div class="row pending">
      {#each chat.pending as f, i}
        <span class="chip" in:blurScale={{ scale: 0.8 }}><Icon name="attach" size={11} /> {f.name} <button onclick={() => chat.pending.splice(i, 1)}><Icon name="x" size={11} /></button></span>
      {/each}
    </div>
  {/if}

  <div class="composer row">
    <textarea bind:this={input} bind:value={draft} onkeydown={onKey} rows="1"
      placeholder={tr('Ask anything… (drop files here to attach)', 'Kérdezz bármit… (húzz ide fájlt a csatoláshoz)')}></textarea>
    {#if chat.busy}
      <button class="send stop" title={tr('Stop', 'Leállítás')} onclick={stop} in:blurScale={{ scale: 0.5 }}><Icon name="stop" size={11} fill /></button>
    {:else}
      {#if chat.view.length}<button class="icon-btn" title={tr('New chat', 'Új beszélgetés')} onclick={clearChat}><Icon name="newChat" size={15} /></button>{/if}
      <button class="send" style="background:{tint()}" disabled={!draft.trim() && !chat.pending.length} onclick={submit} in:blurScale={{ scale: 0.5 }}><Icon name="send" size={15} stroke={2.6} /></button>
    {/if}
  </div>
</div>

<style>
  .chat { display: flex; flex-direction: column; height: 100%; gap: 6px; }
  .list { flex: 1; overflow-y: auto; display: flex; flex-direction: column; gap: 8px; padding-right: 4px; }
  .hello { gap: 14px; padding: 10px; background: rgba(255,255,255,.05); border-radius: 14px; }
  .chips { flex-wrap: wrap; gap: 6px; }
  .chips .chip { animation: chipIn .4s cubic-bezier(.34,1.56,.64,1) both; }
  .chips .chip:nth-child(2) { animation-delay: .04s; } .chips .chip:nth-child(3) { animation-delay: .08s; }
  .chips .chip:nth-child(4) { animation-delay: .12s; } .chips .chip:nth-child(5) { animation-delay: .16s; }
  @keyframes chipIn { from { opacity: 0; transform: translateY(6px) scale(.9); filter: blur(4px); } to { opacity: 1; transform: none; filter: none; } }
  .msg { max-width: 82%; padding: 7px 11px; border-radius: 14px; font-size: 12px; line-height: 1.45; user-select: text; }
  .msg.user { align-self: flex-end; background: color-mix(in srgb, var(--tint) 55%, #222); border-bottom-right-radius: 4px; }
  .msg.assistant { align-self: flex-start; background: rgba(255,255,255,.08); border-bottom-left-radius: 4px; }
  .msg.error { outline: 1px solid rgba(255,100,100,.5); }
  .text { white-space: pre-wrap; }
  .tools { display: flex; gap: 4px; flex-wrap: wrap; margin-bottom: 3px; }
  .tools span { display: inline-flex; align-items: center; gap: 3px; font-size: 9.5px; padding: 1px 6px; border-radius: 6px; background: rgba(255,255,255,.1); color: rgba(255,255,255,.7); }
  .typing { display: flex; gap: 3px; padding: 3px 0; }
  .typing i { width: 5px; height: 5px; border-radius: 50%; background: #fff; animation: blink 1s infinite; }
  .typing i:nth-child(2) { animation-delay: .15s; }
  .typing i:nth-child(3) { animation-delay: .3s; }
  @keyframes blink { 0%, 100% { opacity: .2; } 50% { opacity: 1; } }
  .warn { color: #ffb86b; }
  .pending { flex-wrap: wrap; gap: 4px; }
  .composer { gap: 6px; background: rgba(255,255,255,.07); border-radius: 16px; padding: 5px 6px 5px 12px; transition: background .2s, box-shadow .2s; }
  .composer:focus-within { background: rgba(255,255,255,.1); box-shadow: 0 0 0 1px color-mix(in srgb, var(--tint) 50%, transparent); }
  textarea { flex: 1; resize: none; background: none; border: 0; padding: 4px 0; max-height: 60px; }
  .send { width: 28px; height: 28px; border-radius: 50%; color: #fff; display: grid; place-items: center; flex: none; }
  .send.stop { background: rgba(255,255,255,.2); }
  .send:disabled { opacity: .35; cursor: default; }
</style>
