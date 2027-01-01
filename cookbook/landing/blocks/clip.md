---
id: e268fe4f-8e83-4189-b1d2-105cd177308c
title: "Clip"
type: ingredient
version: 1.1.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Auto-playing video component that respects prefers-reduced-motion for accessible playback control."
platforms:
  - typescript
  - web
tags:
  - video
  - media
  - reduced-motion
  - accessibility
depends-on: []
related:
  - 00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8
references:
  - https://www.w3.org/TR/WCAG21/#animation-from-interactions
  - https://developer.mozilla.org/en-US/docs/Web/CSS/@media/prefers-reduced-motion
approved-by: ""
approved-date: ""
---

# Clip

## Overview

A video player component that auto-plays on load while respecting the user's `prefers-reduced-motion` preference. When the user has requested reduced motion, the component disables auto-play, disables looping, and enables playback controls to put the user in control. When reduced motion is not requested, the component auto-plays and loops silently without controls.

## Behavioral Requirements

- **accept-src**: Component MUST accept a `src` prop containing the public path to an `.mp4` or `.webm` video file.
- **render-video-element**: Component MUST render a single `<video>` element with the provided `src`.
- **aria-label**: Component MUST accept a `label` prop and set it as the video element's `aria-label`.
- **respect-reduced-motion**: Component MUST read the `prefers-reduced-motion` media query; the six per-attribute requirements below (autoplay, loop and controls, in each state) define how playback adapts.
- **autoplay-when-motion-allowed**: Component MUST set `autoPlay=true` on the video element when `prefers-reduced-motion` is false.
- **disable-autoplay-when-motion-reduced**: Component MUST set `autoPlay=false` on the video element when `prefers-reduced-motion` is true.
- **loop-when-motion-allowed**: Component MUST set `loop=true` on the video element when `prefers-reduced-motion` is false.
- **disable-loop-when-motion-reduced**: Component MUST set `loop=false` on the video element when `prefers-reduced-motion` is true.
- **show-controls-when-motion-reduced**: Component MUST set `controls=true` on the video element when `prefers-reduced-motion` is true.
- **hide-controls-when-motion-allowed**: Component MUST set `controls=false` on the video element when `prefers-reduced-motion` is false.
- **always-mute**: Component MUST set `muted=true` on the video element.
- **play-inline**: Component MUST set `playsInline=true` on the video element.
- **pause-on-motion-reduced**: Component MUST pause the video immediately via an imperative `ref.current?.pause()` when `prefers-reduced-motion` changes from false to true while the page is open, including the correction that happens right after hydration.
- **no-resume-on-motion-allowed**: When `prefers-reduced-motion` changes from true to false, Component MUST NOT take any imperative action, so playback that was already paused does not resume automatically.
- **accept-dimensions**: Component MUST accept optional `width` and `height` props and apply them to the video element for layout sizing before content loads.

## Appearance

- **Corner radius**: None (native video element, no rounding)
- **Padding**: None (native video element)
- **Font**: Not applicable (video player displays video content, not text)
- **Background**: Transparent or determined by browser default (video fills its container)
- **Foreground/Text**: Not applicable
- **Border**: None (native video element)
- **Shadow**: None (native video element)
- **Min/Max size**: Sized by parent container or `width`/`height` props; aspect ratio determined by video source

## States

| State | Appearance change |
|-------|------------------|
| Default | Video displays at intrinsic size or dimensions specified by `width`/`height` props |
| Autoplaying (motion allowed) | Video plays silently, loops continuously; no controls visible |
| Reduced motion active | Video is paused; autoplay and loop are disabled; playback controls are visible for user-initiated playback |

## Accessibility

