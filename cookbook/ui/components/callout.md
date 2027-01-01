---
id: 14f9fe6b-6841-46fd-9cc5-a5839376b3e4
title: "Callout"
type: ingredient
version: 1.0.1
status: review
language: en
created: 2026-12-01
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Bordered, tinted note with a heavier tone-colored left edge and a leading tone icon; three tones (info, success, warning), optional bold title."
platforms:
  - typescript
  - web
tags:
  - ui
  - callout
  - feedback
depends-on: []
related:
  - a56695f3-0205-4c9b-b724-53be608de2f0
references: []
approved-by: ""
approved-date: ""
---

# Callout

## Overview

The shared `Callout` in `@adh-sdk/ui`: a note for passing information rather than errors. The source comment says it follows the "Callout" card in the ADH Sites elements mockup (`.callout`) and is "the Alert look, narrowed to three tones". It is a bordered, tinted box with a heavier left edge in the tone's color and a leading icon in the same color. Three tones are offered through a `tone` prop: `info` (default), `success` and `warning`.

The component takes an optional `title` (a bold first line), optional `children` (the body) and an optional `className`. It is stateless and presentational. The module exports the `Callout` component, the `CalloutTone` type and `calloutVariants`, the class-variance-authority function that builds the box's class string. The sibling Alert recipe is linked in `related`.

## Behavioral Requirements

- **renders-div**: The component MUST render a `div` as its root element.
- **marks-slot**: The component MUST set `data-slot="callout"` on the root element.
- **marks-tone**: The component MUST set `data-tone` on the root element to the resolved tone.
- **default-info**: With no `tone`, the component MUST use the `info` tone.
- **info-tone**: The `info` tone MUST use `apt-blue` for the left edge, a 10% `apt-blue` tint as background, and an `apt-blue` icon colored `text-apt-blue`.
- **success-tone**: The `success` tone MUST use `apt-green` for the left edge, a 10% `apt-green` tint as background, and an `apt-green` icon.
- **warning-tone**: The `warning` tone MUST use `apt-orange` for the left edge, a 10% `apt-orange` tint as background, and an `apt-orange` icon.
- **info-icon**: The `info` tone MUST show the `Info` icon from `lucide-react`.
- **success-icon**: The `success` tone MUST show the `CircleCheck` icon from `lucide-react`.
- **warning-icon**: The `warning` tone MUST show the `TriangleAlert` icon from `lucide-react`.
- **icon-hidden**: The icon MUST be marked `aria-hidden`.
- **icon-leading**: The icon MUST be rendered before the text column.
- **renders-title**: When `title` is truthy, the component MUST render it in a `div` with `data-slot="callout-title"`.
- **title-weight**: The title MUST be set in `font-medium` weight in `apt-text`.
- **omits-empty-title**: When `title` is falsy (absent, empty string, `0`, `false`, `null`), the component MUST NOT render the title element.
- **renders-body**: When `children` is truthy, the component MUST render it in a `div` with `data-slot="callout-body"`.
- **omits-empty-body**: When `children` is falsy, the component MUST NOT render the body element.
- **title-before-body**: The title element MUST precede the body element.
- **hairline-border**: The component MUST draw a border on all sides in `apt-border`, with the left edge `3px` wide in the tone color.
- **rounded-corners**: The component MUST round its corners with `rounded-lg`.
- **row-layout**: The component MUST lay out as `flex` with items aligned to the start and a `gap-2.5` gap between icon and text column.
- **padding**: The component MUST pad its content `px-3.5` horizontally and `py-2.5` vertically.
- **base-type**: The component MUST set its text to `text-sm` in `apt-text`.
- **icon-sizing**: The icon MUST be `size-3.5`, offset `mt-0.5`, and MUST NOT shrink (`shrink-0`).
- **text-column-fills**: The text column MUST take the remaining width (`flex-1`) and MUST allow shrinking below its content width (`min-w-0`).
- **merges-classname**: The component MUST pass `className` through `cn()` after the variant classes so a consumer class is merged with them.
- **exports-variants**: The module MUST export `calloutVariants` alongside `Callout`.
- **exports-tone-type**: The module MUST export the `CalloutTone` type as the union `"info" | "success" | "warning"`.
- **no-role**: The component MUST NOT set a `role` or `aria-live` attribute of its own.
- **no-extra-props**: The component MUST NOT forward props other than `tone`, `title`, `children` and `className` to the root element.

## Appearance

- **Corner radius**: `rounded-lg`.
- **Padding**: `0.625rem` (`py-2.5`) vertical × `0.875rem` (`px-3.5`) horizontal.
- **Font**: `text-sm`; the title adds `font-medium`; the body inherits the base weight.
- **Background**: the tone color at 10% opacity: `apt-blue/10`, `apt-green/10` or `apt-orange/10`.
- **Foreground/Text**: `apt-text` for the box and title; the icon alone takes the tone color.
- **Border**: 1px solid `apt-border` on top, right and bottom; the left edge is `3px` (`border-l-[3px]`) in the tone color.
- **Shadow**: none.
- **Min/Max size**: no constraints set; the box is as wide as its container because it is a block-level `flex` container, and the text column wraps inside it.

Layout is `flex items-start gap-2.5`. The icon is `size-3.5` (0.875rem) with a `mt-0.5` nudge so it sits against the first line of text.

## States

| State | Appearance change |
|-------|------------------|
| Default | `info` tone: `apt-blue` left edge, `apt-blue/10` tint, `Info` icon in `apt-blue` |
| Tone `success` | `apt-green` edge, tint and icon; `CircleCheck` icon |
| Tone `warning` | `apt-orange` edge, tint and icon; `TriangleAlert` icon |
| Pressed | Not applicable: Callout is a static `div` with no pressed styling. |
| Disabled | Not applicable: Callout is not a control and has no disabled styling. |
| Focused | Not applicable: Callout is not focusable and has no focus styling. |
| Loading | Not applicable: Callout has no loading styling. |

## Accessibility

- **Role/trait**: none is set; the root is a plain `div`, so its text is read in document order as ordinary content.
- **Label requirements**: the visible title and children are the accessible content. The component adds no `aria-label`.
- **Icon**: the icon is `aria-hidden`, so it adds nothing to the accessible name or description.
- **State announcements**: Not applicable: Callout has no internal state that changes, and it sets no live region.
- **Tap target**: Not applicable: Callout is not interactive, so the 44×44pt minimum does not apply.
- **Not focusable**: the root has no `tabindex` and no handlers of its own.
- **tone-announcement**: NEEDS REVIEW: Not implemented in source. The tone is carried by color and an `aria-hidden` icon, and `data-tone` is not exposed to assistive technology, so a screen reader user hears the same text for `info`, `success` and `warning`. Confirming whether the title or body text always states the tone, or whether a visually hidden prefix or a role is wanted, would settle it.
- **contrast**: NEEDS REVIEW: Not implemented in source. The `apt-text` color is drawn over a 10% tint of three `apt-*` tokens and the icon and edge colors sit on that tint; the source states no contrast ratio. Measuring `apt-text` on each tint, and each tone color against the tint for the non-text icon (3:1 under WCAG 2.1 AA), would settle it.

## Conformance Test Vectors

The tests are in `packages/web/packages/ui/src/__tests__/site-elements-a.test.tsx` (the `Callout` block). They assert utility classes, because the file notes that jsdom cannot resolve Tailwind into computed styles. Vectors callout-001 to callout-004 come from those tests; the others are derived from the source.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| callout-001 | renders-title, renders-body | render `<Callout title="Heads up">Costs are estimates.</Callout>` (test: renders its title and body) | text `Heads up` and text `Costs are estimates.` are both present |
| callout-002 | default-info, info-tone | render `<Callout>Text</Callout>` (test: defaults to the info tone) | the `data-slot="callout"` element has classes `border-l-apt-blue` and `bg-apt-blue/10` |
| callout-003 | info-tone, success-tone, warning-tone | render each tone with body `Text` (test: paints each tone with its own edge, tint and icon colour) | `info`: `border-l-apt-blue`, `bg-apt-blue/10`, icon `text-apt-blue`; `success`: `border-l-apt-green`, `bg-apt-green/10`, icon `text-apt-green`; `warning`: `border-l-apt-orange`, `bg-apt-orange/10`, icon `text-apt-orange` |
| callout-004 | merges-classname | render `<Callout className="extra">Text</Callout>` (test: merges className) | root has class `extra` |
| callout-005 | renders-div, marks-slot, marks-tone | render `<Callout tone="warning">Text</Callout>` | root is a `div` with `data-slot="callout"` and `data-tone="warning"` |
| callout-006 | default-info, marks-tone | render `<Callout>Text</Callout>` | root has `data-tone="info"` |
| callout-007 | omits-empty-title | render `<Callout>Text</Callout>`, then `<Callout title="">Text</Callout>` | no element with `data-slot="callout-title"` in either |
| callout-008 | omits-empty-body | render `<Callout title="Only a title" />` | the title is present and no element with `data-slot="callout-body"` exists |
| callout-009 | title-before-body, title-weight | render `<Callout title="T">B</Callout>` | the title element precedes the body element in the same column and has class `font-medium` |
| callout-010 | icon-hidden, icon-leading | render any tone | the first child of the root is an `svg` with `aria-hidden="true"`, before the text column |
| callout-011 | info-icon, success-icon, warning-icon | render each tone and read the `svg` | `info` shows the `Info` glyph, `success` shows `CircleCheck`, `warning` shows `TriangleAlert` (three distinct glyphs) |
| callout-012 | omits-empty-title | render `<Callout title={0}>Text</Callout>` | no title element, because `0` is falsy |
| callout-013 | exports-variants | `calloutVariants({ tone: "success" })` | returns a string containing `border-l-apt-green` and `bg-apt-green/10` |
| callout-014 | no-role, no-extra-props | render `<Callout id="c1">Text</Callout>` (cast to bypass the type) | root has no `role`, no `aria-live` and no `id` attribute |
| callout-015 | row-layout, hairline-border, rounded-corners, padding, base-type | any render | root class contains `flex`, `items-start`, `gap-2.5`, `rounded-lg`, `border`, `border-l-[3px]`, `border-apt-border`, `px-3.5`, `py-2.5`, `text-sm`, `text-apt-text` |
| callout-016 | icon-sizing, text-column-fills | any render | the icon has `size-3.5`, `mt-0.5`, `shrink-0`; the text column has `min-w-0` and `flex-1` |

## Edge Cases

- **No title and no children.** The component MUST still render the box and icon; the text column is an empty `div`. The source does not guard against an empty callout.
- **Falsy title or body.** `title` and `children` are tested by truthiness, so an empty string, `0`, `false` and `null` render no element. A numeric `0` is therefore dropped rather than shown. The component MUST behave this way.
- **Unknown tone.** `tone` is typed to the three keys. A value outside them (possible from untyped code) makes the `CALLOUT_ICON[tone]` lookup return `undefined` and the destructuring throws a `TypeError` at render. The class builder alone would give the base classes with no tone color; the component does not reach that point.
- **Tone `undefined`.** An explicit `undefined` falls back to `info` through the destructuring default (and `defaultVariants` in `calloutVariants`).
- **Long text.** The text column has `min-w-0`, so long content shrinks and wraps inside the box instead of widening it; an unbroken string longer than the column is not truncated or broken by the component, so it may overflow.
- **Consumer overrides.** `className` goes through `cn()` after the variant classes, so a conflicting consumer class is merged by `cn()` rather than simply appended. A consumer MAY change the tone colors this way.
- **Rich content.** `title` and `children` are `ReactNode`, so they accept elements, fragments and arrays; the component does not escape or restyle them beyond the wrapper classes.
- **Concurrent access.** Not applicable: Callout is a pure render function with no shared or mutable state.
- **Error states and offline.** Not applicable: Callout calls no network, storage or other dependency; its only failure mode is the unknown-tone case above.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `tone` | `"info" \| "success" \| "warning"` | `"info"` | Sets the icon, the left edge color and the tint. |
| `title` | `ReactNode` | none | Optional bold first line; omitted when falsy. |
| `children` | `ReactNode` | none | Optional body; omitted when falsy. |
| `className` | `string` | none | Extra classes merged with the variant classes on the root. |

## Deep Linking

Not applicable: Callout is a static `div` with no navigation behavior or URL.

## Localization

Not applicable: Callout renders no strings of its own; the title and body are the consumer's `ReactNode` content and arrive already localized. The icons carry no text, and layout uses `flex` with a `gap` and no physical left or right spacing, but the left edge is the physical `border-l`, so the accent edge does not flip in a right-to-left layout.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: Callout has no animation or transition. |
| Increase Contrast | Not applicable: Callout reads no contrast preference; colors come from the `apt-*` tokens. |
| Differentiate Without Color | The tone is shown by a distinct icon glyph per tone (`Info`, `CircleCheck`, `TriangleAlert`) as well as by color, so the tone does not depend on color alone for sighted users. The icon is `aria-hidden`, so this does not reach assistive technology (see the open question on `tone-announcement`). |

## Feature Flags

Not applicable: Callout is a primitive library component; the source contains no flag check, and flagging belongs to consuming applications.

## Analytics

Not applicable: Callout is static, has no handlers and emits no events.

## Privacy

- **Data collected**: None.
- **Storage**: None.
- **Transmission**: None; the component renders consumer content locally.
- **Retention**: Not applicable.

## Logging

Not applicable: Callout has no branch that can fail except the unknown-tone case, and the source logs nothing.

## Platform Notes

- **SwiftUI**: Compose an `HStack(alignment: .firstTextBaseline, spacing: 10)` holding an `Image(systemName:)` (`info.circle`, `checkmark.circle`, `exclamationmark.triangle`) at about 14pt tinted with the tone color and `.accessibilityHidden(true)`, then a `VStack(alignment: .leading)` with an optional `Text(title).fontWeight(.medium)` and the body. Pad `.horizontal, 14` and `.vertical, 10`, fill with `tone.opacity(0.10)`, clip with `RoundedRectangle(cornerRadius: 8)`, overlay a 1pt stroke in the border color, and overlay a 3pt `Rectangle` pinned to the leading edge. Use `.environment(\.layoutDirection)`-aware `.leading` alignment so the edge flips in right-to-left, which the source does not do.
- **Compose**: Use a `Surface` with `shape = RoundedCornerShape(8.dp)`, `color = tone.copy(alpha = 0.10f)` and `border = BorderStroke(1.dp, border)`, holding a `Row(horizontalArrangement = Arrangement.spacedBy(10.dp))` with an `Icon(contentDescription = null)` at 14.dp and a `Column`. Draw the 3.dp edge with `Modifier.drawBehind` or a `Box` using `fillMaxHeight().width(3.dp)`. Material 3 has no inline note component (a `Snackbar` is transient), so start from `Surface`.
- **React/Web**: Source is `packages/web/packages/ui/src/components/callout.tsx`: a function component with the classes built by `cva` from `class-variance-authority` and merged by `cn()` from `../lib/utils`. Tones come from Tailwind `apt-*` color tokens, and icons from `lucide-react`. A `Record` maps each tone to its icon and icon color. There is no `"use client"` directive and no state, so it renders in server components. It sets `data-slot` and `data-tone` as styling and test hooks.
- **AppKit / UIKit**: There is no native inline note view. Use an `NSStackView` (AppKit) or `UIStackView` (UIKit) with `spacing` 10 holding an `NSImageView` or `UIImageView` (SF Symbols `info.circle`, `checkmark.circle`, `exclamationmark.triangle`, `isAccessibilityElement = false`) and a vertical stack of labels. Give the container `layer.cornerRadius = 8`, `layer.borderWidth = 1`, a tone-tinted `backgroundColor` at 0.10 alpha, and add a 3pt-wide subview or `CALayer` on the leading edge. Padding needs `edgeInsets` or `layoutMargins`.
- **WinUI 3**: The closest native control is `InfoBar`, which has `Severity` (`Informational`, `Success`, `Warning`, `Error`), `Title`, `Message`, `IsIconVisible` and a built-in severity icon, and sets the `AutomationProperties` and live-region behavior for you. Use it when a dismissable, `IsOpen`-driven banner is acceptable and set `IsClosable="False"`. To match the source look exactly, build a `Border` with `CornerRadius="8"`, `BorderThickness="1,1,1,1"`, `BorderBrush` bound to a `ThemeResource` and `Background` bound to a tone brush at 10% opacity, containing a `Grid` with `ColumnDefinitions` of `Auto` and `*` and `ColumnSpacing="10"`. Draw the 3px accent edge as a `Rectangle Width="3"` in column 0 of an outer grid, or with a `Border` whose `BorderThickness="3,1,1,1"` and a `Border` on the left with `CornerRadius` matching. Put a `FontIcon` (glyphs `&#xE946;` info, `&#xE930;` success, `&#xE7BA;` warning) at `FontSize="14"`, `Foreground` the tone brush, in column 0 (the `Auto` column), with `AutomationProperties.AccessibilityView="Raw"` to hide it, and, in column 1 (the `*` column), a `StackPanel` holding a `TextBlock FontWeight="SemiBold"` title (set `Visibility` to `Collapsed` when empty) and the body `TextBlock TextWrapping="Wrap"`. The `Grid` star column wraps text, which matches `min-w-0 flex-1`. Take tone brushes from `ThemeResource` dictionaries so Light, Dark and HighContrast themes each supply a value. A `Border` is not a tab stop, which matches the source.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/components/callout.tsx` | unverified |

## Design Decisions

**Decision**: Callout is a separate component from Alert, with three tones (`info`, `success`, `warning`) and no error tone, no dismiss control and no `role`.
**Rationale**: The source comment says it is the Alert look narrowed to three tones "for passing information rather than errors", following the ADH Sites elements mockup.
**Approved**: pending

**Decision**: The tone drives three things at once: the left edge, the tint and the icon, with each tone mapped to its own icon glyph.
**Rationale**: The source comment describes a heavier tone-colored left edge and a leading icon in the tone's color; a distinct glyph per tone means the tone is not carried by color alone.
**Approved**: pending

**Decision**: `title` and `children` are rendered only when truthy.
**Rationale**: The source writes `title ? ... : null` and `children ? ... : null`, which keeps empty wrappers out of the DOM. A side effect is that a numeric `0` is dropped.
**Approved**: pending

**Decision**: The module exports `calloutVariants` and the `CalloutTone` type as well as `Callout`.
**Rationale**: The class builder lets other elements reuse the look, and the type lets consumers constrain their own props to the same three tones.
**Approved**: pending

**Decision**: The root is a plain `div` with no `role`, and the icon is `aria-hidden`.
**Rationale**: The source sets neither; a callout is read as ordinary content. The open question on `tone-announcement` records that this leaves the tone unannounced.
**Approved**: pending

## Compliance

| Check | Status | Category |
|---|---|---|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |

`should-separate-ui-logic-and-data` passes: `Callout` only maps a tone to classes through `cva` and to an icon through a lookup table, and delegates class merging to `cn()` from `../lib/utils`. `must-unit-test-business-logic` is partial: the `Callout` block in `site-elements-a.test.tsx` covers title and body, the default tone, all three tones and `className` merging, but not the empty title and body cases, the icon glyphs, `data-tone` or `calloutVariants`. `should-follow-wai-aria-authoring-practices` is partial: the root is a plain `div` with no role, which adds no misleading semantics, but the tone is not exposed to assistive technology (see the open question on `tone-announcement`). `must-meet-wcag-aa-contrast` is partial: the tokens are not measured in the source (see the open question on `contrast`).

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
