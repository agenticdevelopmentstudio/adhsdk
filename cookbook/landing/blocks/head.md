---
id: 31198bb7-2270-449e-94c1-026b68d2bc81
title: "Head"
type: ingredient
version: 1.1.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Section heading block with optional eyebrow label, title, and content area."
platforms:
  - typescript
  - web
tags:
  - landing
  - heading
  - layout
  - section
depends-on: []
related:
  - 811cc18f-e33a-42bb-bd2d-dfc3dc21bc77
references: []
approved-by: ""
approved-date: ""
---

# Head

## Overview

A container for a section's heading that renders an optional eyebrow (contextual label), optional title as an h2, and child content. Used to introduce sections within a layout, typically followed by other content blocks like Lede or body content.

## Behavioral Requirements

- **render-container**: Component MUST render a `div` element with class `lp-head`.
- **conditional-eyebrow**: Component MUST render a `span` element with class `lp-eyebrow` and the eyebrow content only when the `eyebrow` prop is defined (not `undefined`).
- **conditional-title**: Component MUST render an `h2` element containing the title content only when the `title` prop is defined (not `undefined`).
- **render-children**: Component MUST render the `children` prop content within the container when `children` is provided.
- **omit-absent-props**: A caller with no title or no eyebrow to show MUST omit the prop (pass `undefined`), never `null` or `""`. Those values still render an empty `h2` or `span`, and a blank `h2` reaches the screen-reader heading outline. See #design-decisions.
- **preserve-order**: Component MUST render child elements in the order: eyebrow (if present), title (if present), children (if present).

## Appearance

Styling is applied via external CSS classes (`lp-head`, `lp-eyebrow`). The source sets no inline styles; every value comes from `blocks.css`. The rules live in `packages/web/packages/landing/src/css/blocks.css` (`.lp-head`, `.lp-eyebrow`, `.lp-eyebrow::before`, `.lp-head h2`, `.lp-head h2 b`).

Key values, taken from `blocks.css`:

- **Container (`.lp-head`)**: `max-width: 48rem`; `margin-bottom: var(--lp-head-gap, 2.6rem)`.
- **Eyebrow (`.lp-eyebrow`)**: a flex row, `gap: 0.85rem`, `width: fit-content`, `font-size: 0.82rem`, `font-weight: 500`, `letter-spacing: 0.28em`, uppercase, `color: var(--lp-accent-bright, #d8d8d8)`, `margin-bottom: var(--lp-eyebrow-gap, 1.2rem)`.
- **Eyebrow rule (`.lp-eyebrow::before`)**: a leading bar `2.2rem` wide and `2px` tall, `background: var(--lp-accent, #9a9a9a)`.
- **Title (`.lp-head h2`)**: `font-size: clamp(1.5rem, 3.6vw, 2.3rem)`, `font-weight: 200`, `line-height: 1.25`, `letter-spacing: 0.01em`, `text-wrap: balance`.
- **Title emphasis (`.lp-head h2 b`)**: `font-weight: 400` and `color: var(--lp-accent-bright, #d8d8d8)`.
## States

Not applicable: This is a static container component with no user interaction or interactive states.

## Accessibility

- The title is rendered as an `h2` element, providing semantic structure for document outline and screen reader navigation. On native platforms, the equivalent element MUST carry the platform's heading trait/semantics (see Platform Notes) since there is no HTML tag to carry it implicitly.
- **eyebrow-accessibility**: The eyebrow is rendered as a `span` without semantic role, as a sibling of the `h2` rather than nested inside it. `Head` offers no prop to set an `id` on the `span` or any attribute on the `h2`, so a caller cannot link the two with `aria-describedby` through this component. When the eyebrow content is important to a reader who lands directly on the section (for example, it is the label a drawer link used to get here), the caller SHOULD repeat that meaning in the `title` or in the first child content. A port MAY add an `id`/`aria-describedby` hook to its own API.
- Child content inherits accessibility characteristics from its own implementation; the component does not alter or wrap accessibility properties of children.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| head-001 | render-container | No props | `<div class="lp-head"></div>` rendered |
| head-002 | conditional-eyebrow, preserve-order | `eyebrow="Section"` | `<div class="lp-head"><span class="lp-eyebrow">Section</span></div>` |
| head-003 | conditional-title, preserve-order | `title="Heading"` | `<div class="lp-head"><h2>Heading</h2></div>` |
| head-004 | render-children, preserve-order | `children={<p>Content</p>}` | `<div class="lp-head"><p>Content</p></div>` |
| head-005 | conditional-eyebrow, conditional-title, render-children, preserve-order | `eyebrow="Nav"`, `title="Title"`, `children={<p>Body</p>}` | `<div class="lp-head"><span class="lp-eyebrow">Nav</span><h2>Title</h2><p>Body</p></div>` |
| head-006 | conditional-eyebrow | `eyebrow={null}` | `<div class="lp-head"><span class="lp-eyebrow"></span></div>` — the `!== undefined` check passes, so the span renders, but `null` produces no child text |
| head-007 | conditional-title | `title=""` | `<div class="lp-head"><h2></h2></div>` — the check passes on the empty string, producing an empty heading |
| head-008 | render-children | `children={0}` | `<div class="lp-head">0</div>` — `0` is a valid `ReactNode` and renders as text |
| head-009 | conditional-title, conditional-eyebrow, omit-absent-props | `eyebrow="Section"`, `title` omitted | `<div class="lp-head"><span class="lp-eyebrow">Section</span></div>` — no `<h2>` at all, not an empty one |
| head-010 | conditional-title | `title={<>Every tool is a <b>gauge</b>.</>}` | `<div class="lp-head"><h2>Every tool is a <b>gauge</b>.</h2></div>` — the `<b>` is a child of the `h2` and takes the accent emphasis styling |

## Edge Cases

- **Undefined props**: When `eyebrow`, `title`, or `children` are `undefined`, the component skips rendering the corresponding element. The container div is always rendered.
- **Null vs. undefined**: The component uses `!== undefined` checks; passing `null` for any prop will cause it to render (e.g., `<span className="lp-eyebrow">{null}</span>`). This may produce an empty element.
- **Empty string or falsy values**: An empty string `""` satisfies the `!== undefined` check and will be rendered, resulting in empty `span` or `h2` elements or no visible content for children.
- **ReactNode types**: The props accept `ReactNode`, allowing strings, numbers, components, fragments, or arrays. All valid ReactNode types are rendered as-is without additional wrapping.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `eyebrow` | `ReactNode` | `undefined` | Optional eyebrow label rendered as a span with class `lp-eyebrow`. |
| `title` | `ReactNode` | `undefined` | Optional title rendered as an h2 element. |
| `children` | `ReactNode` | `undefined` | Optional content rendered within the container. |

## Deep Linking

Not applicable: This is a layout component, not a screen or navigable entity.

## Localization

Not applicable: The component does not define any static text; all content is provided via props.

## Accessibility Options

Not applicable: This component does not respond to platform-level accessibility display options like Reduce Motion or Increase Contrast; styling is applied via external CSS.

## Feature Flags

Not applicable: This component has no feature flag controls.

## Analytics

Not applicable: This component does not emit analytics events.

## Privacy

Not applicable: This component does not collect, store, or transmit data.

## Logging

Not applicable: This component does not emit diagnostic logs.

## Platform Notes

- **TypeScript/Web**: Defined in `packages/web/packages/landing/src/blocks/Head.tsx`. The component accepts `ReactNode` props and conditionally renders semantic HTML (`h2` for title, `span` for eyebrow) using `!== undefined` guards. Styling comes from `packages/web/packages/landing/src/css/blocks.css` (`.lp-head`, `.lp-eyebrow`).
- **SwiftUI**: Implement as a `VStack` with an optional eyebrow `Text` (small, `.font(.caption)`, medium weight, wide tracking of about 0.28em, accent/secondary color, uppercase, preceded by a short 2.2rem-wide, 2pt accent rule) above an optional title `Text` styled `.font(.title2)` with a light weight (`.fontWeight(.ultraLight)`, matching CSS weight 200) — not `.font(.headline)`, which is body-sized rather than the `h2`'s larger display weight — followed by the content view. Apply `.accessibilityAddTraits(.isHeader)` to the title `Text` so it is exposed as a heading, and use `if let`/`@ViewBuilder` to match the conditional rendering.
- **Compose**: Implement as a `Column` with an optional eyebrow `Text` (`MaterialTheme.typography.labelSmall`, medium weight, wide letter spacing of about 0.28em, accent/secondary color, uppercase, preceded by a short accent rule 2.2rem wide and 2dp tall) above an optional title `Text` (`MaterialTheme.typography.headlineSmall`), followed by the content. Add `Modifier.semantics { heading() }` to the title `Text` to expose it as a heading, and use conditional composition (`if (title != null) { … }`) to match the conditional rendering.
- **AppKit / UIKit**: Implement as a vertical stack (`UIStackView` on iOS, `NSStackView` on macOS) containing an optional eyebrow label (`UILabel` / `NSTextField`, small caption style, medium weight, about 0.28em tracking, uppercase, accent/secondary color, with a leading 2.2rem-wide, 2pt accent rule) and an optional title label (`UILabel` / `NSTextField`, styled `.title2` at a light weight), plus the content view. On iOS set the title label's `accessibilityTraits = .header`; on macOS give the title `NSTextField` the heading subrole (`NSAccessibility.Subrole` value `AXHeading`) so it is exposed as a heading. Add subviews conditionally based on prop presence.
- **WinUI 3**: Implement as a `StackPanel` with `Orientation="Vertical"` containing an optional eyebrow `TextBlock` (small font, `FontWeight="Medium"`, wide `CharacterSpacing` of about 280, accent/secondary foreground, uppercase, preceded by a 2.2rem-wide, 2px accent rule) and an optional title `TextBlock` (larger font, `FontWeight="ExtraLight"` to match the web weight of 200), plus a content presenter. Set `AutomationProperties.HeadingLevel="Level2"` on the title `TextBlock` so it is exposed as a heading, and use the `Visibility` property to conditionally show/hide the eyebrow and title elements based on whether they are provided.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/landing/src/blocks/Head.tsx` | confirmed (1.1.2) |

## Design Decisions

**Decision**: Prop presence is checked with `!== undefined` rather than truthiness.
**Rationale**: This allows falsy values like empty strings, `0`, or `false` to render as content, matching React's own treatment of these as valid children, and preserves the distinction between "prop not provided" (`undefined`) and "prop provided with a falsy value" (render it).
**Approved**: pending

**Decision**: The eyebrow renders as a generic `span` with no semantic role, rather than nested inside the `h2` or auto-linked to it.
**Rationale**: The eyebrow is a visual label that is not always semantically significant; the component leaves it to the caller to add the semantics (see **eyebrow-accessibility** in Accessibility) when the eyebrow content matters to the outline.
**Approved**: pending

**Decision**: The title always renders at a fixed `h2` level; there is no `level` configuration option.
**Rationale**: `Head` is meant to introduce a section directly under a page's single `h1`, so a fixed level keeps every section's document outline consistent; a caller that needs a different level needs a different component, not a prop that could produce a broken outline.
**Approved**: pending

**Decision**: Because presence is checked with `!== undefined` (see above), passing `null` for `eyebrow`/`title` or `""` for `title` still renders the element — an empty `span` or an empty `h2` — rather than skipping it.
**Rationale**: Kept consistent with the presence-check decision above rather than adding a second, different rule for "empty" values; the accessibility cost is that a blank `h2` reaches the screen-reader heading outline, so callers MUST pass `undefined` (omit the prop), not `null` or `""`, when there is no title to show (see **omit-absent-props**).
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The title renders as a native `h2` (should-follow-wai-aria-authoring-practices), and `blocks.css` sizes the eyebrow in `rem` and the title with `clamp(1.5rem, 3.6vw, 2.3rem)`. The `vw` term means that in the middle of that range the title size follows the viewport width, not the user's font setting, so should-use-dynamic-type-throughout is `partial`. The `h2` inherits its foreground color from the surrounding page, but two rules set a color: `.lp-eyebrow` and `.lp-head h2 b` both use `color: var(--lp-accent-bright, #d8d8d8)`. That fallback is near-white and fails contrast on a light page, which is the specific contrast risk behind must-meet-wcag-aa-contrast: `partial`. `should-separate-ui-logic-and-data` is `passed` because the component is pure presentation over `eyebrow`/`title`/`children` props with no business logic; `must-unit-test-business-logic` is `passed` because `blocks-frame.test.tsx` renders `Head` directly and asserts its eyebrow/title rendering, including that omitting `title` renders no `<h2>` at all.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Marked dynamic-type-support partial for the vw clamp term, corrected the contrast prose to cite the accent-bright rules, added the omit-absent-props requirement, named eyebrow-accessibility and made its guidance followable, listed the CSS values in Appearance and platform notes, and added vectors head-009 and head-010. |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: passed). |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed requirements to subject-only kebab-case, reformatted Design Decisions to three-field form and recorded two new decisions (fixed h2 level, null/empty heading behavior), added a Compliance table, replaced duplicate test vectors with null/empty-string/zero vectors, added platform heading-semantics hooks and tightened Platform Notes precision, pointed Appearance at the exact CSS file, specified the eyebrow-heading ARIA pattern, added tags and a related link to Lede, and normalized frontmatter dates |
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation from source |
