---
id: ba2377b1-f831-4ef8-bf2c-d8393e5eb2c1
title: "Status Pill"
type: ingredient
version: 1.1.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A small pill-shaped badge displaying a status label, optionally accented to highlight a free tier or special status."
platforms:
  - typescript
  - web
tags:
  - status
  - badge
  - indicator
depends-on: []
related:
  - 2cfe57f0-cdd4-4723-a6e0-2ce4f136ce7f
references: []
approved-by: ""
approved-date: ""
---

# Status Pill

## Overview

StatusPill is a small, presentational pill-shaped label. It accepts arbitrary children as its status text and an optional `free` boolean prop that switches on an accented style — a distinct border color over a dimmed background — to make one status stand out from the rest. Per the source comment, it backs two call sites that deliberately share this same pill shape: a `Hero`'s shipping status and a `Chips` list of model providers, where `free` (a legacy name that now simply means "accented", whatever the item is) marks the one item that should read as accented.

## Behavioral Requirements

- **accept-children**: Component MUST accept and render any `ReactNode` as children content.
- **base-style**: Component MUST render the root element in the pill's base style (see #appearance). The React/Web implementation applies this via the `lp-status` CSS class.
- **accent-style**: When the `free` prop is explicitly `true`, the component MUST render the accented style — a distinct border color over a dimmed background (see #appearance). The React/Web implementation applies this by adding the `lp-status--free` CSS class alongside `lp-status`.
- **accent-opt-in**: When the `free` prop is absent or falsy, the component MUST NOT render the accented style; accenting is opt-in, never the default.
- **status-conveyed-by-text**: The status MUST be conveyed by the children text content; the accented border and background are supplementary and MUST NOT be the only way the status is communicated.

## Appearance

- **Corner radius**: `border-radius: 99px` (fully rounded pill).
- **Padding**: `0.32rem` vertical × `0.6rem` horizontal.
- **Font**: weight 600, size `0.62rem`, line-height 1, `var(--lp-font-mono, ui-monospace, "SF Mono", monospace)`; `letter-spacing: 0.16em`; `text-transform: uppercase` (locale-sensitive — see #localization).
- **Background**: transparent by default; `var(--lp-accent-dim, rgba(216, 216, 216, 0.14))` when `free={true}`.
- **Border**: `1px solid var(--lp-hairline, rgba(216, 216, 216, 0.18))` by default; border color becomes `var(--lp-status-free-border, rgba(216, 216, 216, 0.5))` when `free={true}`.
- **Foreground/Text**: `var(--lp-accent, #9a9a9a)` by default; `var(--lp-accent-bright, #d8d8d8)` when `free={true}`.
- **Shadow**: None.
- **Min/Max size**: No explicit min/max; `white-space: nowrap` prevents children from wrapping (see the long-text edge case below), so width grows with content and height follows the font's line box plus padding.

## States

| State | Appearance change |
|-------|------------------|
| Default | Base `lp-status` styling: `--lp-hairline` border, `--lp-accent` text, transparent background |
| Free (`free={true}`) | Adds `lp-status--free`: `--lp-status-free-border` border, `--lp-accent-dim` background, `--lp-accent-bright` text |

## Accessibility

StatusPill has no interactive behavior of its own, so `screen-reader-support`, `keyboard-navigable`, and `focus-management` do not apply. It renders as a `<p>` element, which carries paragraph (block-level) semantics rather than being semantically neutral, so it has nesting limits (see #edge-cases/nesting-inside-inline-only-content). The status itself MUST be legible from the children text alone (see #requirements/status-conveyed-by-text): the accented border and background are supplementary. The containing context remains responsible for heading hierarchy or ARIA roles if the status conveys structural meaning.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| status-pill-001 | accept-children | `<StatusPill>Active</StatusPill>` | Component renders the text "Active" within the pill |
| status-pill-002 | base-style | `<StatusPill>Free</StatusPill>` | Root element has CSS class `lp-status` |
| status-pill-003 | accent-style | `<StatusPill free={true}>Free Plan</StatusPill>` | Root element has both classes `lp-status` and `lp-status--free`, giving it `border-color: var(--lp-status-free-border)` and `background: var(--lp-accent-dim)` |
| status-pill-004 | accent-opt-in | `<StatusPill>Standard</StatusPill>` | Root element has class `lp-status` only; `lp-status--free` is absent |
| status-pill-005 | accent-opt-in | `<StatusPill free={false}>Standard</StatusPill>` | Root element has class `lp-status` only; `lp-status--free` is absent |
| status-pill-006 | status-conveyed-by-text | `<StatusPill free={true}>Free Plan</StatusPill>` | The rendered text content reads "Free Plan" regardless of the `free`-driven border and background (this vector checks the text content only, not the appearance with color and border removed) |

| status-pill-007 | base-style | `<StatusPill>A very long status text</StatusPill>` in a narrow container | Computed style has `white-space: nowrap`; the text stays on one line and overflows the container |
## Edge Cases

- **Long or non-wrapping text**: The base style sets `white-space: nowrap` (see #appearance), so the component MUST NOT wrap children onto multiple lines; long content overflows its container instead, and the parent SHOULD size or scroll to accommodate it.
- **Nesting inside inline-only content**: The component always renders a `<p>` element (see #accessibility). The component MUST NOT be nested inside another `<p>`, a `<button>`, or other elements that only accept inline content, since that produces invalid HTML. CSS (such as overriding `display`) does not change what HTML nesting is valid, and the component has no `as` or element prop, so callers MUST NOT place it in phrasing-only content and SHOULD place it in block-level content.
- **`free` prop omitted**: When `free` is not provided, the component MUST behave identically to `free={false}` (see #requirements/accent-opt-in).

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| children | ReactNode | required | Content to render inside the pill |
| free | boolean \| undefined | undefined | When `true`, renders the accented style (see **accent-style**) via the `lp-status--free` class |

## Deep Linking

Not applicable: StatusPill is a presentational component with no navigation or deep-link behavior.

## Localization

The base style applies `text-transform: uppercase` to the children text (see **Appearance**). Casing transforms are locale-sensitive — uppercasing is not a no-op in every language (for example, Turkish's dotted/dotless I, or scripts with no case distinction at all) — so text rendered through StatusPill is always forced to uppercase by CSS regardless of the caller's locale; the component performs no locale-aware casing conversion of its own. Callers translating the children text should also expect longer translations to overflow rather than adapt, since the component neither wraps nor truncates (`white-space: nowrap`; see `text-expansion-tolerance` in **Compliance**).

## Accessibility Options

Not applicable: StatusPill has no interactive states or motion, and is a presentational wrapper only.

## Feature Flags

Not applicable: No feature flag behavior is implemented in the source.

## Analytics

Not applicable: StatusPill does not emit analytics events; event tracking is the responsibility of the parent component.

## Privacy

Not applicable: StatusPill does not collect, store, or transmit data.

## Logging

Not applicable: No logging is implemented in the source.

## Platform Notes

- **React/Web**: Component is defined in `packages/web/packages/landing/src/blocks/StatusPill.tsx`. Renders a `<p>` element with conditional CSS class application via `['lp-status', free === true ? 'lp-status--free' : ''].filter(Boolean).join(' ')`. Props are `children: ReactNode` and optional `free?: boolean`. Base and accent styling live in the `lp-status` / `lp-status--free` rules in `blocks.css` (see #appearance).

- **SwiftUI**: Implement as `Text` inside a pill shape. Do not clip with `.clipShape(Capsule())`, since that also clips the border stroke; instead apply `.background(Capsule().fill(backgroundColor))` and `.overlay(Capsule().stroke(borderColor, lineWidth: 1))`, switching `backgroundColor`/`borderColor` on an `isFree: Bool` parameter. Match font, letter-spacing, and uppercase casing to the source tokens (see #localization for the uppercase caveat). Use fixed fallback colors, not `--lp-*` variables, which do not exist natively: default border `rgba(216, 216, 216, 0.18)`, text `#9a9a9a`; accent border `rgba(216, 216, 216, 0.5)`, fill `rgba(216, 216, 216, 0.14)`, text `#d8d8d8`; padding `0.32rem × 0.6rem`. Use a scalable text style (for example `.caption2` with a monospaced design) so Dynamic Type applies.

- **Compose**: Implement using a `Text` composable inside a `Box` or `Surface`. Apply the pill shape via `shape = RoundedCornerShape(percent = 50)`, and switch the `background()`/`border()` colors on a Boolean `free` parameter, matching the source's default vs. accent tokens. Natively there are no `--lp-*` variables, so use the fallback values: default border `Color(0x2DD8D8D8)`, text `#9a9a9a`; accent border `Color(0x80D8D8D8)`, fill `Color(0x24D8D8D8)`, text `#d8d8d8`; padding `0.32rem × 0.6rem` (about 5dp × 10dp). Set the text size in `sp` (about `10.sp`) so system font scaling applies.

- **AppKit / UIKit**: Implement as a `UILabel` (UIKit) or `NSTextField` (AppKit) inside a small container view that draws the pill's background and border. Apply the pill shape via `layer.cornerRadius = bounds.height / 2`, and recompute it whenever the view resizes (in `layoutSubviews()` on UIKit, `layout()` on AppKit), or the radius goes stale. On AppKit, set `wantsLayer = true` first, since `layer` is nil otherwise. Switch the border/background colors on an `isFree` property, using the fallback values rather than `--lp-*` variables: default border `rgba(216, 216, 216, 0.18)`, text `#9a9a9a`; accent border `rgba(216, 216, 216, 0.5)`, fill `rgba(216, 216, 216, 0.14)`, text `#d8d8d8`. Use a text style (`preferredFont(forTextStyle:)`) so the text scales with system settings.

- **WinUI 3**: Implement as a `TextBlock` inside a `Border`. Set `CornerRadius` to half the rendered height (not a fixed value) so the shape stays a pill at any size, and update it in the `SizeChanged` handler so it does not go stale, and use `Border.Padding` — not `Margin` — to reproduce the `0.32rem × 0.6rem` padding. Switch `Background` and `BorderBrush` on a `Free` dependency property, using the fallback colors (default border `#2DD8D8D8`, text `#9A9A9A`; accent border `#80D8D8D8`, fill `#24D8D8D8`, text `#D8D8D8`) because the `--lp-*` variables do not exist natively. Use a theme text style rather than a fixed `FontSize` so system text scaling applies. Leave `HorizontalAlignment`/`VerticalAlignment` to the parent layout rather than fixing them on the pill itself.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/landing/src/blocks/StatusPill.tsx` | confirmed (1.1.2) |

## Design Decisions

**Decision**: Render the root as a `<p>` element rather than `<span>` or `<div>`.
**Rationale**: Trades semantic neutrality for a block-level default; the component has no element prop, so callers place it in block-level content and never inside a `<p>`, `<button>` or other phrasing-only element.
**Approved**: pending

**Decision**: `free` defaults to `undefined` (falsy) rather than requiring an explicit value.
**Rationale**: Lets the common case (`<StatusPill>Active</StatusPill>`) skip passing `free={false}`.
**Approved**: pending

**Decision**: Build the class list with `['lp-status', free === true ? 'lp-status--free' : ''].filter(Boolean).join(' ')` instead of a class-name utility library.
**Rationale**: One conditional class does not justify a dependency; the filter-and-join pattern keeps the component dependency-free.
**Approved**: pending

**Decision**: Keep the prop named `free` rather than a neutral name such as `accent` or `variant`.
**Rationale**: The source docstring documents `free` as marking "the one status that gets the accented treatment". The name began as a free-tier marker, but the Hero status and the `Chips` provider list use the same prop to accent any one item, so `free` is now a legacy name for "accented". Renaming it would break callers for no behavioral gain; read `free` as "accented" everywhere, as the Overview does.
**Approved**: pending

**Decision**: Keep StatusPill separate from `badge` ([adhsdk.ingredient.ui.controls.badge](cookbook:2cfe57f0-cdd4-4723-a6e0-2ce4f136ce7f)) rather than folding it in as a variant.
**Rationale**: The two differ in root element (block `<p>` here vs. inline `<span>` in badge), token namespace (`--lp-*` landing tokens vs. badge's own tokens), and variant model (one binary accent here vs. badge's six tone variants); merging them would mean badge's `<span>` consumers inherit a block element, or StatusPill's callers inherit six unrelated tones.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

- must-meet-wcag-aa-contrast partial: with the fallback colors, the default text `#9a9a9a` on the `--lp-ground` fallback `#101010` is 6.76:1 (6.06:1 on `--lp-raise` `#1c1c1c`), and the accented text `#d8d8d8` is 13.35:1 on `#101010`; both pass WCAG AA for normal text. The status stays partial because the real background and the `--lp-*` values come from the host theme, and the 0.62rem uppercase size is small.
- should-use-dynamic-type-throughout partial: `blocks.css` uses a fixed `rem` size; native ports are told to use a scalable text style (see Platform Notes), but none is verified.
- should-follow-wai-aria-authoring-practices partial: the root is a `<p>`, which has paragraph semantics and nesting limits (see #edge-cases/nesting-inside-inline-only-content).
- must-tolerate-text-expansion failed: `white-space: nowrap` with no truncation means expanded translations overflow rather than adapt.
- should-store-in-platform-resource-files passed: all displayed text is caller-supplied.
- should-separate-ui-logic-and-data passed: the component is a single conditional class over caller-supplied children with no business logic.
- must-unit-test-business-logic passed: `packages/web/packages/landing/src/__tests__/status-pill.test.tsx` has one passing test for each of status-pill-001 to status-pill-007. The nowrap vector injects `blocks.css` into the jsdom document and reads the computed `white-space`.
## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Downgraded unit-test-coverage to partial, recorded the computed contrast ratios, said free is a legacy name for accented, removed the display-override nesting advice, added native fallback colors and radius-recompute guidance, added a nowrap vector, converted section references to fragments and split the compliance prose per check. |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: passed). |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed requirements to subject-only kebab-case and restated them behaviorally, added a status-conveyed-by-text requirement and vector for the color-only-signal risk, filled Appearance with concrete values and tokens from blocks.css, replaced low-value edge cases with the real nowrap/nesting behaviors, corrected the `<p>` semantics claim in Accessibility, reformatted Design Decisions into Decision/Rationale/Approved blocks and added two documenting the `free` naming and the badge overlap, rebuilt Compliance as a linked table with grounded statuses, rewrote Localization for the uppercase casing transform and text overflow, fixed the SwiftUI and WinUI platform notes, renamed the platform-notes bullet to React/Web, generalized the Overview while keeping the sourced usage examples, and added badge to related |
| 1.0.0 | 2026-09-22 | Claude Haiku 4.5 | Initial creation |
