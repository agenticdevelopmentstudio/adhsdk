---
id: e7060a14-3f66-429a-9ea5-288f1fe5a76f
title: "Roadmap"
type: ingredient
version: 1.1.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Container separating planned features visually from shipped ones, with optional label."
platforms:
  - typescript
  - web
tags:
  - landing
  - layout
  - roadmap
depends-on: []
related:
  - 31198bb7-2270-449e-94c1-026b68d2bc81
  - 1d701cc5-5822-4465-8ad5-413e6b0c31fc
references: []
approved-by: ""
approved-date: ""
---

# Roadmap

## Overview

A layout container that visually separates a roadmap section (planned or future features) from other content. The component wraps an eyebrow label and child content in a dedicated container, ensuring structural separation rather than relying on prose caveats. The eyebrow label is optional; when absent, no span element is rendered to avoid empty markup and unintended visual spacing.

## Behavioral Requirements

- **root-container**: Component MUST render a div with class `lp-roadmap` as the root element.
- **eyebrow-present**: Component MUST render a span with class `lp-eyebrow` containing the `eyebrow` prop's value whenever `eyebrow` is any value other than `undefined` (including `null`, `""`, `false`, or any other ReactNode).
- **eyebrow-omitted-when-absent**: Component MUST NOT render an eyebrow span element when the `eyebrow` prop is exactly `undefined` (prop omitted).
- **children-content**: Component MUST render all child content within the root container.
- **eyebrow-precedes-children**: Component MUST render the eyebrow span (when present) before `children` within the root container.

## Appearance

- **Container class**: `lp-roadmap` — styling applied via CSS class
- **Eyebrow class**: `lp-eyebrow` — applied to optional label span when rendered
- **Spacing**: No inline styles; `.lp-roadmap` in `blocks.css` sets `margin-top: 2.6rem` and `padding-top: 2rem`.
- **Visual treatment**: The separation is a top rule, not a card: `border-top: 1px solid var(--lp-hairline, rgba(216, 216, 216, 0.18))`, with no box, background tint or side border, so the planned items read as a continuation of the list above rather than a competing panel.
- **Eyebrow typography**: the shared `.lp-eyebrow` style (see [adhsdk.ingredient.landing.blocks.head](cookbook:31198bb7-2270-449e-94c1-026b68d2bc81)): `0.82rem`, weight 500, `0.28em` letter-spacing, uppercase, accent-bright color, with a leading 2.2rem accent rule.
- **Inner ledes**: `.lp-roadmap .lp-lede` has `margin-bottom: 1.4rem`.

## States

Not applicable: Roadmap is a static layout container with no interactive states or internal state transitions.

## Accessibility

- **Role**: Container (implicit `div` semantics) — no explicit role required for a layout wrapper.
- **Eyebrow label**: Renders as a bare `<span className="lp-eyebrow">` with no ARIA role or label association (no `role="group"`/`aria-labelledby`) tying it to the children that follow; it is a visible text label that is read as ordinary text immediately before the children, not a semantic heading or landmark (see Design Decisions for why no association is added). It SHOULD still be text content or an accessible ReactNode so any text it carries is exposed to assistive technology like adjacent inline text.
- **Child content**: Component does not impose accessibility requirements on children; children remain independently accessible.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| roadmap-001 | root-container | No props (only children) | Root div with class `lp-roadmap` rendered |
| roadmap-002 | eyebrow-present | eyebrow="Planned Agents" | Span with class `lp-eyebrow` containing "Planned Agents" rendered inside container |
| roadmap-003 | eyebrow-omitted-when-absent | eyebrow={undefined} or eyebrow prop omitted | No `.lp-eyebrow` element rendered; container div rendered directly with children |
| roadmap-004 | children-content | children={<span>Test content</span>} | Span containing "Test content" rendered inside roadmap container |
| roadmap-005 | eyebrow-present, children-content, eyebrow-precedes-children | eyebrow="Planned", children={<div>List</div>} | Eyebrow span rendered first, then children div, both inside roadmap container |
| roadmap-006 | eyebrow-present | eyebrow={null} | `.lp-eyebrow` span rendered (empty content) because `null` is not `undefined` |
| roadmap-007 | eyebrow-present | eyebrow="" | `.lp-eyebrow` span rendered with empty text content |
| roadmap-008 | eyebrow-present | eyebrow={false} | `.lp-eyebrow` span rendered with no text, because `false` is not `undefined` |
| roadmap-009 | children-content, root-container | children={null} | Root div with class `lp-roadmap` rendered with no child content |
## Edge Cases

