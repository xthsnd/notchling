<script lang="ts">
  import type { Visualizer } from '../lib/store.svelte';
  let { color = '#fff', playing = false, style = 'bars', width = 22, height = 14 }:
    { color?: string; playing?: boolean; style?: Visualizer; width?: number; height?: number } = $props();
  const bars = [0.55, 1, 0.7, 0.9, 0.45];
</script>

<div class="viz {style}" class:on={playing} style="width:{width}px;height:{height}px;--c:{color}">
  {#if style === 'wave'}
    <svg viewBox="0 0 40 20" width={width} height={height} preserveAspectRatio="none">
      <path class="w1" d="M0 10 Q5 2 10 10 T20 10 T30 10 T40 10" />
      <path class="w2" d="M0 10 Q5 16 10 10 T20 10 T30 10 T40 10" />
    </svg>
  {:else}
    {#each bars as b, i}
      <span style="--h:{b};animation-delay:{i * 0.13}s"></span>
    {/each}
  {/if}
</div>

<style>
  .viz { display: flex; align-items: center; justify-content: space-between; flex: none; }
  .bars span { width: 3px; border-radius: 2px; background: var(--c); height: 25%; transition: height .3s; }
  .bars.on span { animation: bar .9s ease-in-out infinite alternate; }
  .dots span { width: 4px; height: 4px; border-radius: 50%; background: var(--c); opacity: .4; }
  .dots.on span { animation: dot .8s ease-in-out infinite alternate; }
  svg path { fill: none; stroke: var(--c); stroke-width: 2.2; stroke-linecap: round; }
  .w2 { opacity: .45; }
  .wave svg { opacity: .5; }
  .wave.on svg { opacity: 1; }
  .wave.on .w1 { animation: wave 1.2s linear infinite; }
  .wave.on .w2 { animation: wave 1.6s linear infinite reverse; }
  @keyframes bar { from { height: 20%; } to { height: calc(var(--h) * 100%); } }
  @keyframes dot { from { opacity: .3; transform: translateY(2px); } to { opacity: 1; transform: translateY(-3px); } }
  @keyframes wave { from { transform: translateX(0); } to { transform: translateX(-20px); } }
</style>
