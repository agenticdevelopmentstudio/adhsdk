# Avatar timers run on GSAP's clock

The avatar package (`packages/web/packages/avatar`) schedules every timer it
keeps through one helper, `after(ms, fn)` in `src/clock.ts`, which wraps
`gsap.delayedCall` and returns a cancel function. It does not use `setTimeout`
or `setInterval` for its loops.

## Why

A host page can pause `gsap.globalTimeline` while its window is inactive
(statussite's `PauseWhenInactive` does). With browser timers the avatar's loops
kept firing during the pause. Each firing queued tweens that the paused clock
never started, thousands an hour, and all of them rendered in one frame on
resume. That froze the page for seconds on focus.

On GSAP's clock, pausing the global timeline freezes the avatar's whole life and
resuming picks up where it left off. GSAP's ticker runs on
`requestAnimationFrame`, so in a hidden tab the avatar stops too (mutter and
`onSpeak` included) until the tab shows again. That is intended: nobody is
watching and the frames would be wasted.

## What runs on `after()`

Blink, idle fidget, gaze wander (`gaze.ts`), the asleep mutter (`useSpeech`),
the idle ladder's 400 ms poll (`useIdleLadder`), the click reaction and the
waking beat (`arbitration.ts`). The interval loops became self-rescheduling
`after()` chains.

## A blink's reopen is on the clock too

A blink's 120 ms reopen (`tuning.blinkDurationMs`) also waits on `after()`. A
browser-timer reopen was tried (`9ba9a0e`) so a pause mid-blink would not hold the
eyes shut, but the eyelids open by a GSAP tween (`engine.ts`), and a paused clock
runs no tween: the eyes stayed shut anyway, and each pause queued two tweens.
While GSAP is paused the avatar's whole frame is still, mid-blink included; it
picks up on resume. The effect cleanup cancels whichever `after()` is pending.

## Tests

`avatar-behavior.test.tsx` uses a GSAP fake that freezes a paused delayed call's
remainder, so a test can pause, advance time, and assert nothing fired.

## Provenance

adhsdk PR #114, commits `4a1bee1` (loops), `f59e749` (idle ladder and
arbitration), `5479f36` (clock.ts comment), `43d96eb` (test fake), `9ba9a0e`
(blink reopen on a browser timer, superseded), `0391b2a` (avatar 0.1.1). Then the
live-page-history Test phase: `e3047d3` (the reopen back on GSAP's clock), `851774f`
(test: a blink under way reopens only after resume), `3a96578` (an effect restarted
mid-blink opens the eyes). Changed: `clock.ts`, `reflexes.ts`, `gaze.ts`,
`idleLife.ts`, `arbitration.ts`, `avatar-behavior.test.tsx`.
