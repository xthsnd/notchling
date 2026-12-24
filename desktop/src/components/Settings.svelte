<script lang="ts">
  import { invoke } from '@tauri-apps/api/core';
  import { enable, disable, isEnabled } from '@tauri-apps/plugin-autostart';
  import { onMount } from 'svelte';
  import Mascot from './Mascot.svelte';
  import Icon, { type IconName } from './Icon.svelte';
  import { blurScale, detectLowEnd } from '../lib/motion';
  const lowEnd = detectLowEnd();
  import { loc, setLang, tr } from '../lib/i18n.svelte';
  import { chat, refreshAuth } from '../lib/claude.svelte';
  import { loadLyrics } from '../lib/lyrics.svelte';
  import { refreshWeather } from '../lib/weather.svelte';
  import {
    settings, ui, tint, level, levelProgress, pet, ACCESSORIES, COLOR_PRESETS, MODELS,
    type Mood, type Shape, type Eyes, type Visualizer, type Personality, type ReplyLength,
  } from '../lib/store.svelte';

  let { mood }: { mood: Mood } = $props();
  let section = $state(0);
  let keyDraft = $state('');
  let keyMsg = $state('');
  let city = $state(settings.weatherCity);
  let autostart = $state(false);

  onMount(async () => {
    try { autostart = await isEnabled(); } catch { /* unsupported */ }
    refreshAuth();
  });

  const sections = $derived<[IconName, string][]>([
    ['smile', settings.name], ['sparkles', 'Claude'], ['music', tr('Music', 'Zene')], ['settings', tr('General', 'Általános')],
  ]);
  const shapes: [Shape, string, string][] = [['blob', 'Blob', 'Paca'], ['round', 'Round', 'Kerek'], ['boxy', 'Boxy', 'Kockás']];
  const eyeStyles: [Eyes, string, string][] = [['classic', 'Classic', 'Klasszikus'], ['cute', 'Cute', 'Cuki'], ['dot', 'Dot', 'Pötty']];
  const vizStyles: [Visualizer, string, string][] = [['bars', 'Bars', 'Oszlop'], ['wave', 'Wave', 'Hullám'], ['dots', 'Dots', 'Pötty']];
  const personalities: [Personality, string, string][] = [
    ['chill', 'Chill', 'Laza'], ['hype', 'Hype', 'Pörgős'], ['sarcastic', 'Sarcastic', 'Szarkasztikus'],
    ['pro', 'Pro', 'Profi'], ['poet', 'Poet', 'Költő'], ['pirate', 'Pirate', 'Kalóz'],
  ];
  const lengths: [ReplyLength, string, string][] = [['short', 'Short', 'Rövid'], ['normal', 'Normal', 'Közepes'], ['detailed', 'Detailed', 'Részletes']];

  async function saveKey() {
    const k = keyDraft.trim();
    if (!k) return;
    try {
      await invoke('secret_set', { value: k });
      keyDraft = '';
      keyMsg = tr('Saved to the system keychain.', 'Elmentve a rendszer kulcstárába.');
    } catch (e) { keyMsg = String(e); }
    refreshAuth();
  }
  async function removeKey() {
    await invoke('secret_delete').catch(() => {});
    keyMsg = tr('Removed.', 'Törölve.');
    refreshAuth();
  }
  async function toggleAutostart() {
    try { autostart ? await disable() : await enable(); autostart = await isEnabled(); } catch { /* ignore */ }
  }
  const authLabel = $derived(
    chat.auth === 'key' ? tr('API key', 'API kulcs')
    : chat.auth === 'ant' ? tr('Signed in with ant', 'ant bejelentkezés')
    : chat.auth === 'none' ? tr('Not set up', 'Nincs beállítva') : '…',
  );
</script>

