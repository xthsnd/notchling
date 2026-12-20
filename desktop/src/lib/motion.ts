// Mac-like motion: blur + scale + fade ("blurReplace") and a matched-geometry pill.
import { crossfade } from 'svelte/transition';
import { cubicOut, backOut } from 'svelte/easing';

interface BlurOpts { duration?: number; delay?: number; scale?: number; blur?: number; y?: number; x?: number }

export function blurScale(_node: Element, { duration = 300, delay = 0, scale = 0.94, blur = 8, y = 0, x = 0 }: BlurOpts = {}) {
  return {
    duration,
    delay,
    easing: cubicOut,
    css: (t: number, u: number) =>
      `opacity:${t};filter:blur(${(u * blur).toFixed(2)}px);transform:translate(${u * x}px,${u * y}px) scale(${scale + (1 - scale) * t})`,
  };
}

/** Like SwiftUI matchedGeometryEffect for the selected-tab pill. */
export const [sendPill, receivePill] = crossfade({
  duration: 380,
  easing: backOut,
  fallback: (node) => blurScale(node, { duration: 200 }),
});
