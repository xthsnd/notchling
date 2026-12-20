<script lang="ts">
  import type { Visualizer } from '../lib/store.svelte';
  let { color = '#fff', playing = false, style = 'bars', width = 22, height = 14 }:
    { color?: string; playing?: boolean; style?: Visualizer; width?: number; height?: number } = $props();
  // Different peaks and speeds per bar so it never looks like a loop.
  const bars = [
    { h: 0.55, d: 0.82 }, { h: 1, d: 0.64 }, { h: 0.7, d: 0.92 }, { h: 0.9, d: 0.7 }, { h: 0.45, d: 0.86 },
  ];
</script>

<!-- Only transform/opacity are animated, so the GPU compositor does all the work (no layout or repaint per frame). -->
<div class="viz {style}" class:on={playing} style="width:{width}px;height:{height}px;--c:{color}">
  {#if style === 'wave'}
    <div class="wave-track">
      <svg viewBox="0 0 80 20" width={width * 2} height={height} preserveAspectRatio="none">
        <path d="M0 10 Q5 2 10 10 T20 10 T30 10 T40 10 T50 10 T60 10 T70 10 T80 10" />
      </svg>
    </div>
  {:else}
    {#each bars as b, i}
      <span style="--h:{b.h};--d:{b.d}s;animation-delay:-{i * 0.21}s"></span>
    {/each}
  {/if}
</div>

<style>
  .viz { display: flex; align-items: center; justify-content: space-between; flex: none; contain: strict; overflow: hidden; }
  .bars span {
    width: 3px; height: 100%; border-radius: 2px; background: var(--c);
    transform: scaleY(.22); transform-origin: center; will-change: transform;
    transition: transform .35s ease-out;
  }
  .bars.on span { animation: bar var(--d) ease-in-out infinite alternate; }
  .dots span { width: 4px; height: 4px; border-radius: 50%; background: var(--c); opacity: .35; will-change: transform, opacity; }
  .dots.on span { animation: dot var(--d) ease-in-out infinite alternate; }
  .wave-track { width: 200%; height: 100%; will-change: transform; opacity: .45; }
  .wave.on .wave-track { opacity: 1; animation: wave 1.1s linear infinite; }
  svg { display: block; }
  svg path { fill: none; stroke: var(--c); stroke-width: 2.4; stroke-linecap: round; }
  @keyframes bar { from { transform: scaleY(.2); } to { transform: scaleY(var(--h)); } }
  @keyframes dot { from { opacity: .3; transform: translateY(2px); } to { opacity: 1; transform: translateY(-3px); } }
  @keyframes wave { from { transform: translateX(0); } to { transform: translateX(-50%); } }
  :global(.lite) .bars.on span { animation-duration: calc(var(--d) * 1.3); }
</style>
