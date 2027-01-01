---
id: 67b18774-94f3-4c29-9f91-af01c4addb57
title: "StatusTag"
type: ingredient
version: 1.0.1
status: review
language: en
created: 2026-12-01
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Rounded status pill with a leading dot in the tone's color and a soft tint on stateful tones; seven family tones, neutral by default."
platforms:
  - typescript
  - web
tags:
  - ui
  - status
  - tag
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# StatusTag

## Overview

The shared `StatusTag` in `@adh-sdk/ui`: a small pill that shows a status word with a leading dot. The source comment says it follows the "Status pill" card in the ADH Sites elements mockup (`.pill`): "a rounded pill with a leading dot, both in the tone's colour, and a soft tint for the tones that carry a state."

It takes a family `Tone` from `lib/tone`, so the caller decides which tone a status word maps to; the component holds no status-word vocabulary of its own. The seven tones are `neutral`, `muted`, `accent`, `blue`, `orange`, `success` and `error`. `neutral` and `muted` draw a border and text only; the other five add a 10 percent tint of the tone color as background.

The module exports the `StatusTag` component and `statusTagVariants`, the class-variance-authority function that builds its class string. `StatusTag` is a stateless presentational `span`. Unlike `Badge`, it takes three props only (`status`, `tone`, `className`) and does not spread other `span` props.

## Behavioral Requirements

- **renders-span**: The component MUST render a `span` element.
- **marks-slot**: The component MUST set `data-slot="status-tag"` on the rendered element.
- **marks-tone**: The component MUST set `data-tone` on the rendered element to the resolved tone, which is `neutral` when no tone is given.
- **shows-status**: The component MUST render the `status` string as the text of the element.
- **leading-dot**: The component MUST render a dot element as the first child, before the status text.
- **dot-shape**: The dot MUST be a `size-1.5` (0.375rem) circle (`rounded-full`) that does not shrink (`shrink-0`).
- **dot-color**: The dot MUST be filled with the current text color (`bg-current`), so it always matches the tone.
- **dot-hidden**: The dot MUST be hidden from assistive technology (`aria-hidden`).
- **default-neutral**: With no `tone`, the component MUST apply the `neutral` tone (`border-apt-border text-apt-text-muted`).
- **neutral-tone**: The `neutral` tone MUST use the `apt-border` border color and the `apt-text-muted` text color, with no background tint.
- **muted-tone**: The `muted` tone MUST use the `apt-border` border color and the `apt-text-dim` text color, with no background tint.
- **accent-tone**: The `accent` tone MUST use `apt-gold` for the border, `apt-gold/10` for the background and `apt-gold-bright` for the text.
- **blue-tone**: The `blue` tone MUST use `apt-blue` for the border and text and `apt-blue/10` for the background.
- **orange-tone**: The `orange` tone MUST use `apt-orange` for the border and text and `apt-orange/10` for the background.
- **success-tone**: The `success` tone MUST use `apt-green` for the border and text and `apt-green/10` for the background.
- **error-tone**: The `error` tone MUST use `apt-red` for the border and text and `apt-red/10` for the background.
- **exhaustive-tones**: The tone-to-class table MUST define an entry for every member of the family `Tone` type (enforced by `satisfies Record<Tone, string>`).
- **pill-shape**: The component MUST have fully rounded corners (`rounded-full`).
- **hairline-border**: The component MUST draw a border whose width is the Tailwind `border` default of 1px.
- **type-size**: The component MUST set its text size to `0.72rem`.
- **no-wrap**: The component MUST NOT wrap its content onto a second line (`whitespace-nowrap`).
- **inline-flex-layout**: The component MUST lay out as `inline-flex` with items centered and a `gap-1.5` gap between the dot and the text.
- **padding**: The component MUST pad its content `px-2.5` horizontally and `py-0.5` vertically.
- **merges-classname**: The component MUST merge a consumer `className` with the variant classes through `cn()`.
- **exports-variants**: The module MUST export `statusTagVariants` alongside `StatusTag`.

## Appearance

