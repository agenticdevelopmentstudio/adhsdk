---
id: 4a2dcdee-4d2a-4f3f-a3a5-d243ec2b799b
title: "SendIcon"
type: ingredient
version: 1.1.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Static SVG icon depicting a send or forward arrow for messaging and action contexts."
platforms:
  - typescript
  - web
tags:
  - icon
  - ui
depends-on: []
related:
  - 0ae70642-28e7-436a-b934-0b445652ac09
references: []
approved-by: ""
approved-date: ""
---

# SendIcon

## Overview

SendIcon is a static, presentation-only SVG icon component that renders a diagonal send/forward arrow. It provides a visual affordance for send, submit, or forward actions in messaging, chat, and form contexts. The component has no interactive behavior, state management, or configuration options.

## Behavioral Requirements

- **render-svg-arrow**: Component MUST render as an SVG element with a `<line>` and a `<polygon>` forming a paper-plane-outline send arrow pointing from lower-left to upper-right (see #appearance/geometry).
- **use-current-color**: Component MUST use `currentColor` for the stroke color, allowing the icon to inherit text color from its parent context.
- **maintain-aspect-ratio**: Component MUST render at a fixed 20×20 size, using a fixed 20×20 `width`/`height` that renders a `0 0 24 24` viewBox, keeping the arrow square and undistorted. The icon does not grow or shrink when its parent container is resized.
- **remain-static**: Component MUST NOT respond to user interaction, state changes, or dynamic updates; it is a static presentation with no event handlers.
- **decorative-hidden**: Component MUST set `aria-hidden="true"` and `focusable="false"` on the `<svg>` so assistive technology skips the purely decorative graphic.
## Appearance

- **Dimensions**: 20×20 pixels (SVG viewBox: 0 0 24 24)
- **Stroke width**: 2 units
- **Stroke linecap**: round
- **Stroke linejoin**: round
- **Fill**: none (stroke only)
- **Stroke color**: currentColor (inherits from parent text color)
- **Geometry**: line from (22, 2) to (11, 13); polygon with points (22, 2), (15, 22), (11, 13), (2, 9), tracing a paper-plane outline (four points, not a filled triangular arrowhead). The source polygon also repeats the first point (22, 2) at the end to close the path; this is harmless, and a conformance diff should treat it as the same shape

## States

Not applicable: SendIcon is a static presentation component with no interactive states. It does not respond to user input, focus, or state changes.

## Accessibility

- **Role**: presentational image; MUST be treated as an icon, not interactive. The markup is `aria-hidden="true"` and `focusable="false"` on the `<svg>`, with no `role` attribute (see **decorative-hidden**).
- **Label requirement**: The component itself MUST NOT have a label or `aria-label`. A containing button or action that uses SendIcon as its visual indicator MUST provide an accessible label for the entire control (e.g., `aria-label="Send message"`).
- **Semantic use**: SendIcon SHOULD be wrapped in a `<button>` or similar interactive control; the label belongs to the wrapper, not the icon itself.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|-----|-------------|-------|----------|
| send-icon-001 | render-svg-arrow | Render component with no props | SVG renders with `<line>` and `<polygon>` elements visible |
| send-icon-002 | use-current-color | Render the component | The `<svg>` has `stroke="currentColor"`, so the computed stroke follows the parent's `color` (in a browser test, `color: red` on the parent yields a red computed `stroke`) |
| send-icon-003 | maintain-aspect-ratio | Render inside a container sized differently than 20×20 (e.g., 40×40) | Icon stays fixed at 20×20 pixels; it does not resize to fill the container, because `width`/`height` are hardcoded on the `<svg>` |
| send-icon-004 | remain-static | Inspect the rendered `<svg>` | No `on*` event-handler attributes are present, no `tabindex` attribute is set, and `pointer-events` is not overridden |
| send-icon-005 | render-svg-arrow, maintain-aspect-ratio | Inspect the rendered `<svg>`'s `viewBox` attribute | `viewBox="0 0 24 24"` — a 24-unit coordinate space rendered into a 20×20 box (`width="20" height="20"`), so the arrow is drawn slightly smaller than its own coordinate grid rather than at 1:1 scale. |
| send-icon-006 | decorative-hidden | Inspect the rendered `<svg>` | `aria-hidden="true"` and `focusable="false"` are present, and no `role` attribute is set |
## Edge Cases

- **Empty or null rendering**: Not applicable. SendIcon is a functional component that always renders; it has no inputs to be null or empty.
- **Container scaling**: When the parent container is sized differently than 20×20, the icon does not resize — it stays fixed at 20×20 because `width` and `height` are hardcoded on the `<svg>` element (see **maintain-aspect-ratio**). A caller needing a different size overrides those attributes directly, or wraps the icon and applies a CSS transform.

## Configuration

Not applicable: SendIcon accepts no configuration options. All visual properties (size, stroke width, color) are fixed or inherited from parent context.

## Deep Linking

Not applicable: SendIcon is a presentation component with no deep linking concerns.

## Localization

Not applicable: SendIcon is a visual icon with no text content to localize.

## Accessibility Options

Not applicable: SendIcon is a static graphical element that does not respond to accessibility display options like Reduce Motion or Increase Contrast.

## Feature Flags

Not applicable: SendIcon has no feature flags or conditional rendering.

## Analytics

Not applicable: SendIcon does not emit events or track user interactions.

## Privacy

Not applicable: SendIcon collects no data.

## Logging

Not applicable: SendIcon performs no logging.

## Platform Notes

- **React/Web**: `SendIcon.tsx` in `packages/web/packages/chat/src/components/` renders a 20×20 SVG with `fill="none"`, `stroke="currentColor"`, and `strokeWidth="2"`. The `<line>` and `<polygon>` geometry follows `#appearance/geometry`. No props or state management.

- **SwiftUI**: Implement using `Image(systemName: "paperplane")` — the outline variant, matching the stroke-only design, not `paperplane.fill`. Size it with `.font(.system(size: 20))` or an explicit `.frame(width: 20, height: 20)`, and leave the foreground style unset so it inherits the surrounding style like `currentColor`. `paperplane` is a different shape from the web polygon; treat that as an accepted deviation, or draw the geometry with a `Path` for an exact match.

- **Compose**: Draw the geometry from `#appearance/geometry` inside a `Canvas` composable using `drawPath`, styled with `Stroke(width = 2.dp, cap = StrokeCap.Round, join = StrokeJoin.Round)`. Use `LocalContentColor.current` directly as the stroke color — there is no `Color.currentColor` analog — so the icon inherits the surrounding content color. Use `Canvas(Modifier.size(20.dp))` to fix the icon's size to match the web dimensions, and scale the 24-unit geometry by 20/24 (or draw in a 24-unit space with a scale transform) so the arrow does not spill past the 20dp box.

- **AppKit / UIKit**: Implement as a custom `UIView` subclass (`NSView` on AppKit) that draws the `#appearance/geometry` path with `UIBezierPath` / `NSBezierPath`. On UIKit, set the stroke color from `tintColor` so the icon inherits the surrounding tint; on AppKit, `NSView` has no `contentTintColor` (only `NSButton` and `NSImageView` do), so expose a `tintColor`-style property on the view, or use `NSColor.labelColor` / `controlAccentColor`. Render at a fixed 20×20 point size to match the web dimensions, scaling the 24-unit geometry by 20/24.

- **WinUI 3**: Implement as a single `<Path>` in XAML with path-markup `Data="M22,2 L11,13 M22,2 L15,22 L11,13 L2,9 Z"` (`<Line>`/`<Polygon>` elements are not valid inside `<Path.Data>`), `StrokeThickness="2"`, `StrokeStartLineCap="Round"`, `StrokeEndLineCap="Round"`, and `StrokeLineJoin="Round"`. Bind `Stroke="{Binding Foreground, RelativeSource={RelativeSource TemplatedParent}}"` (this resolves only inside a `ControlTemplate`; outside one it fails silently, so bind to the parent's `Foreground` with `ElementName` instead) rather than a hard-coded brush like `SystemBaseHighBrush`, so the icon inherits the parent's `Foreground`. Set `Width="20"` and `Height="20"` with `Stretch="Uniform"` to preserve the aspect ratio.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/chat/src/components/SendIcon.tsx` | confirmed (1.1.2) |

## Design Decisions

**Decision**: Render the arrow using `stroke` with `fill="none"`, round line caps, and round line joins, rather than a filled shape.
**Rationale**: A stroked arrow inherits the surrounding color through `currentColor` and matches the outline style of the other icons; the round caps and joins soften the shape.
**Approved**: pending

**Decision**: Fix the icon at 20×20 pixels via explicit `width`/`height` attributes on the `<svg>` (viewBox `0 0 24 24`), rather than exposing a size prop.
**Rationale**: A fixed size matches common icon conventions in web UI and avoids the API surface of a size prop. The tradeoff is that the icon does not automatically grow or shrink with its parent container — a caller needing a different size overrides `width`/`height` directly.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-fully-support-screen-readers` is partial because SendIcon itself supplies no label and relies on a wrapping control to provide one — the reference usage in `ChatInput.tsx` does this correctly with `aria-label="Send"` on its `<button>`. `should-follow-wai-aria-authoring-practices` passes because the `<svg>` in `SendIcon.tsx` sets `aria-hidden="true"` and `focusable="false"`, so assistive technology skips this purely decorative graphic. `should-separate-ui-logic-and-data` passes because `SendIcon.tsx` is a pure, prop-less presentational SVG with no logic at all, and `must-unit-test-business-logic` passes because `SendIcon.test.tsx` covers every vector, send-icon-001 to send-icon-006.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed requirements to subject-only kebab-case; resolved the fixed-size vs. scaling contradiction in favor of the source's fixed dimensions; corrected the geometry description and the SwiftUI, Compose, AppKit/UIKit, and WinUI 3 platform notes; de-duplicated geometry into Appearance; reformatted Design Decisions; added a real Compliance table; linked the related chat-input recipe; removed the untestable color-fallback and dead comment-only accessibility edge cases |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added a fifth Conformance Test Vector row covering the SVG's viewBox/size mismatch. Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: failed). |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Added a decorative-hidden requirement and vector, corrected the aspect-ratio, role, geometry and test-vector wording, trimmed the stroke rationale, and fixed the SwiftUI, Compose, AppKit/UIKit and WinUI 3 platform notes. |
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
