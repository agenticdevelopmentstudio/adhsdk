---
id: 82715e42-2520-41f9-aeec-b3dc640dec67
title: "ImageFigure"
type: ingredient
version: 1.0.2
status: review
language: en
created: 2026-12-01
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A figure holding a lazily loaded image and optional caption, with a fixed-height striped placeholder when the image is missing or fails to load."
platforms:
  - typescript
  - web
tags:
  - component
  - image
  - figure
  - ui
depends-on: []
related: []
references:
  - https://learn.microsoft.com/en-us/windows/windows-app-sdk/api/winrt/microsoft.ui.xaml.controls.image
approved-by: ""
approved-date: ""
---

# ImageFigure

## Overview

`ImageFigure` draws one image with an optional caption inside a `figure` element. It follows the "Image" card in the ADH Sites elements mockup (the source comment names `docs/planning/2026-12-01-adh-sites-checklist-mockups/elements.html` and its `.imgph` class). The image loads lazily and decodes asynchronously. When `src` is absent, or the image fails to load, a striped "Image unavailable" box at the mockup's 150px height takes its place, so a missing file never collapses the layout or shows the browser's broken-image glyph. The source comment states the intent; a new `src` gets a fresh attempt after an earlier failure. The site renderer's image element adapter (`packages/web/packages/site-renderer/src/elements/media.tsx`) is the caller: it passes `src` as undefined for a refused or unknown file, which routes to the placeholder. The module is a client component (`"use client"`).

## Behavioral Requirements

- **render-figure**: The component MUST render a `figure` element carrying `data-slot` of `image-figure`.
- **zero-figure-margin**: The `figure` MUST carry the class `m-0`, which removes the browser's default figure margin.
- **merge-class-name**: The component MUST merge a caller `className` onto the `figure` together with `m-0`.
- **render-image-when-available**: When `src` is a non-empty string and the image has not failed, the component MUST render an `img` whose `src` is the given `src`.
- **image-alt-text**: The `img` MUST carry `alt` equal to the `alt` prop.
- **lazy-loading**: The `img` MUST carry `loading` of `lazy`.
- **async-decoding**: The `img` MUST carry `decoding` of `async`.
- **responsive-image**: The `img` MUST be drawn as a block that scales its height automatically and never exceeds the width of its container (`block`, `h-auto`, `max-w-full`).
- **placeholder-when-no-src**: When `src` is absent or an empty string, the component MUST render the unavailable box and MUST NOT render an `img`.
- **placeholder-on-load-error**: When the `img` fires an error event, the component MUST replace it with the unavailable box.
- **retry-on-new-src**: When `src` changes, the component MUST attempt the new `src` on the first render after the change; the failed state is derived from the `src` that failed, never reset in an effect.
- **placeholder-height**: The unavailable box MUST be 150px tall.
- **placeholder-role**: The unavailable box MUST carry `role` of `img` and `aria-label` equal to the `alt` prop, and MUST carry `data-slot` of `image-figure-unavailable`.
- **placeholder-text-hidden**: The visible text "Image unavailable" inside the box MUST be hidden from assistive technology (`aria-hidden`).
- **placeholder-stripes**: The unavailable box MUST be painted with a repeating 135 degree stripe of `--color-apt-surface` and `--color-apt-surface-2`, each 10px wide.
- **caption-when-present**: When `caption` is truthy, the component MUST render a `figcaption` containing it, after the image or box.
- **no-caption-when-falsy**: When `caption` is absent, an empty string or otherwise falsy, the component MUST NOT render a `figcaption`.
- **caption-rich-content**: The `caption` MAY be any renderable React node, not only a string.
- **load-as-client-module**: The module MUST be marked `"use client"`. This is verified by a static check for the directive at the top of `image-figure.tsx`, not by a runtime test vector.

## Appearance

- **Corner radius**: 8px on both the image and the unavailable box (`rounded-lg`).
- **Padding**: None on the figure. The caption sits 6px below the image (`mt-1.5`).
- **Font**: The caption and the placeholder text are 12px (`text-xs`); weight is not set.
- **Background**: The image has none. The unavailable box shows a 135 degree repeating gradient alternating `--color-apt-surface` and `--color-apt-surface-2` in 10px bands.
- **Foreground/Text**: `text-apt-text-dim` for both the caption and the "Image unavailable" text.
- **Border**: 1px solid `border-apt-border` on the image and on the unavailable box.
- **Shadow**: None.
- **Min/Max size**: The image is at most the container width with automatic height. The unavailable box is exactly 150px tall and fills the container width; its text is centred horizontally and vertically.

## States

| State | Appearance change |
|-------|------------------|
| Default | The image, or the unavailable box when `src` is absent, with the caption below when given. |
| Loading | The browser's own lazy loading; the component draws no placeholder while the image is in flight. |
| Failed | After an error event the image is replaced by the unavailable box; the caption stays. |
| Retrying | A changed `src` no longer matches the `src` that failed, so the image is attempted again on the same render. |
| Pressed | Not applicable: the component is not interactive. |
| Disabled | Not applicable: the component is not interactive. |
| Focused | Not applicable: the component is not focusable. |

## Accessibility

- **Role/trait**: The `figure` element carries the native figure semantics and its `figcaption` is the figure's caption. The image is an `img`; the unavailable box takes `role` of `img` so it is announced as an image.
- **Label requirements**: `alt` is a required prop. It is the image's alternative text and also the `aria-label` of the unavailable box, so the figure keeps its name when the file is missing.
- **Announce state changes**: Not applicable: the swap from image to box is silent and uses no live region. The box's visible text is `aria-hidden`, so assistive technology reads only the `alt` label.
- **Minimum tap target**: Not applicable: the component is not interactive.
- **contrast**: NEEDS REVIEW: Not implemented in source. The caption and the placeholder text use `text-apt-text-dim` on the page background and on the striped surface tokens, and the source asserts no contrast ratio. A measurement of the resolved token values in each theme against the 4.5:1 text threshold of WCAG 2.1 would settle it.

## Conformance Test Vectors

The suite beside the source is the `ImageFigure` group in `site-elements-a.test.tsx` (`packages/web/packages/ui/src/__tests__/site-elements-a.test.tsx`); vectors derived from it name its tests. The remaining vectors are derived from the source and have no test yet.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| image-figure-001 | render-image-when-available, image-alt-text, lazy-loading, async-decoding, caption-when-present | Render with `src` of `/files/run.png`, `alt` of `Run diagram`, `caption` of `Five phases` (test "renders a lazy image and a caption") | The image found by alt text `Run diagram` has `src` `/files/run.png`, `loading` `lazy` and `decoding` `async`; a `figcaption` has the text `Five phases` |
| image-figure-002 | placeholder-when-no-src, placeholder-role, placeholder-height | Render with `alt` of `Run diagram` and no `src` (test "shows the unavailable box when there is no src") | No `img` element exists; the box with `data-slot` `image-figure-unavailable` has `role` `img`, `aria-label` `Run diagram` and class `h-[150px]` |
| image-figure-003 | placeholder-on-load-error | Render with `src` of `/missing.png` and `alt` of `Missing`; fire an error event on the `img` (test "swaps to the unavailable box when the image fails to load") | No `img` element exists and the unavailable box is present |
| image-figure-004 | placeholder-when-no-src | Render with `src` of the empty string and `alt` of `Empty` | No `img` element exists and the unavailable box is present |
| image-figure-005 | no-caption-when-falsy | Render with `src` of `/a.png`, `alt` of `A`, and no `caption` | No `figcaption` element exists |
| image-figure-006 | no-caption-when-falsy | Render with `src` of `/a.png`, `alt` of `A`, and `caption` of the empty string | No `figcaption` element exists |
| image-figure-007 | caption-when-present, caption-rich-content | Render with no `src`, `alt` of `A`, and `caption` of an element containing the text `Note` | The unavailable box is present and a `figcaption` contains the element with the text `Note` |
| image-figure-008 | retry-on-new-src | Render with `src` of `/missing.png`; fire an error event on the `img`; rerender with `src` of `/found.png` | After the rerender the `img` is present with `src` `/found.png` and the unavailable box is gone |
| image-figure-009 | render-figure, zero-figure-margin, merge-class-name | Render with `className` of `ml-4` | The element with `data-slot` `image-figure` is a `figure` with classes `m-0` and `ml-4` |
| image-figure-010 | responsive-image | Render with `src` of `/a.png` and `alt` of `A` | The `img` carries classes `block`, `h-auto` and `max-w-full` |
| image-figure-011 | placeholder-text-hidden, placeholder-stripes | Render with no `src` and `alt` of `A` | The text `Image unavailable` sits in an element with `aria-hidden` of `true`; the box class list holds the repeating 135 degree gradient |

## Edge Cases

- **Null and empty input**: An absent `src` and an empty `src` MUST both render the unavailable box and no `img`, because the component tests `src` for truthiness. An absent or empty `caption` MUST render no `figcaption`. An empty `alt` is accepted by the type; the `img` then has empty alternative text and the box has an empty `aria-label`.
- **Boundary values**: The unavailable box is exactly 150px tall at any container width; the image has no fixed height and takes its natural aspect ratio at up to the container width.
- **Failure on src change**: The component stores the `src` that failed, not a bare flag, and derives the failed state by comparing it with the current `src`. A changed `src` is therefore attempted on the very first render after the change, with no frame showing a stale unavailable box. Changing back to a `src` that failed before, with no other failure in between, shows the box again without a new attempt.
- **Repeated failure**: An error event on a new `src` after a retry sets the failed state again and shows the box. The source has no retry limit because it has no retry: one attempt per `src`.
- **Concurrent access**: The component holds one boolean of state and has no shared state. While an image has not failed, a changed `src` reuses the same `img` element, so a late error event from the previous request can still set the failed state after the new `src` is applied; the component does not guard against it. No other concurrent case applies.
- **Error states**: A failed load MUST show the unavailable box; the component renders no error text beyond "Image unavailable" and logs nothing.
- **Offline or disconnected state**: With the network unavailable the image fails and the component MUST end on the unavailable box, with no retry until `src` changes.
- **Failure before hydration**: NEEDS REVIEW: Not implemented in source. The `img` is rendered on the server with the `onError` handler attached only at hydration, so an error that fires before hydration is never delivered, and the component keeps its failed-free state while the browser shows its own broken-image glyph. The sibling `Favicon` component re-checks `complete` and `naturalWidth` after mount for this case; whether `ImageFigure` should do the same is for the component owner to settle by testing a server-rendered missing file.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `src` | `string` | none | The image URL. Absent means the file is not available and the unavailable box is drawn. |
| `alt` | `string` | required | Alternative text for the image; also the `aria-label` of the unavailable box. |
| `caption` | `ReactNode` | none | Content of the `figcaption`; nothing is drawn when falsy. |
| `className` | `string` | none | Extra classes merged onto the `figure`. |

## Deep Linking

Not applicable: the component has no URL routing; it only displays the address it is given.

## Localization

- **Image unavailable**: The visible placeholder text "Image unavailable" is a fixed English literal in the source with no string key or translation hook. The alternative text and caption come from the caller.

## Accessibility Options

Not applicable: the component has no animation of its own and responds to no accessibility display option. Colors come from `apt` theme tokens that the host theme resolves.

## Feature Flags

Not applicable: the component has no feature flag logic.

## Analytics

Not applicable: the component performs no analytics tracking.

## Privacy

- **Data collected**: None by the component.
- **Storage**: None. The browser's image cache applies.
- **Transmission**: The browser requests the image from whatever URL `src` holds; the component does not choose or alter it. The site renderer adapter passes the URL that `resolveFileRef` returns: a site file mapped through its file table, or a reference that passed `isSafeFileRef` and is an `https:` URL, passed as is.
- **Retention**: None.

## Logging

Not applicable: the component performs no logging.

## Platform Notes

- **SwiftUI**: Start with `AsyncImage(url:)` inside a `VStack(alignment: .leading, spacing: 6)` with a `Text` caption in `.caption` font. Switch on the `AsyncImage` phase: `.success` shows the image resizable with `scaledToFit`, `.failure` and a nil URL show a placeholder `RoundedRectangle(cornerRadius: 8)` with a 150pt frame, a hairline `strokeBorder`, and an `.accessibilityLabel` of the alt text. Differs from the source: `AsyncImage` loads when the view appears and restarts on a changed URL on its own, so the remembered failed `src` has no equivalent, and a striped fill needs a `Canvas` or tiled image.
- **Compose**: Start with Coil's `SubcomposeAsyncImage` in a `Column`, with `error` and a null-model branch both drawing a `Box` of `Modifier.height(150.dp)` clipped to `RoundedCornerShape(8.dp)` with a border, and `contentDescription` set to the alt text on both the image and the box through `semantics`. Differs from the source: Coil replaces the browser image cache and starts the request when the composable enters composition rather than through a lazy attribute, and the stripes need a `drawBehind` brush.
- **React/Web**: `packages/web/packages/ui/src/components/image-figure.tsx` is the implementation: a `useState` holding the `src` that failed, from which the failed state is derived by comparison with the current `src` (no effect), an `img` with `onError`, and a `div` with `role` of `img` as the placeholder. The tests are the `ImageFigure` group in `packages/web/packages/ui/src/__tests__/site-elements-a.test.tsx`, and the site renderer adapter in `packages/web/packages/site-renderer/src/elements/media.tsx` is the one caller.
- **AppKit / UIKit**: Start with `NSImageView` (macOS) or `UIImageView` (iOS) in a vertical `NSStackView` or `UIStackView` with a caption label, loading `src` through `URLSession` and swapping in a 150pt tall placeholder view with `cornerRadius` of 8 and a 1pt `borderColor` on a failed or missing response. Set `setAccessibilityLabel` or `accessibilityLabel` to the alt text and the image trait on the placeholder (`accessibilityTraits` of `.image` on iOS, an image role through `setAccessibilityRole` on macOS). Differs from the source: the failure arrives in the session callback, so there is no pre-load case, and the stripes need a `CAGradientLayer` or a pattern color.
- **WinUI 3**: Start with a `UserControl` holding a vertical `StackPanel` with an `Image` and a `TextBlock` caption (`FontSize="12"`, `Margin="0,6,0,0"`, `Visibility` bound to whether the caption is non-empty). Set `Image.Source` to a `BitmapImage` created from `src`, handle `Image.ImageFailed` to set an `IsFailed` property, and show a placeholder `Border` of `Height="150"` and `CornerRadius="8"` in the same `Grid` cell, toggling `Visibility` between the two on `IsFailed` or a null `src`. Paint the stripes with a `LinearGradientBrush` using `SpreadMethod="Repeat"` and a start and end point set for 135 degrees, or a tiled `ImageBrush`, in `ThemeResource` colors for the surface tokens. Set `AutomationProperties.Name` on the `Image` and on the placeholder to the alt text, and `AutomationProperties.AccessibilityView="Raw"` on the placeholder's inner text so it is not announced twice. Reset `IsFailed` when `src` changes, which the source achieves by remembering the failed `src`. Differs from the source: `BitmapImage` has no lazy loading attribute, so deferral relies on `ItemsRepeater` virtualization or `BitmapImage.CreateOptions="DelayCreation"`, and `Image.Stretch="Uniform"` with `MaxWidth` bound to the container gives the responsive width.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/components/image-figure.tsx` | confirmed (1.0.1) |

## Design Decisions

- **Decision**: Draw a fixed-height striped placeholder instead of leaving the image's space empty or showing the broken-image glyph.
  **Rationale**: The source comment states a missing file never collapses the layout or shows the browser's broken-image glyph, and that 150px is the mockup's height for the box.
  **Approved**: pending

- **Decision**: Give the placeholder `role` of `img` and the alt text as its label, and hide its visible text.
  **Rationale**: The source comment states `alt` "also names the placeholder box"; hiding the visible "Image unavailable" text keeps the figure's name equal to the author's alt text instead of announcing it twice.
  **Approved**: pending

- **Decision**: Remember the `src` that failed and derive the failed state from it, instead of clearing a flag in an effect or keying the component on `src`.
  **Rationale**: The source comment reads "A new src gets a fresh attempt." Deriving the state leaves the figure mounted and attempts a new `src` on its first render, with no stale frame; an effect that reset a flag would show the box for one render (see the failure-on-src-change edge case).
  **Approved**: pending

- **Decision**: Treat an absent `src` the same as a failed load, through one `showImage` test.
  **Rationale**: The `src` doc comment states "Absent means the file is not available", and the site renderer adapter relies on it by passing no `src` for a refused or unknown file.
  **Approved**: pending

- **Decision**: Load lazily and decode asynchronously.
  **Rationale**: The source comment calls the image "lazily loaded"; asynchronous decoding keeps large images off the main thread. The source states no reason beyond the attributes themselves.
  **Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-load-large-data-lazily ([adc.guideline.implementing.ui.data-display](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/704fef7e-0e8d-480c-8019-cf84b5fd851b)) | passed | Performance |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | partial | Reliability |

`should-separate-ui-logic-and-data` passes because the component only chooses between the image and the placeholder and leaves the file lookup and URL safety to the caller, which is the site renderer's `resolveFileRef`. `must-unit-test-business-logic` is partial because the three tests beside the source cover image-figure-001 through image-figure-003, and vectors 004 through 011 have no test yet. `must-fully-support-screen-readers` passes because `alt` is required and names both the image and the placeholder. `must-meet-wcag-aa-contrast` is partial because no ratio is asserted, as the open question on `contrast` records. `must-load-large-data-lazily` passes because the image carries `loading` of `lazy`. `must-degrade-gracefully` is partial because an absent `src` and a client-side load error both end on the placeholder, but an error before hydration is not caught, as the open question on the failure-before-hydration edge case records.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.1 | 2026-12-01 | Mike Fullerton | Failed state is derived from the src that failed instead of reset in an effect, so a new src is attempted on its first render with no stale placeholder frame. |