- **Corner radius**: fully rounded (`rounded-full`, a pill).
- **Padding**: `py-0.5` (0.125rem) vertical × `px-2.5` (0.625rem) horizontal.
- **Font**: `0.72rem`; the source sets no family, weight, case or letter spacing, so those are inherited from the surrounding text.
- **Background**: none for `neutral` and `muted`; a 10 percent tint of the tone color (`bg-apt-*/10`) for `accent`, `blue`, `orange`, `success` and `error`.
- **Foreground/Text**: `apt-text-muted` for `neutral`, `apt-text-dim` for `muted`, `apt-gold-bright` for `accent`, and the tone's own `apt-*` color for `blue`, `orange`, `success` and `error`. The leading dot takes the same color through `bg-current`.
- **Border**: 1px, solid by the Tailwind default; `apt-border` for `neutral` and `muted`, the tone's `apt-*` color for the others. For `accent` the border is `apt-gold` while the text is the brighter `apt-gold-bright`.
- **Shadow**: none.
- **Min/Max size**: no constraints; the pill is as wide as its content because it does not wrap. The dot is 0.375rem square.

Layout is `inline-flex items-center gap-1.5`.

## States

| State | Appearance change |
|-------|------------------|
| Default | `neutral` tone: `apt-border` border, `apt-text-muted` text and dot, no tint |
| Tone `muted` | `apt-text-dim` text and dot; border stays `apt-border`; no tint |
| Tone `accent` / `blue` / `orange` / `success` / `error` | Border, text and dot recolor to the tone; a 10 percent tint fills the background |
| Pressed | Not applicable: StatusTag is a static `span` with no pressed styling. |
| Disabled | Not applicable: StatusTag has no disabled styling and is not a control. |
| Focused | Not applicable: StatusTag is not focusable and has no focus styling. |
| Loading | Not applicable: StatusTag has no loading styling. |

## Accessibility

- **Role/trait**: none is set; the element is a plain `span`, so it is read as text in the document flow.
- **Label requirements**: the `status` text is the accessible content. The component adds no `aria-label`, and it does not accept one because it does not spread extra props.
- **Decorative dot**: the dot is marked `aria-hidden`, so screen readers announce only the status word.
- **Color is not the only signal**: the status word itself is always rendered, so meaning does not depend on the tone color.
- **State announcements**: Not applicable: StatusTag has no internal state that changes, and it sets no live region, so a status that changes later is not announced.
- **Tap target**: Not applicable: StatusTag is not interactive, so the 44×44pt minimum does not apply.
- **Not focusable**: the element has no `tabindex` and no handlers.
- **contrast**: NEEDS REVIEW: Not implemented in source. The `apt-*` tone colors are drawn at 0.72rem on a 10 percent tint of themselves or on the bare surface, and the source states no contrast ratio; measuring each tone token against the surfaces it sits on would settle whether WCAG 2.1 AA (4.5:1) is met.

## Conformance Test Vectors

The tests sit in `packages/web/packages/ui/src/__tests__/site-elements-a.test.tsx`, in the `StatusTag` describe block. They assert Tailwind class names because, per that file's header comment, jsdom cannot resolve utilities into computed styles. Vectors status-tag-001 to status-tag-003 and status-tag-006 to status-tag-009 are those tests; the others are derived from the source class strings.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| status-tag-001 | renders-span, marks-slot, shows-status, leading-dot, dot-shape, dot-color | test "renders the status with a leading dot": `<StatusTag status="running" tone="accent" />` | the `data-slot="status-tag"` element has text `running`, and its first child has classes `rounded-full` and `bg-current` |
| status-tag-002 | default-neutral, neutral-tone | test "defaults to the neutral tone": `<StatusTag status="queued" />` | class contains `border-apt-border` and `text-apt-text-muted` |
| status-tag-003 | accent-tone | test "paints each tone": `tone="accent"` | class contains `text-apt-gold-bright` |
| status-tag-004 | accent-tone | `tone="accent"` | class contains `border-apt-gold` and `bg-apt-gold/10` |
| status-tag-005 | marks-tone | `<StatusTag status="s" />` and `<StatusTag status="s" tone="error" />` | `data-tone` is `neutral` on the first and `error` on the second |
| status-tag-006 | success-tone | test "paints each tone": `tone="success"` | class contains `text-apt-green` |
| status-tag-007 | orange-tone | test "paints each tone": `tone="orange"` | class contains `text-apt-orange` |
| status-tag-008 | error-tone | test "paints each tone": `tone="error"` | class contains `text-apt-red` |
| status-tag-009 | blue-tone, muted-tone | test "paints each tone": `tone="blue"` and `tone="muted"` | classes contain `text-apt-blue` and `text-apt-text-dim` respectively |
| status-tag-010 | dot-hidden | render `<StatusTag status="s" />` | the first child has the `aria-hidden` attribute |
| status-tag-011 | merges-classname | `className="ml-2"` | class contains `ml-2` and the neutral tone classes |
| status-tag-012 | pill-shape, hairline-border, no-wrap, inline-flex-layout | any render | class contains `rounded-full`, `border`, `whitespace-nowrap`, `inline-flex` |
| status-tag-013 | exports-variants | `statusTagVariants({ tone: "error" })` | returns a string containing `border-apt-red` |

## Edge Cases

- **Empty status.** With `status=""` the element still renders the dot inside a padded pill, with no text. The component does not guard against it (MUST NOT be relied on for hiding the tag).
- **Long status.** Because `whitespace-nowrap` is set, a long status word does not wrap and can overflow a narrow container; the component sets no `max-width` or truncation.
- **Unknown tone.** `tone` is typed to the family `Tone`. A value outside it (possible from untyped code) matches no variant entry, so the tag gets the base classes and no tone color, while `data-tone` still carries the given value. The dot, filled with `bg-current`, then takes the inherited text color.
- **Tone `undefined`.** An explicit `undefined` falls back to `neutral` through the default parameter, so `data-tone` reads `neutral`.
- **Consumer overrides.** `className` is merged through `cn()`, so a consumer class that conflicts with a base class replaces it rather than being appended beside it.
- **Extra props.** The component accepts only `status`, `tone` and `className`; props such as `id` or `title` are not part of `StatusTagProps` and are not spread onto the element.
- **Concurrent access.** Not applicable: the component is a pure function of its props with no shared state.
- **Error and offline states.** Not applicable: the component performs no network, storage or other I/O.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `status` | `string` | required | The status word shown in the pill. |
| `tone` | `Tone` (`"neutral" \| "muted" \| "accent" \| "blue" \| "orange" \| "success" \| "error"`) | `"neutral"` | Selects the border, text, dot and tint colors. |
| `className` | `string` | none | Extra classes merged with the variant classes through `cn()`. |

## Deep Linking

Not applicable: StatusTag is a static `span` with no navigation behavior or URL.

## Localization

Not applicable: StatusTag renders no strings of its own; the text is the consumer's `status`, which a consumer supplies already localized. The source applies no case transform, so the text shows as given.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: StatusTag has no animation or transition. |
| Increase Contrast | Not applicable: StatusTag reads no contrast preference; colors come from the `apt-*` tokens. |
| Differentiate Without Color | Met by the status text, which is always shown; the dot is decorative (`aria-hidden`) and no icon or pattern varies per tone. |

## Feature Flags

Not applicable: StatusTag is a primitive library component; the source contains no flag check, and flagging belongs to consuming applications.

## Analytics

Not applicable: StatusTag is static, has no handlers and emits no events.

## Privacy

- **Data collected**: None.
- **Storage**: None.
- **Transmission**: None; the component renders the consumer's text locally.
- **Retention**: Not applicable.

## Logging

Not applicable: StatusTag has no logic that could fail or branch beyond the tone lookup, and the source logs nothing.

## Platform Notes

- **SwiftUI**: Compose an `HStack(spacing: 6)` of a `Circle().fill(tone).frame(width: 6, height: 6)` and a `Text(status).font(.system(size: 11.5))`, with `.foregroundStyle(tone)`, `.padding(.horizontal, 10).padding(.vertical, 2)`, `.background(tone.opacity(0.1), in: Capsule())` for the stateful tones and `.overlay(Capsule().stroke(borderTone, lineWidth: 1))`. Add `.accessibilityHidden(true)` to the circle and `.lineLimit(1)` to the text.
- **Compose**: Use a `Surface` with `shape = CircleShape` (or `RoundedCornerShape(50)`), `border = BorderStroke(1.dp, borderTone)` and `color = tone.copy(alpha = 0.1f)` or `Color.Transparent`, holding a `Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically)` of a `Box(Modifier.size(6.dp).background(tone, CircleShape))` and a `Text(status, fontSize = 11.5.sp, maxLines = 1)`. Material 3 `AssistChip` and `SuggestionChip` are interactive, so start from a plain `Surface` for an inert tag. Clear the dot's semantics with `Modifier.clearAndSetSemantics {}`.
- **React/Web**: Source is `packages/web/packages/ui/src/components/status-tag.tsx`: a function component with the classes built by `cva` from `class-variance-authority`, merged by `cn()` from `../lib/utils`, and typed against `Tone` from `../lib/tone`. The `satisfies Record<Tone, string>` clause makes a new family tone a compile error until it is added here. Tones are Tailwind `apt-*` color tokens. There is no `"use client"` directive and no state, so it renders in server components. It sets `data-slot` and `data-tone` for styling hooks and tests. Unlike `Badge`, the props are a closed `StatusTagProps` interface, not `React.ComponentProps<"span">`.
- **AppKit / UIKit**: There is no native tag view. Use a container `NSView` (AppKit) or `UIView` (UIKit) with `layer.cornerRadius` set to half the height, `layer.borderWidth = 1`, `layer.borderColor` from the tone and a `layer.backgroundColor` at 10 percent alpha for stateful tones. Inside, put a 6pt circular subview and an `NSTextField` or `UILabel` in a horizontal `NSStackView` or `UIStackView` with `spacing = 6` and `layoutMargins` of 2pt by 10pt. Mark the dot not accessible (`setAccessibilityElement(false)` on AppKit, `isAccessibilityElement = false` on UIKit).
- **WinUI 3**: Build it from a `Border` with `CornerRadius` set to half the height (for example 10 for a 20px pill), `BorderThickness="1"`, `BorderBrush` and `Background` bound to tone brushes (a `SolidColorBrush` whose `Opacity` or alpha channel is 0.1 for the tint, `Transparent` for `neutral` and `muted`) and `Padding="10,2"`. Inside, a horizontal `StackPanel Spacing="6"` holding an `Ellipse Width="6" Height="6"` with `Fill` the tone brush and `AutomationProperties.AccessibilityView="Raw"` so it is skipped, then a `TextBlock FontSize="11.5" TextWrapping="NoWrap"` with `Foreground` the tone brush. A `Border` is not a tab stop, matching the source. Take tone brushes from `ThemeResource` dictionaries so Light, Dark and HighContrast themes each supply a value. `InfoBadge` is the native badge control but it is a filled dot or number and does not match this pill; a templated `ContentControl` with a `Tone` dependency property and visual states per tone is the closest reusable form.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/components/status-tag.tsx` | unverified |

## Design Decisions

**Decision**: StatusTag takes a family `Tone` and holds no mapping from status words to tones.
**Rationale**: The source comment says "the caller decides which tone a status word maps to"; `lib/tone` supplies the shared `Tone` type, so tag and sibling components share one tone vocabulary. The tag's own `cva` table maps each tone to its border, tint and text classes; it does not read `TONE_TEXT_CLASS` from `lib/tone`.
**Approved**: pending

**Decision**: `neutral` and `muted` carry no background tint, while the five state-carrying tones add a 10 percent tint.
**Rationale**: The source comment describes "a soft tint for the tones that carry a state"; the two quiet tones read as plain outlined text.
**Approved**: pending

**Decision**: The `accent` tone uses `apt-gold` for the border and tint but the brighter `apt-gold-bright` for the text.
**Rationale**: The source sets different tokens for border and text only on this tone; the reason is not stated, but the brighter text keeps the gold readable at 0.72rem.
**Approved**: pending

**Decision**: The dot is `aria-hidden` and filled with `bg-current`.
**Rationale**: It is decoration that repeats the tone, so it follows the text color automatically and is kept out of the accessibility tree, where the status word already carries the meaning.
**Approved**: pending

**Decision**: StatusTag takes only `status`, `tone` and `className`, and does not spread other `span` props, unlike `Badge`.
**Rationale**: The source declares a closed `StatusTagProps` interface. The cost is that a consumer cannot add an `id`, `title` or `aria-label` without wrapping it.
**Approved**: pending

**Decision**: The module exports `statusTagVariants` as well as `StatusTag`.
**Rationale**: The class builder can then style other elements with the same pill look.
**Approved**: pending

## Compliance

| Check | Status | Category |
|---|---|---|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-follow-wai-aria-authoring-practices` passes because the tag is a plain `span` that exposes its status text and hides the decorative dot with `aria-hidden`. `must-meet-wcag-aa-contrast` is partial: the source chooses `apt-*` tokens but states no ratio, which is the open question on `contrast`. `should-separate-ui-logic-and-data` passes: `StatusTag` only maps a tone to classes through `cva` and renders a `span`, with class merging delegated to `cn()` and the tone type to `lib/tone`. `must-unit-test-business-logic` is partial: `site-elements-a.test.tsx` covers the dot, the default tone and the tone text colors, but no test asserts the border and tint classes, `data-tone`, `className` merging, the hidden dot or the `neutral` tone's tint-free styling.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
