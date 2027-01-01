---
id: 3013c968-1210-4506-a63b-e0e679b5874c
title: "KeyValueList"
type: ingredient
version: 1.0.2
status: review
language: en
created: 2026-12-01
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Two-column description list: muted keys sized to the widest key on the left, values filling the rest on the right, 18px column gap and 4px row gap."
platforms:
  - typescript
  - web
tags:
  - ui
  - key-value-list
  - data
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# KeyValueList

## Overview

The shared `KeyValueList` in `@adh-sdk/ui`: a read-only list of label and value pairs, drawn as a two-column grid. Per the source comment it "follows the Key/value card in the ADH Sites elements mockup" (`.kv` in `elements.html`): a `dl` grid whose key column is "sized to its widest key and muted", with the value column "taking the rest".

It takes an `items` array of `KeyValueItem` objects, each with a `key` and a `value`, both typed `ReactNode`, so a pair may hold plain text, numbers or rich content. An optional `className` is merged onto the root. The component is stateless and presentational. In the repo, the ADH Sites renderer's `key-value` element adapter builds the `items` array from either an object of scalars or a list of label and value pairs, then renders this component.

## Behavioral Requirements

- **renders-description-list**: The component MUST render a `dl` element as its root.
- **marks-slot**: The component MUST set `data-slot="key-value-list"` on the root element.
- **key-element**: The component MUST render each item's `key` inside a `dt` element.
- **value-element**: The component MUST render each item's `value` inside a `dd` element.
- **pair-count**: The component MUST render exactly one `dt` and one `dd` per entry in `items`.
- **item-order**: The component MUST render pairs in the order of the `items` array, with each `dt` immediately followed by its `dd`.
- **no-pair-wrapper**: The component MUST NOT wrap a pair in an element of its own; the `dt` and `dd` are direct children of the `dl`.
- **two-column-grid**: The root MUST be a CSS grid with two columns: the first sized `max-content`, the second `minmax(0, 1fr)`.
- **key-column-width**: The key column MUST be as wide as the widest key, because its track is `max-content`.
- **column-gap**: The root MUST separate the two columns by 18px.
- **row-gap**: The root MUST separate consecutive pairs by 4px.
- **root-font-size**: The root MUST set its text size to 0.8rem.
- **root-margin**: The root MUST have zero margin, overriding the browser default margin on a `dl`.
- **key-muted**: Each `dt` MUST carry the `text-apt-text-muted` class.
- **value-text-color**: Each `dd` MUST carry the `text-apt-text` class.
- **value-margin**: Each `dd` MUST have zero margin, overriding the browser default start margin on a `dd`.
- **value-wrapping**: Each `dd` MUST allow long unbroken text to break across lines (`break-words`).
- **value-shrinks**: The value column MUST be allowed to shrink below its content width (its track minimum is 0), so a long value cannot push the list wider than its container.
- **accept-rich-content**: The component MUST render a `ReactNode` placed in `key` or `value` (a string, a number, or an element) as the content of its `dt` or `dd`.
- **empty-items**: With an empty `items` array, the component MUST render an empty `dl` and no `dt` or `dd`.
- **class-merge**: The component MUST merge a supplied `className` after its own classes through `cn()` from `../lib/utils`, so a consumer class can override a default.
- **positional-keys**: The component SHOULD identify each pair for React reconciliation by its array index, as the source does; the consequence is covered in Design Decisions.
- **keys-not-deduplicated**: The component MUST NOT merge or reject items whose `key` values are equal; each item renders its own pair.

## Appearance

- **Corner radius**: None. The list draws no box, so it has no corners.
- **Padding**: None on the root or on either cell. All spacing comes from the grid gaps.
- **Font**: Inherited family and weight; size 0.8rem on the root, inherited by both cells.
- **Background**: None; the root and cells are transparent.
- **Foreground/Text**: Keys use `apt-text-muted`; values use `apt-text`. Both are Tailwind color tokens from the `apt` theme, whose concrete values are defined outside this file.
- **Border**: None.
- **Shadow**: None.
- **Min/Max size**: No explicit constraints. The key column is as wide as the widest key; the value column has a minimum of 0 and takes the remaining width. The root is a block-level grid, so it spans its container.
- **Spacing**: 18px between the key and value columns, 4px between pairs. Margins on the root and on each `dd` are 0.

## States

Not applicable: `KeyValueList` is inert. It holds no state, has no props for pressed, disabled, focused or loading, and its source defines no interactive handlers and no hover, active or focus styles. Its only variation is the content of `items` and `className`.

