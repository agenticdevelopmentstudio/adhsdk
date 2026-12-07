# Session: avatar timers moved onto GSAP's clock

- **Date:** 2026-12-07
- **Session:** `2970c071-a43e-4529-bcdd-bbb0f79078ef`
- **Branch:** `docs-update-lionel`

## Orientation

A docs fold for adhsdk PR #114 (fold range `b7e54e9..0391b2a`). The merged work
moved the avatar package's timers from `setTimeout`/`setInterval` onto
`gsap.delayedCall` through `after()` in `clock.ts`. This session wrote the
topic doc and this record; it changed no code.

## Decisions

- Every avatar loop schedules through `after()`, so pausing
  `gsap.globalTimeline` freezes the avatar. Reason: statussite's
  `PauseWhenInactive` paused GSAP while browser timers kept queuing tweens that
  never started, and thousands rendered in one frame on focus.
- A blink's 120 ms reopen stays on `setTimeout`, so a pause cannot hold the eyes
  shut. It is one call per blink and cannot pile up.
- A hidden tab stops the avatar (GSAP's ticker uses `requestAnimationFrame`),
  mutter and `onSpeak` included. Intended: nobody is watching.

## Open threads

None raised.

## Pointers

- Topic doc: `docs/architecture/avatar-timers-on-gsap-clock.md`
- Code: `packages/web/packages/avatar/src/clock.ts`, `reflexes.ts`