<div class="settings">
  <nav>
    {#each sections as [icon, label], i}
      <button class:on={section === i} onclick={() => (section = i)}>
        {#if section === i}<span class="nav-pill" in:blurScale={{ scale: 0.9, duration: 220 }}></span>{/if}
        <Icon name={icon} size={14} /> <span class="ellipsis">{label}</span>
      </button>
    {/each}
    <div class="grow"></div>
    <div class="tiny faint" style="padding-left:10px">Notchling 4.0</div>
  </nav>

  <div class="content">
    {#key section}<div in:blurScale={{ y: 8, blur: 6, scale: 0.99, duration: 260 }}>
    {#if section === 0}
      <div class="row" style="align-items:flex-start;gap:18px">
        <div class="col" style="align-items:center;width:100px">
          <Mascot {mood} color={tint()} shape={settings.shape} eyes={settings.eyes} accessory={settings.accessory} size={72} headphones={!!ui.media?.playing} onclick={pet} />
          <b class="small">Lvl {level()}</b>
          <div class="xp"><div style="width:{levelProgress() * 100}%;background:{tint()}"></div></div>
          <div class="tiny muted">{settings.xp} XP · {settings.pets} {tr('pets', 'simi')}</div>
        </div>
        <div class="col grow" style="gap:9px">
          <label class="line"><span>{tr('Name', 'Név')}</span><input bind:value={settings.name} maxlength="20" style="width:160px" /></label>
          <label class="line"><span>{tr('Color from album art', 'Szín a borítóból')}</span><input type="checkbox" class="toggle" bind:checked={settings.colorFromAlbum} /></label>
          <div class="row swatches">
            {#each COLOR_PRESETS as c}
              <button class="swatch" class:on={!settings.colorFromAlbum && settings.color === c} style="background:{c}"
                onclick={() => { settings.color = c; settings.colorFromAlbum = false; }} aria-label={c}></button>
            {/each}
            <input type="color" value={settings.color} oninput={(e) => { settings.color = (e.target as HTMLInputElement).value; settings.colorFromAlbum = false; }} title={tr('Custom color', 'Saját szín')} />
          </div>
          <div class="line"><span>{tr('Body', 'Test')}</span>
            <div class="seg">{#each shapes as [v, en, hu]}<button class:on={settings.shape === v} onclick={() => (settings.shape = v)}>{tr(en, hu)}</button>{/each}</div>
          </div>
          <div class="line"><span>{tr('Eyes', 'Szem')}</span>
            <div class="seg">{#each eyeStyles as [v, en, hu]}<button class:on={settings.eyes === v} onclick={() => (settings.eyes = v)}>{tr(en, hu)}</button>{/each}</div>
          </div>
          <label class="line"><span>{tr('Accessory', 'Kiegészítő')}</span>
            <select bind:value={settings.accessory} style="width:180px">
              {#each ACCESSORIES as a}
                <option value={a.id} disabled={level() < a.level}>{level() >= a.level ? tr(a.en, a.hu) : `${tr(a.en, a.hu)} — ${tr('unlocks at level', 'feloldás:')} ${a.level}`}</option>
              {/each}
            </select>
          </label>
          <div class="tiny faint">{tr('Earn XP by petting, chatting, finishing timers and tasks.', 'XP jár simiért, chatért, befejezett időzítőkért és feladatokért.')}</div>
        </div>
      </div>
    {:else if section === 1}
      <div class="col" style="gap:9px">
        <div class="line"><span>{tr('Access', 'Hozzáférés')}</span>
          <b class="small status" class:ok={chat.auth === 'key' || chat.auth === 'ant'}>{#if chat.auth === 'key' || chat.auth === 'ant'}<Icon name="done" size={12} />{/if}{authLabel}</b></div>
        <div class="row">
          <input class="grow" type="password" bind:value={keyDraft} placeholder={tr('API key (sk-ant-…)', 'API kulcs (sk-ant-…)')} />
          <button class="chip" onclick={saveKey} disabled={!keyDraft.trim()}>{tr('Save', 'Mentés')}</button>
          <button class="chip" onclick={removeKey}>{tr('Remove', 'Törlés')}</button>
        </div>
        {#if keyMsg}<div class="tiny muted">{keyMsg}</div>{/if}
        <div class="tiny faint">{tr('No key? Install the ant CLI and run “ant auth login” once (Claude Console account). Keys are stored in the system keychain; usage is billed to your Claude Console account.',
          'Nincs kulcsod? Telepítsd az ant parancssort, és futtasd egyszer: „ant auth login” (Claude Console fiók). A kulcs a rendszer kulcstárába kerül; a használatot a Claude Console fiókod fizeti.')}</div>
        <label class="line"><span>{tr('Model', 'Modell')}</span>
          <select bind:value={settings.model} style="width:200px">{#each MODELS as m}<option value={m.id}>{m.label}</option>{/each}</select>
        </label>
        <label class="line"><span>{tr('Personality', 'Személyiség')}</span>
          <select bind:value={settings.personality} style="width:200px">{#each personalities as [v, en, hu]}<option value={v}>{tr(en, hu)}</option>{/each}</select>
        </label>
        <div class="line"><span>{tr('Reply length', 'Válaszhossz')}</span>
          <div class="seg">{#each lengths as [v, en, hu]}<button class:on={settings.replyLength === v} onclick={() => (settings.replyLength = v)}>{tr(en, hu)}</button>{/each}</div>
        </div>
        <span class="small muted">{tr('Custom instructions', 'Egyéni utasítások')}</span>
        <textarea rows="2" bind:value={settings.customInstructions} placeholder={tr('e.g. Call me Captain. I like jazz.', 'pl. Szólíts Kapitánynak. Szeretem a jazzt.')}></textarea>
      </div>
    {:else if section === 2}
      <div class="col" style="gap:9px">
        <label class="line"><span>{tr('Lyrics (LRCLIB)', 'Dalszöveg (LRCLIB)')}</span>
          <input type="checkbox" class="toggle" bind:checked={settings.lyricsEnabled} onchange={() => loadLyrics(ui.media, settings.lyricsEnabled)} /></label>
        <label class="line"><span>{tr('Live lyrics in the island', 'Élő dalszöveg a szigeten')}</span><input type="checkbox" class="toggle" bind:checked={settings.liveLyrics} /></label>
        <div class="line"><span>{tr('Visualizer', 'Vizualizáló')}</span>
          <div class="seg">{#each vizStyles as [v, en, hu]}<button class:on={settings.visualizer === v} onclick={() => (settings.visualizer = v)}>{tr(en, hu)}</button>{/each}</div>
        </div>
        <label class="line"><span>{tr('Pop-up on new song', 'Felugró ablak új dalnál')}</span><input type="checkbox" class="toggle" bind:checked={settings.peekOnTrack} /></label>
        <label class="line"><span>{tr(`${settings.name} comments on songs`, `${settings.name} kommentálja a dalokat`)}</span><input type="checkbox" class="toggle" bind:checked={settings.reactions} /></label>
        <div class="tiny faint">{tr('Works with any player that shows up in the system media controls: Spotify, browsers, VLC, and more.',
          'Bármilyen lejátszóval működik, ami megjelenik a rendszer médiavezérlőjében: Spotify, böngészők, VLC és mások.')}</div>
      </div>
    {:else}
      <div class="col" style="gap:9px">
        <div class="line"><span>{tr('Language', 'Nyelv')}</span>
          <div class="seg"><button class:on={loc.lang === 'en'} onclick={() => setLang('en')}>English</button><button class:on={loc.lang === 'hu'} onclick={() => setLang('hu')}>Magyar</button></div>
        </div>
        <div class="line"><span>{tr('Weather city', 'Időjárás városa')}</span>
          <div class="row">
            <input bind:value={city} placeholder={tr('e.g. London', 'pl. Budapest')} style="width:130px"
              onkeydown={(e) => { if (e.key === 'Enter') { settings.weatherCity = city.trim(); refreshWeather(settings.weatherCity, settings.tempUnit, true); } }}
              onblur={() => { if (city.trim() !== settings.weatherCity) { settings.weatherCity = city.trim(); refreshWeather(settings.weatherCity, settings.tempUnit, true); } }} />
            <div class="seg">
              <button class:on={settings.tempUnit === 'c'} onclick={() => { settings.tempUnit = 'c'; refreshWeather(settings.weatherCity, 'c', true); }}>°C</button>
              <button class:on={settings.tempUnit === 'f'} onclick={() => { settings.tempUnit = 'f'; refreshWeather(settings.weatherCity, 'f', true); }}>°F</button>
            </div>
          </div>
        </div>
        <label class="line"><span>{tr('Open on hover after', 'Megnyitás hover után')}</span>
          <div class="row"><input type="range" min="0" max="1" step="0.05" bind:value={settings.hoverDelay} style="width:120px;padding:0" /><span class="tiny" style="width:30px">{settings.hoverDelay.toFixed(2)}s</span></div>
        </label>
        <label class="line"><span>{tr('Break reminder', 'Szünet-emlékeztető')}</span>
          <select bind:value={settings.breakMinutes} style="width:110px">
            <option value={0}>{tr('Off', 'Ki')}</option><option value={30}>30 min</option><option value={45}>45 min</option><option value={60}>60 min</option><option value={90}>90 min</option>
          </select>
        </label>
        <div class="line"><span>{tr('Water reminder', 'Vízivás-emlékeztető')}</span>
          <div class="row"><input type="number" min="1" max="20" bind:value={settings.waterGoal} style="width:52px" /><span class="tiny muted">{tr('glasses', 'pohár')}</span>
            <select bind:value={settings.waterEvery} style="width:110px"><option value={0}>{tr('Off', 'Ki')}</option>{#each [30, 60, 90, 120] as m}<option value={m}>{m} min</option>{/each}</select></div>
        </div>
        <div class="line"><span>{tr('Performance', 'Teljesítmény')}</span>
          <div class="seg">
            <button class:on={settings.performance === 'auto'} onclick={() => (settings.performance = 'auto')}>{tr('Auto', 'Auto')}</button>
            <button class:on={settings.performance === 'full'} onclick={() => (settings.performance = 'full')}>{tr('Smooth', 'Sima')}</button>
            <button class:on={settings.performance === 'lite'} onclick={() => (settings.performance = 'lite')}>{tr('Battery saver', 'Takarékos')}</button>
          </div>
        </div>
        <div class="tiny faint">{tr(`Battery saver turns off blur effects, shadows and idle animations. Auto picks it on weaker PCs (this one: ${lowEnd ? 'weaker' : 'fast enough'}).`,
          `A takarékos mód kikapcsolja az elmosást, az árnyékokat és az üresjárati animációkat. Az Auto gyengébb gépen ezt választja (ez a gép: ${lowEnd ? 'gyengébb' : 'elég erős'}).`)}</div>
        <label class="line"><span>{tr('Clipboard history', 'Vágólap-előzmények')}</span><input type="checkbox" class="toggle" bind:checked={settings.clipboardHistory} /></label>
        <label class="line"><span>{tr('Sounds', 'Hangok')}</span><input type="checkbox" class="toggle" bind:checked={settings.sounds} /></label>
        <label class="line"><span>{tr('Launch at login', 'Indítás bejelentkezéskor')}</span><input type="checkbox" class="toggle" checked={autostart} onchange={toggleAutostart} /></label>
        <div class="tiny faint">{tr('Shortcuts: Ctrl+Alt+Space Claude · Ctrl+Alt+N open/close · Ctrl+Alt+K tools · Ctrl+Alt+P play/pause · Esc close',
          'Gyorsbillentyűk: Ctrl+Alt+Space Claude · Ctrl+Alt+N nyit/zár · Ctrl+Alt+K eszköztár · Ctrl+Alt+P lejátszás/szünet · Esc bezár')}</div>
        <div class="row" style="justify-content:space-between">
          <button class="chip" onclick={() => (settings.xp = 0)}><Icon name="reset" size={11} /> {tr(`Reset ${settings.name}'s XP`, `${settings.name} XP nullázása`)}</button>
          <button class="chip" onclick={() => invoke('quit')}><Icon name="power" size={11} /> {tr('Quit Notchling', 'Kilépés')}</button>
        </div>
      </div>
    {/if}
    </div>{/key}
  </div>
</div>

<style>
  .settings { display: flex; gap: 14px; height: 100%; }
  nav { width: 130px; display: flex; flex-direction: column; gap: 2px; }
  nav button { position: relative; isolation: isolate; display: flex; align-items: center; gap: 8px; text-align: left; padding: 7px 10px; border-radius: 9px; font-weight: 600; font-size: 11.5px; color: rgba(255,255,255,.7); }
  nav button.on { color: #fff; }
  .nav-pill { position: absolute; inset: 0; border-radius: 9px; background: rgba(255,255,255,.14); z-index: -1; }
  .status { display: inline-flex; align-items: center; gap: 5px; color: #ffb86b; }
  .status.ok { color: #69db7c; }
  .swatch { transition: transform .25s cubic-bezier(.34,1.56,.64,1), outline-color .2s; }
  .swatch:hover { transform: scale(1.15); }
  nav button:hover { background: rgba(255,255,255,.08); }
  .content { flex: 1; overflow-y: auto; padding-right: 6px; }
  .line { display: flex; align-items: center; justify-content: space-between; gap: 10px; }
  .line > span { color: rgba(255,255,255,.75); }
  .xp { width: 70px; height: 5px; border-radius: 3px; background: rgba(255,255,255,.12); overflow: hidden; }
  .xp div { height: 100%; }
  .swatches { gap: 7px; }
  .swatch { width: 18px; height: 18px; border-radius: 50%; }
  .swatch.on { outline: 2px solid #fff; outline-offset: 1px; }
  input[type='color'] { width: 26px; height: 20px; padding: 0; border: 0; background: none; }
  textarea { resize: none; }
</style>