| State | Appearance change |
|-------|------------------|
| Default | The only state. Muted keys left, values right. |
| Pressed | Not applicable: no interaction handler in source. |
| Disabled | Not applicable: no disabled prop in source. |
| Focused | Not applicable: no focusable element is rendered. |
| Loading | Not applicable: no loading prop; items are supplied synchronously. |
| Empty | An `items` array of length 0 renders an empty grid with no visible content. |

## Accessibility

- **semantic-structure**: The component uses the native `dl`, `dt` and `dd` elements, so assistive technology can announce the list as a set of terms and descriptions without any added ARIA.
- **no-aria**: The source adds no `role`, `aria-label` or `aria-labelledby`; the list relies on its native semantics and on the text of its keys.
- **keyboard**: Not applicable: the component renders no interactive element, so it has no tab stop and no key handling. Any interactive `ReactNode` a consumer places in a `key` or `value` brings its own keyboard behavior.
- **tap-target**: Not applicable: no element in the component is a pointer target; the 44×44pt minimum applies to controls a consumer places inside a cell.
- **text-contrast**: NEEDS REVIEW: Not implemented in source. The component sets the key color to `text-apt-text-muted` and the value color to `text-apt-text` at 0.8rem, but the source does not state the resolved values of those tokens or the background they sit on; a contrast measurement of `apt-text-muted` against each page and card background in light and dark themes would settle whether it meets the WCAG 2.1 AA 4.5:1 ratio for text this size.
- **list-name**: The `dl` has no accessible name, and the props type allows only `items` and `className`, so a consumer cannot supply `aria-label` or `aria-labelledby`. The list is a non-interactive group of terms and descriptions whose meaning comes from its keys.

## Conformance Test Vectors

Vectors kv-001 and kv-002 are derived from the assertions in `site-elements-a.test.tsx` (`describe('KeyValueList')`, test "renders a dl with a muted key column"). The remaining vectors are derived directly from the component source; the test file has no assertion for them.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| kv-001 | renders-description-list, key-element, value-element, pair-count | Render with `items` of two pairs: Model / default and Workers / 4. Test: "renders a dl with a muted key column". | The container holds a `dl` with 2 `dt` and 2 `dd`; the first `dt` has text "Model"; the second `dd` has text "4". |
| kv-002 | key-muted | Same render as kv-001. Test: "renders a dl with a muted key column". | The first `dt` has class `text-apt-text-muted`. |
| kv-003 | marks-slot | Render with any single pair. | The root `dl` has attribute `data-slot` equal to `key-value-list`. |
| kv-004 | item-order, no-pair-wrapper | Render with items A / 1, B / 2, C / 3. | The `dl` children, in order, are dt "A", dd "1", dt "B", dd "2", dt "C", dd "3", with no other element between them. |
| kv-005 | empty-items | Render with `items` equal to an empty array. | A `dl` is present with 0 children; no `dt` or `dd`. |
| kv-006 | class-merge, two-column-grid | Render with `className="mt-4"`. | The root class list contains `grid`, `grid-cols-[max-content_minmax(0,1fr)]` and `mt-4`. |
| kv-007 | column-gap, row-gap, root-font-size, root-margin | Render with any pair. | The root class list contains `gap-x-[18px]`, `gap-y-1`, `text-[0.8rem]` and `m-0`. |
| kv-008 | value-text-color, value-margin, value-wrapping | Render with one pair. | The `dd` class list contains `text-apt-text`, `m-0` and `break-words`. |
| kv-009 | accept-rich-content | Render with a pair whose value is an element, a `strong` containing "Live". | The `dd` contains a `strong` element with text "Live". |
| kv-010 | keys-not-deduplicated | Render with two items that both have key "Region" and values "eu" and "us". | Two `dt` elements with text "Region" and two `dd` elements, "eu" and "us", in that order; no error is raised. |
| kv-011 | pair-count, accept-rich-content | Render with a pair whose value is the number 0. | The `dd` has text "0" (a zero value still renders its cell). |

## Edge Cases

- **Empty items (MUST)**: An empty `items` array renders an empty `dl` with no pairs; it does not throw and does not render a placeholder.
- **Null or empty value (MUST)**: A `key` or `value` of `null`, `undefined`, `false` or an empty string still produces its `dt` or `dd`, with empty content, because the component always renders both cells for each item. The source has no filter, so a missing value leaves a blank cell next to its key.
- **Zero as a value (MUST)**: The number 0 renders as "0"; the component does not test truthiness.
- **Long unbroken value (MUST)**: A value with no break opportunities wraps within the value column (`break-words`), and the 0 minimum on the value track keeps the list inside its container.
- **Long key (MUST widen the key column)**: The key column is `max-content`, so one very long key makes the whole key column that wide and leaves less room for values. The source has no key truncation or wrapping rule for this case, and the key cell has no `break-words`.
- **Duplicate keys (MUST)**: Items with equal keys each render a pair; nothing merges them.
- **Reordered or filtered items (SHOULD be aware)**: Because pairs are keyed by array index, a consumer that reorders or removes items while the pairs hold uncontrolled state (for example an input in a value) may see that state stay with the position rather than with the item.
- **Concurrent access**: Not applicable: the component is a pure function of its props, with no shared mutable state, timers or subscriptions.
- **Error states**: Not applicable: the component makes no network, file or storage call, and its source has no try or catch. Shape validation of the input happens in the caller; the site-renderer adapter throws `ElementShapeError` before this component is rendered.
- **Offline or disconnected state**: Not applicable: the component performs no I/O.
- **Boundary values**: No minimum or maximum on the number of items; the source does not paginate, virtualize or cap the list, so a very large array renders every pair.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `items` | `KeyValueItem[]` (each `{ key: ReactNode, value: ReactNode }`) | none (required) | The pairs to render, in order. |
| `className` | `string` | `undefined` | Extra classes merged after the defaults on the root `dl`. |

## Deep Linking

Not applicable: the component is a presentational list; it has no route, URL or navigation behavior in its source.

## Localization

Not applicable: the component renders no strings of its own. Every key and value is supplied by the caller as a `ReactNode`, so localization belongs to the caller.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: the component has no animation or transition. |
| Increase Contrast | No dedicated handling in source; colors come from the `apt` tokens, so any high-contrast variation is defined by the theme, not this component. |
| Differentiate Without Color | Not applicable: key and value are distinguished by column position and by color; the source adds no color-only status meaning. |

## Feature Flags

Not applicable: the component reads no flag; it always renders.

## Analytics

Not applicable: the source emits no events and holds no handlers.

## Privacy

- **Data collected**: None. The component only displays what the caller passes in.
- **Storage**: None; it keeps no state and writes nothing.
- **Transmission**: None; it makes no network request.
- **Retention**: Not applicable, since nothing is stored.

## Logging

Not applicable: the source contains no logging calls.

## Platform Notes

- **SwiftUI**: Use a `Grid` with `GridRow` for each pair, `horizontalSpacing: 18` and `verticalSpacing: 4`. Put the key in a `Text` with `.foregroundStyle(.secondary)` and `.gridColumnAlignment(.leading)`; `Grid` sizes a column to its widest cell, which matches `max-content`. Give the value `.frame(maxWidth: .infinity, alignment: .leading)` and set `.font(.system(size: 12.8))` (0.8rem at 16px). SwiftUI wraps long text by word and, when a word is too long, truncates; use `.lineLimit(nil)` and `.fixedSize(horizontal: false, vertical: true)` so values wrap. Add `.accessibilityElement(children: .combine)` on each `GridRow` so VoiceOver reads a key with its value, since `Grid` has no description-list role.
- **Compose**: Compose has no grid with a content-sized column and a fill column, so build each pair as a `Row` with a key `Text` measured against a shared width. The simplest route is `Layout` that measures all keys, takes the maximum, then places values in the remaining width; or use `Row` with `Modifier.width(IntrinsicSize.Max)` on the key column inside a `Column` wrapped in `Modifier.width(IntrinsicSize.Max)`. Use `Arrangement.spacedBy(18.dp)` between the cells and `Arrangement.spacedBy(4.dp)` between rows, `fontSize = 12.8.sp`, and `MaterialTheme.colorScheme.onSurfaceVariant` for the muted key per [Material Design 3](https://m3.material.io/). Compose `Text` wraps by default.
- **React/Web**: Source is `packages/web/packages/ui/src/components/key-value-list.tsx`, a plain function component with no `"use client"` directive and no state, so it renders in server components. It exports `KeyValueList`, `KeyValueListProps` and `KeyValueItem`. Layout and colors are Tailwind utilities, merged through `cn()` from `../lib/utils`, with the `apt-text` and `apt-text-muted` tokens from the project theme; the arbitrary grid template `grid-cols-[max-content_minmax(0,1fr)]` carries the layout. It uses a `Fragment` per pair so the `dt` and `dd` stay direct children of the `dl`, which is the content model the HTML spec allows (a `div` wrapper is also allowed in current HTML but this source does not use one). `site-elements-a.test.tsx` tests it, with jsdom checking class names because it cannot compute Tailwind styles.
- **AppKit / UIKit**: There is no native two-column description list. In UIKit, use a `UIStackView` (vertical, `spacing = 4`) of horizontal stack views, each holding a key `UILabel` (`textColor = .secondaryLabel`) and a value `UILabel` (`numberOfLines = 0`); to align the key column, set the same width constraint on every key label equal to the widest key, measured with `sizeThatFits`, or use `UICollectionViewCompositionalLayout` with a fixed first column. In AppKit use `NSGridView` with `columnSpacing = 18` and `rowSpacing = 4`: it sizes the first column to its widest cell automatically, and `column(at: 1).xPlacement = .fill`. Set the font to 12.8pt and the key color to `.secondaryLabelColor`. Neither toolkit has a description-list accessibility role, so group each pair with `isAccessibilityElement` and a combined `accessibilityLabel`.
- **WinUI 3**: Use a `Grid` with two `ColumnDefinition` entries, `Width="Auto"` for the keys (the Auto track sizes to the widest key, matching `max-content`) and `Width="*"` for the values (a star track takes the remaining width and can shrink, matching `minmax(0, 1fr)`), with `ColumnSpacing="18"` and `RowSpacing="4"`. Repeat the rows from data with an `ItemsRepeater` whose layout is a custom `Layout`, or build the rows in a `Grid` with a `RowDefinition Height="Auto"` per pair; an `ItemsRepeater` over a `StackLayout` loses the shared Auto column, so use `Grid.IsSharedSizeScope`-style sharing instead: wrap each pair in a `Grid` with `ColumnDefinition SharedSizeGroup="keys" Width="Auto"` inside a parent with `Grid.IsSharedSizeScope="True"`, which is the XAML pattern that keeps every pair's key column the same width. Key `TextBlock` with `Foreground="{ThemeResource TextFillColorSecondaryBrush}"` and value `TextBlock` with `Foreground="{ThemeResource TextFillColorPrimaryBrush}"`, both with `FontSize="12.8"` and the value with `TextWrapping="Wrap"` (use `IsTextSelectionEnabled="True"` if values should be copyable). Theme resources supply Light, Dark and HighContrast values, so the muted brush is the place to confirm contrast per [Fluent 2](https://fluent2.microsoft.design/). `TextBlock` is not a tab stop and has no visual states, which matches the inert source. Narrator has no description-list role, so set `AutomationProperties.Name` on each pair's container to the combined key and value text, and consider `AutomationProperties.AccessibilityView="Content"` on the repeater so the pairs are announced as a list.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/components/key-value-list.tsx` | unverified |

## Design Decisions

**Decision**: The list is a native `dl` with `dt` and `dd` children, laid out by CSS grid, with no wrapper element around a pair.
**Rationale**: A single grid with two tracks lets the key column size to the widest key across every row, which wrapped pairs could not do without subgrid. The source comment ties the layout to the `.kv` card in the elements mockup.

**Decision**: The key track is `max-content` and the value track is `minmax(0,1fr)`.
**Rationale**: `max-content` sizes keys to the widest key as the mockup requires, while the `0` minimum on the value track lets long values wrap inside the container instead of forcing the grid wider than it.

**Decision**: Both `key` and `value` are `ReactNode`, not strings.
**Rationale**: Callers can pass formatted content, such as a badge or a link, without a new prop. The renderer adapter in `site-renderer` passes strings and scalar text.

**Decision**: Pairs are keyed by array index (`Fragment key={i}`) rather than by the item key.
**Rationale**: `key` is a `ReactNode`, which cannot serve as a React key, and items have no id. The cost is that reordering or removing items can carry state in a cell to the wrong pair; this is acceptable for static display content and is technical debt for any consumer who puts controls in a cell.

**Decision**: Only `items` and `className` are accepted; the root accepts no other `dl` props.
**Rationale**: The source props type is closed, which keeps the component a fixed shape. The cost is that a consumer cannot add an `aria-label` or `id` to the list (see `list-name`).

**Decision**: Coverage is a single test beside the component, shared with five sibling elements in `site-elements-a.test.tsx`.
**Rationale**: Evidence for the Compliance rating of `unit-test-coverage`: the test covers structure and the muted key class only, so the layout, wrapping and empty-list vectors in this recipe (kv-003 to kv-011) have no test yet.

**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |

`should-separate-ui-logic-and-data` passes: the component only maps `items` to a `dl` grid and holds no data shaping; the renderer's `key-value` adapter does that, and class merging is delegated to `cn()` from `../lib/utils`. `must-unit-test-business-logic` is partial: `site-elements-a.test.tsx` has one KeyValueList test, which covers the element structure, the pair count and the muted key class, while the grid template, gaps, value classes, empty list and rich-content cases are untested. `should-follow-wai-aria-authoring-practices` passes because the list uses native `dl`, `dt` and `dd` elements. `must-meet-wcag-aa-contrast` is partial because the source fixes the token names but not their resolved colors, so the ratio cannot be confirmed from this file; see the open question on `text-contrast`.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.1 | 2026-12-02 | Mike Fullerton | kv-001's sample value names no model |