- **Role**: The component renders a native HTML `<video>` element. `<video>` has no implicit ARIA role; the accessible name comes entirely from the `aria-label` attribute.
- **Label requirements**: MUST have a `label` prop provided so the video element carries an `aria-label` (see **aria-label**) describing the video content. This is the accessible name for screen readers.
- **Announce state changes**: The component does not announce state changes via ARIA live regions; the user controls playback through visible controls when `prefers-reduced-motion` is true.
- **Motion preference**: MUST respect `prefers-reduced-motion: reduce` per [WCAG 2.1 Animation from Interactions](https://www.w3.org/TR/WCAG21/#animation-from-interactions). When enabled, the component must not autoplay or loop without explicit user action.
- **Pause, stop, hide**: When motion is allowed the video autoplays and loops with no controls, so the user has no pause mechanism in that state. WCAG 2.2.2 Pause, Stop, Hide (Level A) is therefore not met by the component itself; the only route to a pause is turning on the OS reduced-motion setting. A host that needs 2.2.2 must supply its own pause control. Before hydration, a reduced-motion user may also see autoplay briefly (see Design Decisions).
- **Keyboard control**: When controls are visible (reduced motion), the native video element provides keyboard support (spacebar, arrow keys) for playback control.
- **Minimum tap target**: Native video controls (when visible) are sized and hit-tested by the browser; this component does not control or verify their tap-target dimensions against platform minimums (44×44pt on iOS, 48×48dp on Android).

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| clip-001 | render-video-element, accept-src | `src="https://example.com/video.mp4"` | Video element renders with `src` attribute set to the provided URL |
| clip-002 | aria-label | `label="Demo video"` | Video element has `aria-label="Demo video"` |
| clip-003 | accept-dimensions | `width={640}`, `height={360}` | Video element renders with `width="640"` and `height="360"` attributes |
| clip-004 | autoplay-when-motion-allowed, loop-when-motion-allowed, hide-controls-when-motion-allowed | `prefers-reduced-motion` is false | Video element has the `autoplay` and `loop` attributes and no `controls` attribute (`video.autoplay === true`, `video.loop === true`, `video.hasAttribute('controls') === false`) |
| clip-005 | disable-autoplay-when-motion-reduced, disable-loop-when-motion-reduced, show-controls-when-motion-reduced | `prefers-reduced-motion` is true | Video element has the `controls` attribute and no `autoplay` or `loop` attribute (`video.autoplay === false`, `video.loop === false`, `video.hasAttribute('controls') === true`) |
| clip-006 | always-mute | Any props | `video.muted === true` |
| clip-007 | play-inline | Any props | `video.playsInline === true` |
| clip-008 | pause-on-motion-reduced | Video is autoplaying with `prefers-reduced-motion` false; a mocked `matchMedia` change event fires with `matches: true` | `video.paused === true` immediately after the change event |
| clip-009 | accept-src | `src="video.webm"` | Video element's `src` attribute is set to `"video.webm"` (asserted via the DOM attribute; actual `.webm` decoding is not exercised in jsdom) |
| clip-010 | pause-on-motion-reduced | Server renders assuming `prefers-reduced-motion` is false; the client's actual OS preference is true | After hydration corrects the `usePrefersReducedMotion` snapshot to `true`, the pause effect fires and `video.paused === true` despite the SSR markup emitting `autoplay` |
| clip-011 | no-resume-on-motion-allowed | Video is paused because `prefers-reduced-motion` was true; the preference then changes to false | `video.autoplay` and `video.loop` become `true` and the `controls` attribute is removed, but `video.paused` stays `true` until the user or host calls `.play()` |

## Edge Cases

- **Empty or missing src**: If `src` is an empty string or undefined, the video element will not load any content. The component renders with an empty `src` attribute; the browser displays no video. This is a valid state and requires the host to handle the missing source.
- **Missing label**: If `label` is not provided, the video element has no `aria-label`. This is an accessibility failure; the video is not described for screen reader users. The component does not provide a fallback; the caller is responsible for always providing a label.
- **Invalid video URL**: If `src` points to a URL that does not exist or is not a valid video file, the video element cannot load it. The browser displays a broken video icon or placeholder. The component does not provide error callbacks; the host is responsible for validating the URL.
- **Reduced motion re-enabled after being disabled**: If the user toggles `prefers-reduced-motion` from true back to false, `autoPlay` and `loop` update to `true` on the video element, but this does not restart playback: an already-mounted `<video>` element does not resume just because its `autoPlay` attribute changes (see **no-resume-on-motion-allowed**). If the video was paused because reduced motion was true, it remains paused until the user presses play or the host calls `.play()` imperatively.
- **Zero or negative dimensions**: If `width` or `height` are 0 or negative, the video element renders with those invalid dimensions. The browser behavior is undefined (likely no visible video). The component does not validate or constrain dimension values.
- **Video ends while looping enabled**: When `loop={true}` (motion allowed), the video replays automatically without interruption. When `loop={false}` (motion reduced), the video stops at the end and requires the user to click play again.
- **Bandwidth or network failure**: If the video fails to load due to network error, the component does not provide error feedback or retry logic. The native video element displays an error indicator; error handling is the caller's responsibility.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `src` | string | — | **Required.** Public path to the `.mp4` or `.webm` video file. |
| `label` | string | — | **Required.** Accessible name for screen readers, describing the video content. |
| `width` | number | — | Optional. Intrinsic width of the video in pixels for layout sizing before load. |
| `height` | number | — | Optional. Intrinsic height of the video in pixels for layout sizing before load. |

## Deep Linking

Not applicable: This component is a playback container for video content. It does not navigate or support deep-linking patterns. The host application provides the video source URL.

## Localization

The component contains no user-facing text of its own; the native video controls (when visible) are localized by the browser using the OS locale. The `label` prop is passed straight through to the video element's `aria-label` without any transformation — the caller MUST pass an already-localized `label` string; the component does not translate, format, or otherwise process it.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Component disables autoplay, disables looping, and enables controls to put playback control in the user's hands. This is the primary accessibility feature of the component. |
| Increase Contrast | Not applicable: The component renders a native video element. Contrast is determined by the video content and native browser controls. |
| Differentiate Without Color | Not applicable: The component contains no color-dependent information. |

## Feature Flags

Not applicable: The component has no feature flag support. Playback behavior is determined entirely by the `prefers-reduced-motion` preference.

## Analytics

Not applicable: The component does not emit events. Event tracking is the caller's responsibility.

## Privacy

- **Data collected**: None. The component reads the OS `prefers-reduced-motion` preference locally; no data is sent to any service.
- **Storage**: None. The preference is read from the browser's media query API and is not cached or persisted by the component.
- **Transmission**: None. No data leaves the device.
- **Retention**: Not applicable. No data is stored.

## Logging

Not applicable: The component does not emit log events.

## Platform Notes
- **SwiftUI**: Wrap `AVPlayerViewController` (iOS) or an `NSViewControllerRepresentable`-hosted `AVPlayerView` (macOS) rather than the plain `VideoPlayer` view, since `VideoPlayer` exposes no controls-visibility modifier. Read `@Environment(\.accessibilityReduceMotion)`: when true, show controls and use a plain `AVPlayer` so playback stops at the end and does not start until the user presses play; when false, hide controls and loop with an `AVQueuePlayer` + `AVPlayerLooper` (`AVPlayer` has no built-in loop flag). Keep `player.isMuted = true` in every state. Apply `.accessibilityLabel()` with the provided label string. Observe `UIAccessibility.reduceMotionStatusDidChangeNotification` on iOS or `NSWorkspace.accessibilityDisplayOptionsDidChangeNotification` on macOS and pause when the setting changes from false to true.

- **Compose (Android)**: Use `ExoPlayer` (recommended) hosted in a Compose `AndroidView`. Android has no direct `prefers-reduced-motion` equivalent; detect the closest analog via `Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f`. When reduced, set `PlayerView.useController = true` and `ExoPlayer.repeatMode = Player.REPEAT_MODE_OFF`; when not reduced, set `PlayerView.useController = false` and `ExoPlayer.repeatMode = Player.REPEAT_MODE_ALL`. Register a `ContentObserver` on `Settings.Global.getUriFor(Settings.Global.ANIMATOR_DURATION_SCALE)` and pause the player when the scale changes to 0. Keep the player muted (`player.volume = 0f`) in every state. Set `contentDescription` on the wrapping view for the accessible label.

- **React/Web**: The component uses `useSyncExternalStore` to read `prefers-reduced-motion` via `window.matchMedia()` and subscribe to changes. The server-side snapshot returns `false` (motion allowed) as a constant that avoids a hydration mismatch; the client snapshot is corrected on first render. The component renders a native `<video>` element with HTML attributes.

- **AppKit / UIKit**: Use `AVPlayerView` (AppKit, macOS) or `AVPlayerViewController` (UIKit, iOS) to host playback, with an `AVQueuePlayer` + `AVPlayerLooper` to loop content (`AVPlayer` has no native loop flag). Bind `showsPlaybackControls` to the platform's reduce-motion signal — `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` on AppKit, `UIAccessibility.isReduceMotionEnabled` on UIKit (both Bool properties, not functions). When reduced motion is true, show controls and use a plain `AVPlayer` (not the looper) so playback stops at the end and does not start until the user presses play. Observe `NSWorkspace.accessibilityDisplayOptionsDidChangeNotification` (on `NSWorkspace.shared.notificationCenter`) on AppKit or `UIAccessibility.reduceMotionStatusDidChangeNotification` on UIKit and pause when the setting changes from false to true. Keep `player.isMuted = true` in every state — audio stays muted regardless of the motion preference. Set the view's `accessibilityLabel` to the provided label string.

- **WinUI 3**: Use `MediaPlayerElement` from the Windows App SDK. Windows has no direct `prefers-reduced-motion` API; read `new UISettings().AnimationsEnabled` as the closest system-wide analog. When animations are disabled, set `MediaPlayerElement.AutoPlay=false`, `MediaPlayerElement.MediaPlayer.IsLoopingEnabled=false`, and `MediaPlayerElement.AreTransportControlsEnabled=true`. When animations are enabled, set `AreTransportControlsEnabled=false`, `AutoPlay=true`, and `MediaPlayer.IsLoopingEnabled=true`. Mute audio via `MediaPlayerElement.MediaPlayer.IsMuted = true` in every state. Use `AutomationProperties.Name` for the accessible label.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/landing/src/blocks/Clip.tsx` | confirmed (1.1.2) |

## Design Decisions

**Decision**: The component always sets `muted=true` on the video element.
**Rationale**: Auto-playing video with sound is widely blocked by browsers and disruptive to users; the caller can provide separate UI to unmute if needed, but auto-play without mute is not a viable strategy on the web.
**Approved**: pending

**Decision**: The server-side snapshot of `useSyncExternalStore` returns `false` (motion allowed), so the initial HTML always includes `autoPlay` and `loop` attributes.
**Rationale**: The server has no OS preference to consult, so it must return some constant, and any constant (`true` included) avoids a hydration mismatch. `false` was chosen so that the common motion-allowed case needs no correction. The accepted cost: a reduced-motion user can see the video begin playing from the raw HTML before hydration, until the post-hydration effect pauses it. Returning `true` would remove that window at the price of showing controls and no autoplay to every motion-allowed user until hydration.
**Approved**: pending

**Decision**: The component uses a `useEffect` that calls `ref.current?.pause()` whenever `reduced` becomes `true`.
**Rationale**: Setting `autoPlay=false` does not stop playback that has already started, so an imperative pause is required to guarantee the video stops the instant reduced motion is requested.
**Approved**: pending

**Decision**: The component provides no error callbacks or fallback UI for video loading failures.
**Rationale**: Video loading errors are handled by the browser's native error state; leaving error handling to the caller keeps this a small, reusable media component.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | Accessibility |
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

must-support-keyboard-and-switch-control and must-respect-reduced-motion are partial: the motion-allowed state autoplays and loops with no controls, so there is no pause mechanism (WCAG 2.2.2 Pause, Stop, Hide, Level A, in addition to 2.3.3), and a reduced-motion user can see playback begin before hydration. The other rows rest on the source: the `aria-label` attribute carries the accessible name (must-fully-support-screen-readers, should-follow-wai-aria-authoring-practices), the native `<video>` element's keyboard-operable controls when `controls` is shown (must-support-keyboard-and-switch-control), the `usePrefersReducedMotion` hook driving `autoPlay`/`loop`/`controls` (must-respect-reduced-motion), and the unmodified pass-through of the `label` string to `aria-label` (must-support-full-unicode); native control sizing is the browser's own and is not verified by the source (must-size-targets-for-accurate-input). should-separate-ui-logic-and-data passes because the reduced-motion subscription (`usePrefersReducedMotion`, `subscribe`, `getSnapshot`) is factored out of `Clip.tsx` into its own hook, leaving the component itself a thin wrapper over a `<video>`, and must-unit-test-business-logic passes because `clip.test.tsx` exercises both the motion-fine and reduced-motion branches and the force-pause effect with meaningful assertions.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-09-22 | Claude Haiku 4.5 | Initial creation from web source |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: corrected the video role and tap-target claims, fixed nonexistent/misused platform APIs, resolved the AppKit/UIKit mute contradiction, merged duplicate requirements and renamed all requirements to subject-only kebab-case, reformatted Design Decisions, rebuilt Compliance as a linked table, merged duplicate States rows, corrected the reduced-motion-reversal edge case, added SSR-hydration and reverse-transition test vectors, fixed the webm and preference-change test vectors, stated the caller's localization obligation, and populated tags/references/related |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: passed). |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Lint pass: split respond-to-preference-changes into pause-on-motion-reduced and no-resume-on-motion-allowed, reduced respect-reduced-motion to a pointer, restated test vectors as DOM state, corrected the server-snapshot rationale and recorded the pre-hydration autoplay and missing pause control (WCAG 2.2.2, keyboard-navigable and reduced-motion now partial), and reordered and corrected the platform notes. |
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