- **Undefined eyebrow**: When eyebrow is `undefined` (or the prop is omitted), no `.lp-eyebrow` span is rendered — see **eyebrow-omitted-when-absent**. This prevents empty markup and unwanted spacing caused by an empty `<span className="lp-eyebrow"></span>`.
- **Null eyebrow**: When eyebrow is `null`, the span is still rendered — see **eyebrow-present** — because `null` is not `undefined`. React displays no visible content for a `null` child, so the span appears empty but is present in the markup.
- **Empty-string eyebrow**: When eyebrow is `""`, the span is rendered — see **eyebrow-present** — with no visible text content, but the span element and its styling still occupy markup.
- **Falsy non-undefined eyebrow (e.g. `false`, `0`)**: Same as `null` and `""` — any value other than `undefined` renders the span per **eyebrow-present**; only `undefined` triggers omission.
- **Multiple or complex children**: Component renders all children as-is; no validation or transformation is applied.
- **No children**: `children` is a required prop, but its `ReactNode` type admits `null` and `undefined`. Passing one renders the container and optional eyebrow with no child content inside (roadmap-009).

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `eyebrow` | `ReactNode` (optional) | `undefined` | Optional label rendered in a `<span className="lp-eyebrow">` above `children`. Omitted entirely from markup when `undefined`; rendered (possibly empty) for any other value. |
| `children` | `ReactNode` (required) | — | Content rendered inside the `.lp-roadmap` container, after the eyebrow. The prop must be passed, but `ReactNode` includes `null` and `undefined`, which render no content. |

## Deep Linking

Not applicable: Roadmap is a layout container, not a navigable destination or page section that would require deep linking support.

## Localization

Not applicable: Component contains no user-facing strings; text content is provided via the eyebrow prop and child nodes by the parent.

## Accessibility Options

Not applicable: Component is a static layout container with no animated transitions, motion-dependent interactions, color-dependent indicators, or interactive state feedback that would require Reduce Motion, Increase Contrast, or Differentiate Without Color support.

## Feature Flags

Not applicable: Component has no feature flag gating; it is always available when imported.

## Analytics

Not applicable: Component is a container with no user interaction or state changes to track.

## Privacy

Not applicable: Component stores no data, makes no network requests, and transmits no information.

## Logging

Not applicable: Component has no internal state, lifecycle events, or error conditions that would warrant logging.

## Platform Notes

- **React/Web**: Renders a `div` with class `lp-roadmap` and conditionally renders an optional `span` with class `lp-eyebrow`. When eyebrow prop is undefined, the span element is omitted entirely rather than rendered empty to avoid unintended layout gaps.
- **SwiftUI**: Use a `VStack` with optional top section containing a `Text` view styled as the eyebrow: `.font(.caption)`, uppercase, wide tracking (about 0.28em), secondary/accent color, with the container's top border drawn as a `Divider` and about 2rem of padding below it. Use `@ViewBuilder` or conditional rendering (`if eyebrow != nil { ... }`) to omit the label section entirely when no eyebrow is provided, preserving layout spacing.
- **Compose**: Use a `Column` with optional top `Text` composable for the eyebrow (`MaterialTheme.typography.labelSmall`, uppercase, wide letter spacing, accent color), under a `HorizontalDivider` at the top of the `Column`, conditionally rendered. Omit the eyebrow composable entirely when not provided to prevent layout shifts from empty slots.
- **AppKit / UIKit**: Use `NSStackView` (AppKit, vertical axis) or `UIStackView` (UIKit, vertical axis). Add an optional `NSTextField` (AppKit) or `UILabel` (UIKit) for the eyebrow label (small caption style, uppercase, wide tracking, secondary/accent color) as the first arranged view, under a 1pt hairline separator at the top of the stack, removing it from the stack when no eyebrow is provided rather than hiding it invisibly.
- **WinUI 3**: Use a `StackPanel` with vertical orientation. Add an optional `TextBlock` at the top for the eyebrow label (`CaptionTextBlockStyle`, uppercase, wide `CharacterSpacing`, accent foreground), under a 1px top border on the panel, removing it entirely from the panel's Children when no eyebrow is provided to avoid vertical spacing artifacts from an empty element.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/landing/src/blocks/Roadmap.tsx` | confirmed (1.1.2) |

## Design Decisions

**Decision**: Omit the eyebrow `<span className="lp-eyebrow">` only when the `eyebrow` prop is exactly `undefined`; every other value, including `null`, `""`, `false` and `0`, still renders the span.
**Rationale**: Structural separation should be visible and intentional — a reader who sees the eyebrow knows the section is labeled, and its absence means there is no label. In the source, an omitted prop is how a caller says "no label": an empty span would take `.lp-roadmap .lp-eyebrow`'s margin and open the box with a blank line the JSX cannot explain. The check is `=== undefined` and not a nullish or empty check, so a caller who passes `null`, `""`, `false` or `0` gets the same empty span and margin; callers MUST omit the prop, not pass an empty value, when there is no label.
**Approved**: pending

**Decision**: The component does not validate or transform child content; it simply wraps `children` as given.
**Rationale**: Parent components are responsible for ensuring children are appropriate for a roadmap section; adding validation here would duplicate concerns owned by the caller.
**Approved**: pending

**Decision**: The eyebrow span carries no ARIA role or label association (no `role="group"`/`aria-labelledby`) tying it to the children that follow.
**Rationale**: The eyebrow is a visible text label, so it carries meaning for sighted readers, and it is exposed to screen readers as its own text. It is not made a heading or landmark: the `.lp-roadmap` container is a plain `div`, not a region, and an `aria-labelledby` association would turn an aside inside an already-headed section into a second named landmark. Screen reader users encounter the eyebrow's text (when present) immediately before the children, as ordinary sibling content within the `.lp-roadmap` div.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Evaluated against `blocks.css`: should-use-dynamic-type-throughout passes because `.lp-roadmap` spacing is in `rem` (`margin-top: 2.6rem`, `padding-top: 2rem`) with a `1px` rule, and `.lp-eyebrow` is sized in `rem` (`0.82rem`). must-meet-wcag-aa-contrast is partial because `.lp-eyebrow` sets `color: var(--lp-accent-bright, #d8d8d8)`, a near-white fallback that fails contrast on a light page. should-follow-wai-aria-authoring-practices is partial because the component renders plain `div`/`span` elements with no incorrect ARIA usage but also no role or label association tying the eyebrow to its children (see the no-ARIA Design Decision). `Roadmap.tsx` is a trivial pure-presentation wrapper over props with no logic beyond the `eyebrow === undefined` branch (should-separate-ui-logic-and-data passed); `packages/web/packages/landing/src/__tests__/blocks-argument.test.tsx` exercises the eyebrow-present branch (`is an eyebrowed aside`) and the eyebrow-absent branch (`renders no eyebrow element when not given one`), the two branches of the only conditional (must-unit-test-business-logic passed); the `null`, `""`, `false`, `0` and no-children vectors have no test.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Stated plainly that only undefined suppresses the eyebrow, evaluated dynamic-type and contrast against blocks.css, cited the test file and cases, stopped calling the eyebrow decorative, renamed requirements to subject names, renamed the web note, filled related and Appearance, added native eyebrow styling, and added vectors roadmap-008 and roadmap-009. |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: passed). |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: rename requirements to subject-only kebab-case and update all citations, add eyebrow-precedes-children requirement, fix null/empty-string eyebrow contradiction and add their test vectors, correct roadmap-003's assertion to check for the eyebrow class rather than any span, document decorative (non-semantic) eyebrow labeling, reformat Design Decisions into Decision/Rationale/Approved blocks, populate the Compliance table with applicable accessibility checks, document the eyebrow/children props under Configuration, add tags, unquote modified date |
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation |
