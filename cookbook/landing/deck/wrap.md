---
id: 51d3b1ba-ced7-4c08-8a63-c83094d91299
title: "Wrap"
type: ingredient
version: 1.1.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Layout wrapper that constrains content width while allowing full-width backgrounds on the screen."
platforms:
  - typescript
  - web
tags:
  - layout
  - container
  - landing
  - content-column
depends-on: []
related:
  - 07c437af-a291-4356-bd83-c896bd4facde
  - 05930e64-fa82-49ef-b50d-22d87fa7d182
references: []
approved-by: ""
approved-date: ""
---

# Wrap

## Overview

Wrap is a presentational layout component that renders a `div` element containing child content. It applies a consistent CSS class (`lp-wrap`) and optionally accepts additional CSS classes, filtering out falsy values. The component enables a screen ([adhsdk.ingredient.landing.deck.screen](cookbook:07c437af-a291-4356-bd83-c896bd4facde)) to paint edge-to-edge while constraining the logical content to a single centered column.

## Behavioral Requirements

- **render-children**: Component MUST render all child elements unchanged.
- **apply-lp-wrap-class**: Component MUST apply the class `lp-wrap` to the rendered div element.
- **class-composition**: Component MUST combine `lp-wrap` with an optional `className` prop, filtering out falsy values and joining the result with a space separator.
- **constrains-width**: Component MUST constrain its content to the width derived in `#appearance`: the smaller of the available width minus the fixed gutter and the `--lp-measure` custom property.
- **centers-horizontally**: Component MUST center itself horizontally within its containing block via `margin-inline: auto`.

## Appearance

Wrap itself accepts no appearance-related props, but it is not stylistically inert: it ships the `.lp-wrap` class as part of the landing package's own stylesheet, not the consuming application's. The rule lives in `.lp-wrap`, in the landing package's `base.css`:

```css
.lp-wrap {
  width: min(100% - 2.5rem, var(--lp-measure, 70rem));
  margin-inline: auto;
}
```

This caps content width at the smaller of two values — the available width minus a `2.5rem` gutter (`100% - 2.5rem`), or the `--lp-measure` custom property (default `70rem`) at its full value, never `--lp-measure` minus the gutter — and centers it horizontally with `margin-inline: auto`. `margin-inline: auto` splits whatever space is left outside the computed width evenly between the two sides. Only when the gutter branch is binding (the container is narrower than `--lp-measure + 2.5rem`) does that split work out to `1.25rem` per side; when `--lp-measure` is the binding branch instead, the per-side margin is `(available width - --lp-measure) / 2`, unrelated to the `2.5rem` figure.

## States

Not applicable: Wrap is a static, non-interactive container with no state-dependent behavior.

## Accessibility

Not applicable: Wrap is a transparent layout container that passes all content through to the DOM. Accessibility roles and labels are determined by the child elements it contains, not by Wrap itself.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| wrap-001 | render-children | `<Wrap><span>Hello</span></Wrap>` | Rendered output includes `<span>Hello</span>` |
| wrap-002 | apply-lp-wrap-class | `<Wrap><div></div></Wrap>` | Rendered div has class `lp-wrap` |
| wrap-003 | class-composition | `<Wrap className={undefined}><div></div></Wrap>` | Rendered div has only the `lp-wrap` class, no `undefined` token in the class attribute |
| wrap-004 | class-composition | `<Wrap className=""><div></div></Wrap>` | Rendered div has only the `lp-wrap` class |
| wrap-005 | class-composition | `<Wrap className="custom"><div></div></Wrap>` | Class attribute reads exactly `lp-wrap custom` |
| wrap-006 | constrains-width | Browser/Playwright vector (jsdom cannot compute layout): `<Wrap><div></div></Wrap>` rendered in a 1200px-wide block with `--lp-measure` unset | Computed width is `min(100% - 2.5rem, 70rem)` — `70rem` (1120px at a 16px root) rather than the full 1200px |
| wrap-007 | centers-horizontally | Browser/Playwright vector (jsdom cannot compute layout): `<Wrap><div></div></Wrap>` rendered in a block wider than `--lp-measure` | Computed `margin-inline-start` equals computed `margin-inline-end` |
| wrap-008 | edge case: empty children | `<Wrap />`, then `<Wrap>{null}</Wrap>` | Each renders an empty `div.lp-wrap` with no child nodes |
## Edge Cases

- **Empty children**: Wrap MUST render an empty div when children is undefined, null, or an empty array. The `lp-wrap` class is still applied.
- **Undefined or empty-string className**: TypeScript's `className?: string` signature restricts the prop to `string | undefined`, so only these two falsy shapes can reach `.filter(Boolean)`; both are dropped, leaving only `lp-wrap` (see `#requirements/class-composition`).
- **Direct child of a non-centered Screen**: When Wrap is a direct child of `.lp-screen` (excluding `.lp-screen--center`) of the Screen ingredient ([adhsdk.ingredient.landing.deck.screen](cookbook:07c437af-a291-4356-bd83-c896bd4facde)), it additionally receives `min-height: max(0px, calc(100vh / 3 - var(--lp-screen-pad-top, clamp(5.5rem, 14svh, 9rem))))` and `align-content: safe center` (the `.lp-screen:not(.lp-screen--center) > .lp-wrap` rule). This is Screen's rule reaching into its Wrap child, not a property of Wrap in isolation. The `safe` keyword falls back to start alignment when the content is taller than that band, so overflow pushes content down into view rather than up and out of reach behind the fixed header.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `--lp-measure` | CSS custom property (length) | `70rem` | Maximum content width Wrap caps its children at. |
| gutter | fixed, not configurable | `2.5rem` | Total gutter across both sides, subtracted once as derived in `#appearance`. |

