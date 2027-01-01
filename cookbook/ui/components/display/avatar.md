---
id: e3a2394d-d0d0-4495-bde4-59197f9d7866
title: "Avatar"
type: ingredient
version: 1.3.1
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Web: a thin wrapper around Base UI's Avatar primitive (Root/Image/Fallback) exposing stable adh-avatar* classes as a public theming surface. AppKit: AvatarView, a round picture-or-initials view over a Foundation-only AvatarContent."
platforms:
  - macos
  - typescript
  - web
tags:
  - component
  - avatar
  - ui
depends-on: []
related: []
references:
  - https://base-ui.com/react/components/avatar
  - https://learn.microsoft.com/en-us/windows/winui/api/microsoft.ui.xaml.controls.personpicture
approved-by: ""
approved-date: ""
---

# Avatar

## Overview

`Avatar` is the shared avatar ingredient in `@adh-sdk/ui`: a thin,
three-part wrapper around Base UI's `Avatar` primitive (`@base-ui/react/avatar`),
the reference implementation for this ingredient's delegated behavior. It exports
`Avatar` (wraps `Avatar.Root`), `AvatarImage` (wraps `Avatar.Image`), and
`AvatarFallback` (wraps `Avatar.Fallback`). Each wrapper's only job is to apply
one of the semantic classes `adh-avatar`, `adh-avatar__image`, or
`adh-avatar__fallback` (merged with any consumer-supplied `className`) and
forward every other prop unchanged to the underlying Base UI primitive. The
module is a client component (`'use client'`). The source (`packages/web/packages/ui/src/components/avatar.tsx`) skins the three classes in `packages/web/packages/ui/src/styles/components.css`. The class names are a public theming surface, so they must stay stable; the first Design Decision gives the reason.

<!-- appkit-avatar -->
**AppKit (`AvatarView`).** The macOS face of the same ingredient is `AvatarView` in `AgenticDeveloperHubSDKMacOS` (`macOS/UI/Avatar/`): a round view showing a picture when one loads and initials on a coloured circle until then and whenever it does not. It is drawn from an `AvatarContent` (`name`, `seed`, `imageURL`) rather than any feature's user type, so the Accounts settings and the git window's commit authors share it. The circle's colour comes from a stable hash of `seed` over the [commit graph cell](cookbook:595f1a5e-0f92-49c5-a980-af6f809be932)'s lane palette, from the [theme engine](cookbook:0e35ddf2-3e87-4a5a-9fd9-24bafc7325b6).

## Behavioral Requirements

- **render-root-with-semantic-class**: `Avatar` MUST render Base UI's `Avatar.Root` (`AvatarPrimitive.Root`) with the class name `adh-avatar` applied.
- **render-image-with-semantic-class**: `AvatarImage` MUST render Base UI's `Avatar.Image` (`AvatarPrimitive.Image`) with the class name `adh-avatar__image` applied.
- **render-fallback-with-semantic-class**: `AvatarFallback` MUST render Base UI's `Avatar.Fallback` (`AvatarPrimitive.Fallback`) with the class name `adh-avatar__fallback` applied.

- **merge-consumer-classname**: Each of `Avatar`, `AvatarImage`, and `AvatarFallback` MUST merge a consumer-supplied `className` prop with its own semantic class name (via the `cn` helper imported from `../lib/utils`) rather than dropping either class.
- **forward-remaining-props**: Each of `Avatar`, `AvatarImage`, and `AvatarFallback` MUST forward every prop other than `className` unchanged to its underlying Base UI primitive.
- **load-as-client-module**: The module MUST be marked `'use client'`, so `Avatar`, `AvatarImage`, and `AvatarFallback` render as client components. This is verified by a static check for the `'use client'` directive at the top of `avatar.tsx`, not by a runtime conformance test vector.

<!-- appkit-avatar -->
AppKit `AvatarView`:

