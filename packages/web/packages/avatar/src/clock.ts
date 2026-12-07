"use client";

import gsap from "gsap";

/**
 * Runs `fn` once, `ms` from now, on GSAP's clock rather than the browser's timers.
 * Returns the cancel function.
 *
 * Every timer the avatar keeps (blink, idle fidget, gaze wander, the asleep
 * mutter, the idle ladder's poll, the click reaction and the waking beat)
 * schedules through this, so the avatar's whole life runs on one clock: pausing
 * `gsap.globalTimeline` freezes it, and resuming picks up where it left off.
 * GSAP's ticker runs on requestAnimationFrame, so in a hidden tab the avatar
 * stops too, mutter and `onSpeak` included, until the tab shows again. That is
 * intended: nobody is watching, and the frames it would draw are wasted.
 *
 * On `setTimeout`, a host page that paused GSAP while its window was inactive
 * kept the loops firing, and each firing queued tweens the
 * paused clock never started: thousands an hour, all rendered in one frame on
 * resume, which stalled the page for seconds.
 */
export function after(ms: number, fn: () => void): () => void {
  const call = gsap.delayedCall(ms / 1000, fn);
  return () => {
    call.kill();
  };
}
