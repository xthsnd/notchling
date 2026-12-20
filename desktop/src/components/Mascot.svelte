<script lang="ts">
  import type { Accessory, Eyes, Mood, Shape } from '../lib/store.svelte';

  let { mood = 'idle', color = '#8b6cff', shape = 'blob', eyes = 'classic', accessory = 'none', headphones = false, size = 28, onclick }:
    { mood?: Mood; color?: string; shape?: Shape; eyes?: Eyes; accessory?: Accessory; headphones?: boolean; size?: number; onclick?: () => void } = $props();

  const uid = Math.random().toString(36).slice(2);
  const body = $derived(
    shape === 'round' ? { x: 16, y: 22, w: 68, h: 68, r: 34 }
    : shape === 'boxy' ? { x: 16, y: 26, w: 68, h: 62, r: 14 }
    : { x: 14, y: 24, w: 72, h: 66, r: 28 },
  );
  const showHeadphones = $derived(headphones && accessory !== 'beanie' && accessory !== 'halo');
  const closed = $derived(mood === 'sleeping');
</script>

<button class="mascot {mood}" style="width:{size}px;height:{size}px" onclick={onclick} aria-label="mascot" tabindex="-1">
  <svg class="fig" viewBox="0 0 100 100" width={size} height={size}>
    <defs>
      <linearGradient id="g{uid}" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="color-mix(in srgb, {color} 70%, white)" style="stop-color: color-mix(in srgb, {color} 70%, white)" />
        <stop offset="1" stop-color={color} />
      </linearGradient>
    </defs>

    {#if accessory === 'halo'}
      <ellipse class="halo" cx="50" cy="12" rx="22" ry="5" fill="none" stroke="#ffe066" stroke-width="4" />
    {/if}

    <g>
      <rect x={body.x} y={body.y} width={body.w} height={body.h} rx={body.r} fill="url(#g{uid})" />
      <ellipse cx="50" cy={body.y + body.h - 4} rx="26" ry="4" fill="black" opacity=".12" />

      <!-- cheeks -->
      {#if mood === 'love' || mood === 'happy'}
        <circle cx="30" cy="66" r="5" fill="#ff7aa2" opacity=".55" />
        <circle cx="70" cy="66" r="5" fill="#ff7aa2" opacity=".55" />
      {/if}

      <!-- eyes -->
      <g class="eyes" class:blink={!closed && mood !== 'happy' && mood !== 'love'}>
        {#each [38, 62] as cx}
          {#if closed}
            <path d="M{cx - 7} 54 q7 5 14 0" stroke="#1b1530" stroke-width="3.5" fill="none" stroke-linecap="round" />
          {:else if mood === 'happy' || mood === 'dancing'}
            <path d="M{cx - 7} 56 q7 -9 14 0" stroke="#1b1530" stroke-width="3.5" fill="none" stroke-linecap="round" />
          {:else if mood === 'love'}
            <path d="M{cx} 60 l-7 -7 a4 4 0 0 1 7 -4 a4 4 0 0 1 7 4 z" fill="#ff4d7e" />
          {:else if mood === 'sad'}
            <ellipse cx={cx} cy="54" rx="5" ry="6" fill="#1b1530" />
            <path d="M{cx - 8} {cx < 50 ? 44 : 46} L{cx + 8} {cx < 50 ? 46 : 44}" stroke="#1b1530" stroke-width="3" stroke-linecap="round" />
          {:else if eyes === 'dot'}
            <circle cx={cx} cy="53" r={mood === 'surprised' ? 6 : 4.5} fill="#1b1530" />
          {:else}
            {@const ry = mood === 'focused' ? 5 : mood === 'surprised' ? 11 : eyes === 'cute' ? 10 : 9}
            <ellipse cx={cx} cy="53" rx={eyes === 'cute' ? 8 : 7} {ry} fill="white" />
            <ellipse class="pupil" cx={cx + (mood === 'thinking' ? 2 : 0)} cy={53 + (mood === 'thinking' ? -4 : 1)}
              rx={eyes === 'cute' ? 6 : 4.2} ry={Math.min(ry - 1, eyes === 'cute' ? 7 : 5)} fill="#1b1530" />
            <circle cx={cx + 2} cy="49" r={eyes === 'cute' ? 2.6 : 1.6} fill="white" />
          {/if}
        {/each}
      </g>

      <!-- mouth -->
      {#if mood === 'talking'}
        <ellipse class="talk" cx="50" cy="71" rx="5" ry="4" fill="#1b1530" />
      {:else if mood === 'surprised'}
        <ellipse cx="50" cy="72" rx="4" ry="5" fill="#1b1530" />
      {:else if mood === 'sad'}
        <path d="M43 74 q7 -6 14 0" stroke="#1b1530" stroke-width="3" fill="none" stroke-linecap="round" />
      {:else if mood === 'sleeping' || mood === 'focused'}
        <path d="M45 71 h10" stroke="#1b1530" stroke-width="3" stroke-linecap="round" />
      {:else}
        <path d="M42 68 q8 8 16 0" stroke="#1b1530" stroke-width="3" fill="none" stroke-linecap="round" />
      {/if}

      <!-- accessories -->
      {#if accessory === 'sunglasses' && !closed}
        <g fill="#111">
          <rect x="27" y="47" width="20" height="12" rx="5" />
          <rect x="53" y="47" width="20" height="12" rx="5" />
          <rect x="46" y="50" width="8" height="3" />
        </g>
      {:else if accessory === 'bow'}
        <g transform="translate(72 26) rotate(20)">
          <path d="M0 0 l-12 -8 v16 z M0 0 l12 -8 v16 z" fill="#ff4d7e" />
          <circle r="3.5" fill="#ff8fab" />
        </g>
      {:else if accessory === 'beanie'}
        <path d="M18 {body.y + 14} q32 -30 64 0 z" fill="#ff6b6b" />
        <rect x="16" y={body.y + 10} width="68" height="9" rx="4" fill="#e03131" />
        <circle cx="50" cy={body.y - 10} r="6" fill="#fff" />
      {:else if accessory === 'partyHat'}
        <path d="M50 {body.y - 26} L38 {body.y + 4} H62 Z" fill="#845ef7" />
        <path d="M44 {body.y - 8} L56 {body.y - 4} M41 {body.y} L59 {body.y - 2}" stroke="#ffd43b" stroke-width="3" />
        <circle cx="50" cy={body.y - 27} r="4" fill="#ffd43b" />
      {:else if accessory === 'crown'}
        <path d="M32 {body.y + 2} L32 {body.y - 16} L41 {body.y - 6} L50 {body.y - 20} L59 {body.y - 6} L68 {body.y - 16} L68 {body.y + 2} Z" fill="#ffd43b" stroke="#f08c00" stroke-width="2" />
      {/if}

      {#if showHeadphones}
        <path d="M18 52 q0 -40 32 -40 q32 0 32 40" stroke="#222" stroke-width="5" fill="none" />
        <rect x="9" y="46" width="12" height="20" rx="5" fill="#333" />
        <rect x="79" y="46" width="12" height="20" rx="5" fill="#333" />
      {/if}
    </g>

    {#if mood === 'sleeping'}
      <text class="zzz" x="78" y="26" font-size="16" font-weight="800" fill="white">z</text>
    {/if}
    {#if mood === 'thinking'}
      <g class="dots" fill="white">
        <circle cx="74" cy="18" r="3" /><circle cx="83" cy="12" r="4" /><circle cx="93" cy="5" r="5" />
      </g>
    {/if}
    {#if mood === 'dancing'}
      <text class="note" x="82" y="30" font-size="16" fill="white">♪</text>
    {/if}
  </svg>
</button>

<style>
  .mascot { display: inline-grid; place-items: center; flex: none; padding: 0; }
  svg { overflow: visible; }
  /* Whole-figure motion runs on the composited <svg> box: cheap on any GPU. */
  .fig { transform-origin: 50% 90%; will-change: transform; animation: breathe 3.2s ease-in-out infinite; }
  .dancing .fig { animation: dance .5s ease-in-out infinite alternate; }
  .talking .fig { animation: bob .35s ease-in-out infinite alternate; }
  .love .fig, .happy .fig { animation: hop .6s ease-in-out 2; }
  .surprised .fig { animation: jump .4s ease-out 1; }
  .sleeping .fig { animation: breathe 4.5s ease-in-out infinite; }
  .eyes.blink { transform-origin: 50% 53%; animation: blink 4.2s infinite; }
  .talk { transform-origin: 50px 71px; animation: talk .22s ease-in-out infinite alternate; }
  .zzz { animation: zzz 2.4s ease-in-out infinite; }
  .dots circle { animation: dot 1.2s infinite; }
  .dots circle:nth-child(2) { animation-delay: .2s; }
  .dots circle:nth-child(3) { animation-delay: .4s; }
  .note { animation: zzz 1.4s ease-in-out infinite; }
  .halo { animation: bob 1.6s ease-in-out infinite alternate; }
  /* Low-power mode: keep the character alive but stop the always-on idle loops. */
  :global(.lite) .fig { animation: none; }
  :global(.lite) .dancing .fig { animation: dance .6s ease-in-out infinite alternate; }
  :global(.lite) .halo, :global(.lite) .eyes.blink { animation-duration: 6s; }
  @keyframes breathe { 0%,100% { transform: scale(1, 1); } 50% { transform: scale(1.03, .97); } }
  @keyframes dance { from { transform: translateY(0) rotate(-7deg); } to { transform: translateY(-2px) rotate(7deg); } }
  @keyframes bob { from { transform: translateY(0); } to { transform: translateY(-1.5px); } }
  @keyframes hop { 0%,100% { transform: translateY(0); } 50% { transform: translateY(-4px); } }
  @keyframes jump { 0% { transform: scale(1); } 40% { transform: scale(1.12) translateY(-3px); } 100% { transform: scale(1); } }
  @keyframes blink { 0%, 92%, 100% { transform: scaleY(1); } 95% { transform: scaleY(.1); } }
  @keyframes talk { from { transform: scaleY(.4); } to { transform: scaleY(1.1); } }
  @keyframes zzz { 0% { opacity: 0; transform: translate(0, 6px); } 40% { opacity: 1; } 100% { opacity: 0; transform: translate(6px, -10px); } }
  @keyframes dot { 0%, 100% { opacity: .25; } 50% { opacity: 1; } }
</style>