- **appkit-content**: `content` (`AvatarContent?`) MUST drive the view: setting a different value MUST cancel any load in flight, show the initials and start a load for `imageURL`; setting an equal value MUST do nothing.
- **appkit-initials**: The initials MUST be `PersonInitials.of(name:fallback: seed)`: the uppercased first letters of `name`'s first two whitespace-separated words, else the uppercased first letter of `seed`, else `?`. `AccountUser` and `HubUser` use the same function with the email as the fallback.
- **appkit-initials-size**: The initials MUST be set at `side × 0.4` points in the theme's heading family, semibold, so they fit the circle at every side.
- **appkit-initials-ink**: The initials MUST be drawn in `SemanticPalette.laneTextColor(i)` for the circle's lane `i`: opaque black or white, whichever has the higher WCAG contrast against the fill, reaching 4.5:1 wherever either can.
- **appkit-no-url-no-fetch**: An `imageURL` of `nil` MUST never call the fetch.
- **appkit-picture**: A fetch answering 2xx (or a non-HTTP response) with bytes that decode as an image MUST replace the initials with the picture; an error, a non-2xx answer (even one that decodes) or undecodable bytes MUST leave the initials up and log at debug level.
- **appkit-retry**: Moving into a window while no picture is showing MUST retry the load; a picture already showing MUST NOT be fetched again.
- **appkit-colour**: The circle MUST be filled with `SemanticPalette.laneColor(i)`, `i` the FNV-1a 64-bit hash of `seed`'s UTF-8 bytes modulo 12, so one person keeps one colour across launches; it MUST repaint on theme change.
- **appkit-side**: `init(side:fetch:)` MUST size the view to `side × side` (default 48 pt) with corners of radius `side / 2`.
- **appkit-fetch-seam**: The fetch MUST be injectable (`Fetch = @Sendable (URL) async throws -> (Data, URLResponse)`); the default goes through `URLSession.shared`, whose HTTP cache follows the server's headers, and the view keeps no cache of its own.

## Appearance

Not applicable: Component applies only semantic class names; styling values are defined externally in `packages/web/packages/ui/src/styles/components.css` and are outside this wrapper's scope.

<!-- appkit-avatar -->
AppKit `AvatarView`: a `side × side` circle; initials in the theme's `heading` family, semibold, at `side × 0.4` points, centred, on the lane colour for `seed`, in black or white, whichever has the higher WCAG contrast against that lane (`SemanticPalette.laneTextColor`); the picture fills the circle, scaled proportionally, clipped round.

## States

Not applicable: Component is a stateless rendering wrapper; interactive state management is delegated to Base UI's Avatar primitives.

<!-- appkit-avatar -->
AppKit `AvatarView`:

- **Empty**: no content; an empty coloured circle.
- **Initials**: content shown, no picture (no URL, loading, or failed).
- **Picture**: the picture loaded and replaced the initials.

## Accessibility

The wrapper adds no accessibility defaults of its own — it forwards every prop unchanged — so these obligations fall on the consumer:

- **required-alt**: `AvatarImage` forwards `alt` unchanged to Base UI's `Avatar.Image`, which renders it on the underlying `<img>`; consumers MUST supply a meaningful `alt` value, since the wrapper performs no validation or default of its own.
- **decorative-fallback**: `AvatarFallback` forwards `children` unchanged to Base UI's `Avatar.Fallback` with no default `aria-hidden`; consumers SHOULD mark fallback content `aria-hidden="true"` when it is purely decorative (e.g., initials that duplicate a name already shown as text elsewhere), to avoid a redundant screen-reader announcement.