## Deep Linking

Not applicable: Wrap is a layout container with no semantic URL representation or deep-linking capability.

## Localization

Not applicable: Wrap contains no user-facing strings or localization concerns.

## Accessibility Options

Not applicable: Wrap is a transparent container that does not respond to accessibility display options.

## Feature Flags

Not applicable: Wrap is a foundational layout component with no feature flag gates.

## Analytics

Not applicable: Wrap is a non-interactive container that produces no user interaction events.

## Privacy

Not applicable: Wrap does not collect, store, or transmit any data.

## Logging

Not applicable: Wrap is a simple presentational component with no noteworthy lifecycle or state change events to log.

## Platform Notes

- **SwiftUI**: read the available width via `GeometryReader`, compute `min(proposedWidth - gutter, measure)` (mirroring `#requirements/constrains-width`), with `@ScaledMetric var gutter = 40` so it scales with type size, and apply that as an explicit `.frame(width:)` centered with `.frame(maxWidth: .infinity, alignment: .center)`. A separate `.frame(maxWidth: measure).padding(.horizontal)` applies the gutter inside the measure cap instead of choosing the smaller of the two, and does not reproduce the source's behavior.
- **Compose**: compute `min(constraints.maxWidth - gutterPx, measurePx)` (with `gutterPx` converted from a `2.5.rem`-equivalent `sp` value so it scales with font size) in a custom `Layout` (or `Modifier.layout`) and constrain the child to that computed width before centering. `Modifier.widthIn(max = measure).padding(horizontal = gutter)` applies the gutter inside the measure cap rather than choosing between the two alternatives, and does not reproduce the source's behavior.
- **React/Web**: React functional component. Accepts `children: ReactNode` and `className?: string`, combined via `['lp-wrap', className].filter(Boolean).join(' ')`. Width and centering come from the `.lp-wrap` rule derived in `#appearance`.
- **AppKit / UIKit**: constrain the content to an explicit width constraint computed as `min(superview width - gutter, measure)`, with the gutter derived from a font-relative value such as `UIFontMetrics.scaledValue(for: 40)` (on AppKit, scale it from the system font size), centered in its superview, rather than subclassing `NSView` / `UIView`. A fixed readable-width constraint plus separate edge insets has the same mismatch as the SwiftUI/Compose notes above.
- **WinUI 3**: bind `MaxWidth` to a value computed as `Math.Min(availableWidth - gutter, measure)` (mirroring `#requirements/constrains-width`), with the gutter scaled from the text scale factor (`UISettings.TextScaleFactor`) applied to 40, `HorizontalAlignment="Center"`. A static `MaxWidth` set to `measure` plus a separate fixed `Padding` for the gutter applies the gutter inside the cap instead of choosing the smaller of the two, and does not reproduce the source's behavior. Wrap holds one content tree, not a collection, so no `VisualStateManager` or visibility converters are needed.
## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/landing/src/deck/Wrap.tsx` | confirmed (1.1.2) |

## Design Decisions

**Decision**: Compose the div's class list with `['lp-wrap', className].filter(Boolean).join(' ')` rather than a conditional ternary.
**Rationale**: `.filter(Boolean)` handles `className` being `undefined` or an empty string uniformly, without an explicit type guard, even though the `className?: string` signature already restricts the prop to those two falsy shapes at compile time.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

The first two rest on the `.lp-wrap` rule in `base.css`: the cap and gutter are expressed in `rem`, so they scale with root font-size / type-size settings on web (the native notes express the gutter as a scaled metric for the same reason), and Wrap renders a plain `div` with no ARIA roles or attributes of its own to misuse. `should-separate-ui-logic-and-data` passes because `Wrap.tsx` itself holds no width/gutter logic at all — it only joins class names — and that logic lives entirely in the `.lp-wrap` CSS rule. `must-unit-test-business-logic` is partial: `deck.test.tsx` covers wrap-001 to 005 and wrap-008, and skips wrap-006 and wrap-007 because the `min()` cap-vs-gutter width and the symmetric auto margins are computed layout, which jsdom does not do; they can only be verified by reading the stylesheet or in a real browser.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Kept the width derivation once in Appearance with other sections pointing to it, scaled the native gutter for dynamic type, linked Screen, completed the Screen rule snippet, added the empty-children vector, marked layout vectors browser-only, dropped source paths, and renamed and reordered Platform Notes with React/Web. |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Fixed gutter/measure min() math (total not per-side); dropped source line-number citations. |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed requirements to subject-only kebab-case and merged the className ones into class-composition; added constrains-width and centers-horizontally with vectors; corrected Appearance to cite the package stylesheet; documented --lp-measure and the gutter under Configuration; fixed Platform Notes for SwiftUI, Compose, AppKit/UIKit, and WinUI 3; reformatted Design Decisions and replaced Compliance with a checks table; added tags, related entries, and the Screen band/safe-center edge case |
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation |
