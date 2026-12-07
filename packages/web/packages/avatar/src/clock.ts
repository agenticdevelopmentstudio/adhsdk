"use client";

import gsap from "gsap";

/**
 * Runs `fn` once, `ms` from now, on GSAP's clock rather than the browser's timers.
 * Returns the cancel function.
 *
 * Every loop that re-arms itself and starts tweens (blink, idle fidget, gaze
 * wander, the asleep mutter) schedules through this, so the avatar's whole life
 * runs on one clock: pausing `gsap.globalTimeline` freezes it, and resuming picks
 * up where it left off. On `setTimeout` a host page that paused GSAP while its
 * window was inactive kept the loops firing, and each firing queued tweens the
 * paused clock never started: thousands an hour, all rendered in one frame on
 * resume, which stalled the page for seconds.
 */
export function after(ms: number, fn: () => void): () => void {
  const call = gsap.delayedCall(ms / 1000, fn);
  return () => {
    call.kill();
  };
}