<!-- appkit-avatar -->
AppKit `AvatarView`: role `image`, label `Avatar for <name>`, default identifier `avatar`, which a host replaces (Accounts uses `accounts.detail.avatar`).

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| avatar-001 | render-root-with-semantic-class | Render `<Avatar />` with no props | Rendered root element has class `adh-avatar` |
| avatar-002 | render-image-with-semantic-class | Render `<Avatar><AvatarImage src="https://example.test/ada.png" /></Avatar>` | Rendered image element has class `adh-avatar__image` |
| avatar-003 | render-fallback-with-semantic-class | Render `<Avatar><AvatarFallback /></Avatar>` | Rendered fallback element has class `adh-avatar__fallback` |
| avatar-004 | merge-consumer-classname | Render `<Avatar className="ring-2" />` | Rendered root element has both `adh-avatar` and `ring-2` classes |
| avatar-005 | merge-consumer-classname | Render `<Avatar><AvatarImage className="opacity-0" src="https://example.test/ada.png" /></Avatar>` | Rendered image element has both `adh-avatar__image` and `opacity-0` classes |
| avatar-006 | merge-consumer-classname | Render `<Avatar><AvatarFallback className="bg-muted" /></Avatar>` | Rendered fallback element has both `adh-avatar__fallback` and `bg-muted` classes |
| avatar-007 | forward-remaining-props | Render `<Avatar data-testid="a1" />` | Rendered root element carries `data-testid="a1"` |
| avatar-008 | forward-remaining-props | Render `<Avatar><AvatarImage alt="Ada Lovelace" src="https://example.test/ada.png" /></Avatar>` | Rendered image element carries `alt="Ada Lovelace"` || avatar-009 | forward-remaining-props | Render `<Avatar><AvatarFallback data-testid="f1">AL</AvatarFallback></Avatar>` | Rendered fallback element carries `data-testid="f1"` and contains the text `AL` |
| avatar-010 | merge-consumer-classname, #edge-cases/omitted-classname | Render `<Avatar className={undefined} />` | Rendered root element has class `adh-avatar` and no `undefined` class |
| avatar-011 | #edge-cases/no-other-props-supplied | Render `<AvatarImage src="https://example.test/ada.png" />` outside `<Avatar>` | Rendering throws |
| avatar-012 | #edge-cases/error-states | Render `<Avatar><AvatarImage src="https://example.test/ada.png" /><AvatarFallback>AL</AvatarFallback></Avatar>` with `window.Image` mocked so it fires `onerror` | No `adh-avatar__image` element is rendered and the `adh-avatar__fallback` element with text `AL` is present |

Image-loading vectors need a mocked `window.Image`: Base UI's `Avatar.Image` creates `new window.Image()` and renders only after that object fires `onload` (jsdom never loads images). For avatar-002, avatar-005 and avatar-008, mock `window.Image` so it fires `onload` as soon as `src` is set; for avatar-012, mock it so it fires `onerror`.

<!-- appkit-avatar -->
| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| avatar-101 | appkit-picture | 200 with image bytes | picture shown. |
| avatar-102 | appkit-picture | 404 with image bytes | initials stay. |
| avatar-103 | appkit-picture | 200 with `<html>` | initials stay. |
| avatar-104 | appkit-retry | offline, then 200; view added to a window | 2 fetches, picture shown. |
| avatar-105 | appkit-retry | 200; view added to a window after loading | 1 fetch, no load in flight. |
| avatar-106 | appkit-no-url-no-fetch | content with `imageURL` nil | 0 fetches, initials shown. |
| avatar-107 | appkit-initials | name `ada lovelace byron`; name blank, seed `zed@b.c`; both empty | `AL`; `Z`; `?`. |
| avatar-108 | appkit-colour | seeds ``, `ada@x.y`, `b` | palette indices 5, 6, 1. |
| avatar-109 | appkit-side | `side` 20 | fitting size 20 × 20. |
| avatar-110 | appkit-initials-size | `side` 20, name `Mary Wollstonecraft` | initials `MW`, 8 pt, label no wider or taller than 20. |
| avatar-111 | appkit-initials-ink | every lane of Solarized Light and Dracula | ink is black or white, contrast is the higher of the two and ≥ 4.5:1 where either reaches it. |

## Edge Cases

- **Omitted `className`**: `Avatar`, `AvatarImage`, and `AvatarFallback` MUST still render when `className` is omitted (`undefined`), passing `undefined` as the second argument to `cn`; the wrapper performs no validation of `className` before doing so.
- **No other props supplied**: `Avatar` MUST render correctly when called
  with no props beyond (or including) `className`, since `{...props}` is
  spread unconditionally and the wrapper performs no required-prop checking
  of its own. `AvatarImage` and `AvatarFallback` MUST likewise render
  correctly with no props beyond `className`, but only when nested inside
  `<Avatar>`: both delegate to a Base UI part that reads `Avatar`'s root
  context, so either one MUST throw when
  rendered standalone (outside `<Avatar>`), regardless of what other props it receives.
- **Boundary values** (web): Not applicable: the React wrapper defines no numeric, length, or size-constrained props of its own (e.g. no `size`, `min`, `max`); any such constraints belong to the underlying Base UI `Avatar.Root`/`Image`/`Fallback` API.
- **Concurrent access** (web): Not applicable: `Avatar`, `AvatarImage`, and `AvatarFallback` are stateless functional components with no internal state, refs, or module-level mutable data; each render is an independent, pure function call.
- **Error states**: When its underlying image fails to load, Base UI's `Avatar.Image` renders nothing and `Avatar.Fallback` is revealed; this load-failure-to-fallback handoff is Base UI's behavior (`@base-ui/react/avatar`), not logic this wrapper adds.
- **Offline or disconnected state**: Base UI's Avatar falls back the same way whether a load failure is caused by an offline network or any other image-load error, because it has no separate retry or timeout path for network failures — a failed load leaves `Avatar.Image` unrendered and reveals `Avatar.Fallback` exactly as in Error states above.

<!-- appkit-avatar -->
- **AppKit — replaced content mid-load**: setting new content cancels the old load, and a cancelled load never writes its picture or clears the new load's task.
- **AppKit — boundary values**: the initials are sized at `side × 0.4` points, so two wide capitals (`MW`) fit a 20 pt circle; a smaller side shrinks them with it.
- **AppKit — concurrent access**: `AvatarView` is `@MainActor`; only its fetch runs off the main actor, and its result is applied back on it.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `className` (on `Avatar`) | `string \| undefined` | `undefined` | Extra class merged with `adh-avatar` via `cn`. |
| `className` (on `AvatarImage`) | `string \| undefined` | `undefined` | Extra class merged with `adh-avatar__image` via `cn`. |
| `className` (on `AvatarFallback`) | `string \| undefined` | `undefined` | Extra class merged with `adh-avatar__fallback` via `cn`. |
| `...props` (on `Avatar`) | `AvatarPrimitive.Root.Props`, minus `className` | — | Forwarded unchanged to Base UI's `Avatar.Root`. |
| `...props` (on `AvatarImage`) | `AvatarPrimitive.Image.Props`, minus `className` | — | Forwarded unchanged to Base UI's `Avatar.Image`. |
| `...props` (on `AvatarFallback`) | `AvatarPrimitive.Fallback.Props`, minus `className` | — | Forwarded unchanged to Base UI's `Avatar.Fallback`. |

The wrapper forwards all other props to the underlying Base UI primitives unchanged. See `@base-ui/react/avatar` for the exhaustive `Avatar.Root.Props`, `Avatar.Image.Props`, and `Avatar.Fallback.Props` type definitions.

<!-- appkit-avatar -->
AppKit `AvatarView`:

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `side` | `CGFloat` | `48` | Width and height of the circle. |
| `fetch` | `AvatarView.Fetch` | `URLSession.shared.data(from:)` | Loads a picture's bytes. |
| `content` | `AvatarContent?` | `nil` | `name`, `seed` (stable identity, e.g. an email) and `imageURL`. |

## Deep Linking

Not applicable: Component has no URL routing or deep linking logic.

## Localization

Not applicable: Component has no user-facing strings or localization concerns.

## Accessibility Options

Not applicable: Component does not respond to platform accessibility display options.

## Feature Flags

Not applicable: Component has no feature flag logic.

## Analytics

Not applicable: Component performs no analytics tracking.

## Privacy

- **Data collected**: None. `Avatar`, `AvatarImage`, and `AvatarFallback` perform no data collection of their own; they render whatever `src`/`children`/props a consumer supplies.
- **Storage**: None. This file contains no persistence logic.
- **Transmission**: Not applicable: Component has no transmission logic; any network requests for image loading are delegated to Base UI's `Avatar.Image` implementation.
- **Retention**: None. This file has no caching or retention logic of its own.

<!-- appkit-avatar -->
- **AppKit transmission**: `AvatarView` fetches only `imageURL`, and only when it is set; callers that must not reach the network (commit authors) pass `nil`.

## Logging

Web: not applicable, the React wrapper performs no logging.

<!-- appkit-avatar -->
AppKit `AvatarView` logs failed loads, non-2xx answers and undecodable bytes at debug level through its `Loggable` logger; the URL is never logged.

## Platform Notes

- **SwiftUI**: Start with `Image` and `Text` views in a container (e.g., `ZStack` or `Group`). SwiftUI has no built-in Avatar primitive, so composition is manual. Differs from web in requiring explicit state logic to toggle image visibility when loading or on error; web Avatar delegates this to Base UI's fallback reveal.
- **Compose**: Start with Coil's `AsyncImage` or standard `Image` composable for the image and a `Text` composable for fallback initials. Kotlin/Jetpack Compose has no built-in Avatar primitive, so composition is manual. Differs from web in requiring explicit error handling and fallback reveal within the composable; web delegates this to Base UI.
- **React/Web**: `Avatar`, `AvatarImage`, and `AvatarFallback` (`packages/web/packages/ui/src/components/avatar.tsx`) wrap Base UI's `Avatar.Root`, `Avatar.Image`, and `Avatar.Fallback` (`@base-ui/react/avatar`), applying the semantic classes `adh-avatar`, `adh-avatar__image`, and `adh-avatar__fallback` (skinned in `packages/web/packages/ui/src/styles/components.css`) merged with any consumer `className`, and forwarding all other props. The module is a client component (`'use client'`).
- **AppKit / UIKit**: Start with `NSImageView` (macOS) or `UIImageView` (iOS) for the image and `NSTextField`/`UILabel` or button for fallback initials. AppKit/UIKit have no built-in Avatar primitive, so composition is manual. Differs from web in requiring explicit visibility toggling and layout constraints; web Avatar delegates image-with-fallback reveal to Base UI.
- **WinUI 3**: A Windows developer would start from `Microsoft.UI.Xaml.Controls.PersonPicture`, the built-in WinUI 3 avatar control, since it natively provides the same image-with-initials-fallback contract that `Avatar`/`AvatarImage`/`AvatarFallback` compose from three separate Base UI primitives. The key difference: `PersonPicture` bakes the image/fallback decision into one control (via its `ProfilePicture`, `Initials`, and `DisplayName` properties) rather than exposing three independently composable Root/Image/Fallback pieces, so it cannot be skinned through three discrete semantic classes the way `adh-avatar`/`adh-avatar__image`/`adh-avatar__fallback` are; matching this ingredient's exact three-part composition on Windows instead requires a custom control built from an `Image` plus a `TextBlock` inside a `Border`/`Grid`, since WinUI 3 has no direct Root/Image/Fallback primitive split.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/components/avatar.tsx` | confirmed (1.2.2) |
| apple | `packages/apple/AgenticDeveloperHubSDK/macOS/UI/Avatar/AvatarView.swift` | confirmed (1.3.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/SDK/Sources/Accounts/AvatarContent.swift` | confirmed (1.3.0) |
| apple | `packages/apple/AgenticDeveloperHubSDK/SDK/Sources/Accounts/PersonInitials.swift` | confirmed (1.3.0) |

## Design Decisions

**Decision**: Keep the class names `adh-avatar`, `adh-avatar__image`, and `adh-avatar__fallback` exactly as they are, rather than treating them as ordinary, freely-renameable implementation classes.
**Rationale**: The source comment in `packages/web/packages/ui/src/components/avatar.tsx` documents them as a public theming surface: "the class names are a public theming surface for the theme editor and user CSS themes, so they stay stable hooks in the DOM." Renaming any of the three is a breaking change for every theme built against them, not a local refactor. This is the stability note attached to `render-root-with-semantic-class`, `render-image-with-semantic-class`, and `render-fallback-with-semantic-class`.
**Approved**: pending

**Decision**: `Avatar`, `AvatarImage`, and `AvatarFallback` add no logic beyond class assignment and prop forwarding.
**Rationale**: Loading/error/fallback-reveal behavior, ARIA semantics, and any interactive states are owned entirely by Base UI's `Avatar` primitive (`@base-ui/react/avatar`), delegated to deliberately to keep this wrapper stateless and composable.
**Approved**: pending

<!-- appkit-avatar -->
- **Decision**: The AppKit view takes an `AvatarContent` (`name`, `seed`, `imageURL`) rather than `AccountUser`.
  **Rationale**: Accounts and commit authors are different people models; a value type of exactly what the view draws lets both share one view, and `seed` keeps the colour stable without exposing an id. `AvatarContent` is Foundation only (in `AgenticDeveloperHubSDK`, beside `AccountUser` and `PersonInitials`) so a view model builds one without AppKit.
  **Approved**: pending

- **Decision**: The initials are black or white by WCAG contrast against the lane, not a theme role.
  **Rationale**: `onAccentText` is contrasted against `accent` only; the lanes are twelve ANSI hues, bright yellow and cyan among them, on which no single role reads in every theme.
  **Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-support-full-unicode` passes because `AvatarFallback` forwards `children` unprocessed with no string manipulation of its own. `should-use-dynamic-type-throughout`, `must-meet-wcag-aa-contrast`, and `should-follow-wai-aria-authoring-practices` are partial because sizing, color, and font scaling are defined externally in `packages/web/packages/ui/src/styles/components.css`, and ARIA semantics are owned by Base UI's `Avatar.Root`/`Image`/`Fallback` — none of which this wrapper's source can confirm. `must-tolerate-text-expansion` is partial because the wrapper imposes no width constraint of its own on fallback text, but the source also cannot show whether a caller-constrained layout truncates expanded text. Best-practices statuses rest on the wrapper being pure presentation delegating entirely to Base UI's `Avatar.Root`/`Image`/`Fallback` with no logic of its own (should-separate-ui-logic-and-data: passed), and on `packages/web/packages/ui/src/__tests__/avatar.test.tsx`, which covers every vector avatar-001 to avatar-012 with a passing test (image vectors mock `window.Image`) (must-unit-test-business-logic: passed).

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.3.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.3.0 | 2026-11-16 | Mike Fullerton | Added the AppKit AvatarView (moved from Accounts, made public): AvatarContent input, initials rule, no fetch without an imageURL, retry on show, seed-hashed lane colour, configurable side; initials sized at side x 0.4 in black or white by WCAG contrast against the lane; one PersonInitials rule shared with AccountUser and HubUser; Foundation-only AvatarContent; web-only statements scoped to the web part. |
| 1.2.2 | 2026-11-14 | Mike Fullerton | Kept the class-name stability rule only in the first Design Decision, used full repository paths, reformatted Design Decisions and Accessibility labels, removed Base UI's error string, downgraded unit-test-coverage to partial and added vectors avatar-009 to avatar-012 with a window.Image mocking note. |
| 1.2.1 | 2026-09-25 | Mike Fullerton | avatar-003/006 vectors and the no-props Edge Case corrected: AvatarFallback/AvatarImage throw outside <Avatar> (Base UI AvatarRootContext), so vectors now nest them inside <Avatar>. Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: passed). |
| 1.2.0 | 2026-09-22 | Mike Fullerton | Lint pass: dropped invented Base UI retry/timeout behavior in favor of the actual load-failure-to-fallback handoff; quoted the in-source comment once with its location instead of repeating unquoted references to it; replaced "refer to the source for details" pointers with inline behavior statements; documented the consumer-facing accessibility contract (required `alt`, decorative fallback) instead of marking Accessibility not applicable; deleted the duplicate class-name-stability requirement and folded its rationale into a note under the three class requirements; renamed all requirement names to subject-only kebab-case; fixed avatar-002/005/008 to nest `AvatarImage` inside `Avatar` with a loaded stub; moved the client-module check out of the conformance table to a static-check note and removed the source-text-only avatar-010 vector; reformatted Design Decisions into the three-line Decision/Rationale/Approved form; replaced the prose Compliance section with a checks table; rewrote MUST-tagged edge cases as normative MUST clauses; fixed the WinUI 3 bullet's "this recipe" noun; added reference URLs for Base UI Avatar and WinUI 3 PersonPicture |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Revise Phase 1: replace library-delegation markers with plain statements; update status to review |
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation |
