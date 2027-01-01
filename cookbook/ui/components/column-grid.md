---
id: 272e4a42-cb29-470b-ac23-6f14ac0d4e70
title: "Column Grid"
type: ingredient
version: 1.0.1
status: review
language: en
created: 2026-12-01
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Layout grid with one column per child (2 to 4); equal, wide-first or wide-last split; stacks to one column below the sm breakpoint; tracks scroll wide content."
platforms:
  - typescript
  - web
tags:
  - ui
  - layout
  - grid
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# Column Grid

## Overview

The shared `ColumnGrid` in `@adh-sdk/ui`: the "Columns" card of the ADH Sites elements mockup (the source comment cites `.cols2` in `docs/planning/2026-12-01-adh-sites-checklist-mockups/elements.html`). It is a CSS grid that lays its children side by side, one column per child element, for two to four columns. A `split` prop chooses how the width is divided: `equal`, `wide-first` (the first column twice the others) or `wide-last` (the last column twice the others). Below the `sm` breakpoint the columns stack into one.

Every track is `minmax(0, ...)`, so wide content such as a code block or a table scrolls inside its own column instead of stretching the grid, per the source comment.

The module exports three names: the `ColumnGrid` component, the `ColumnSplit` type (`"equal" | "wide-first" | "wide-last"`) and `columnGridTemplate(count, split)`, the pure function that builds the `grid-template-columns` value. `ColumnGrid` is stateless and presentational. The site renderer's `columns` element adapter renders it with the `split` prop and the element's rendered children.

## Behavioral Requirements

- **renders-div**: The component MUST render a `div` element.
- **marks-slot**: The component MUST set `data-slot="column-grid"` on the rendered element.
- **marks-split**: The component MUST set a `data-split` attribute on the rendered element whose value is the active `split`.
- **default-split-equal**: With no `split`, the component MUST use `equal`.
- **renders-children**: The component MUST render its children as direct children of the grid element.
- **grid-display**: The component MUST lay out as a CSS grid (`grid`) with a `gap-3` gap between tracks.
- **stacks-narrow**: Below the `sm` breakpoint the component MUST lay out as one column (`grid-cols-1`).
- **columns-from-sm**: From the `sm` breakpoint up, the component MUST apply the `--cols` custom property as `grid-template-columns`.
- **cols-property**: The component MUST set the `--cols` custom property inline to the value `columnGridTemplate` returns for the child count and split.
- **counts-elements**: The component MUST count only valid React elements as columns; text, numbers and other non-element children MUST NOT add a column.
- **count-clamped**: `columnGridTemplate` MUST clamp the column count to a minimum of 2 and a maximum of 4.
- **equal-tracks**: With `equal`, every track MUST be `minmax(0,1fr)`.
- **wide-first-track**: With `wide-first`, the first track MUST be `minmax(0,2fr)` and the others `minmax(0,1fr)`.
- **wide-last-track**: With `wide-last`, the last track MUST be `minmax(0,2fr)` and the others `minmax(0,1fr)`.
- **tracks-shrinkable**: Every track MUST have a minimum of 0 (`minmax(0, ...)`) so overflowing content scrolls inside its column rather than widening the grid.
- **template-joined**: `columnGridTemplate` MUST join the tracks with a single space.
- **merges-classname**: The component MUST merge a consumer `className` with its own classes through `cn()`.
- **exports-template**: The module MUST export `columnGridTemplate` and the `ColumnSplit` type alongside `ColumnGrid`.

## Appearance

- **Corner radius**: none; the grid draws no box of its own.
- **Padding**: none.
- **Font**: none; text inherits from the context.
- **Background**: none (transparent).
- **Foreground/Text**: none; inherited.
- **Border**: none.
- **Shadow**: none.
- **Min/Max size**: no constraints on the grid; each track has a minimum of 0 and shares the width by fraction.

Layout is `grid grid-cols-1 gap-3` (a `0.75rem` gap in the Tailwind default scale), with `sm:[grid-template-columns:var(--cols)]` taking over from the `sm` breakpoint. The `--cols` value is `minmax(0,1fr)` repeated once per column, with one track `minmax(0,2fr)` for `wide-first` or `wide-last`.

## States

| State | Appearance change |
|-------|------------------|
| Default | `equal` split: tracks of `minmax(0,1fr)`, one per child element (2 to 4) |
| Split `wide-first` | First track becomes `minmax(0,2fr)` |
| Split `wide-last` | Last track becomes `minmax(0,2fr)` |
| Narrow viewport (below `sm`) | One column; children stack in source order |
| Pressed | Not applicable: ColumnGrid is a layout container with no pressed styling. |
| Disabled | Not applicable: ColumnGrid is not a control and has no disabled styling. |
| Focused | Not applicable: ColumnGrid is not focusable and has no focus styling. |
| Loading | Not applicable: ColumnGrid has no loading styling. |

## Accessibility

- **Role/trait**: none is set; the element is a plain `div`, so it adds no landmark or role.
- **Reading order**: the grid never reorders children, so DOM order, stacked order and left-to-right order are the same.
- **Label requirements**: Not applicable: ColumnGrid has no text of its own and is not interactive; accessible content is its children's.
- **State announcements**: Not applicable: ColumnGrid has no internal state that changes.
- **Tap target**: Not applicable: ColumnGrid is not interactive, so the 44×44pt minimum does not apply.
- **Not focusable**: the element has no `tabindex` and no handlers of its own.

## Conformance Test Vectors

The vectors come from the `ColumnGrid` block in `packages/web/packages/ui/src/__tests__/site-elements-a.test.tsx` (tests "renders its children in a grid that stacks below sm", "sets the template for each split" and "clamps the column count to 2 through 4"), plus vectors derived from the source.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| column-grid-001 | renders-div, marks-slot, renders-children, grid-display, stacks-narrow, columns-from-sm | Test "renders its children in a grid that stacks below sm": two child `div` elements, no props | An element with `data-slot="column-grid"` has classes `grid`, `grid-cols-1` and `sm:[grid-template-columns:var(--cols)]`, and 2 children |
| column-grid-002 | equal-tracks, cols-property, default-split-equal | Test "sets the template for each split": `equal`, three children | `--cols` is `minmax(0,1fr) minmax(0,1fr) minmax(0,1fr)` |
| column-grid-003 | wide-first-track, cols-property | Same test: `split="wide-first"`, three children | `--cols` is `minmax(0,2fr) minmax(0,1fr) minmax(0,1fr)` |
| column-grid-004 | wide-last-track, cols-property | Same test: `split="wide-last"`, three children | `--cols` is `minmax(0,1fr) minmax(0,1fr) minmax(0,2fr)` |
| column-grid-005 | count-clamped | Test "clamps the column count to 2 through 4": `columnGridTemplate(1)` | `minmax(0,1fr) minmax(0,1fr)` |
| column-grid-006 | count-clamped | Same test: `columnGridTemplate(6)` split on spaces | 4 tracks |
| column-grid-007 | marks-split | Render `<ColumnGrid split="wide-last">` with two children | `data-split="wide-last"` on the grid element |
| column-grid-008 | counts-elements | Children: one `div` and the text `plain` | `--cols` is `minmax(0,1fr) minmax(0,1fr)` (one element, clamped to 2); the text adds no track |
| column-grid-009 | wide-first-track, count-clamped | `columnGridTemplate(0, "wide-first")` | `minmax(0,2fr) minmax(0,1fr)` |
| column-grid-010 | merges-classname | `className="mt-4"` | Class list contains `mt-4` and `grid` |
| column-grid-011 | template-joined, wide-last-track | `columnGridTemplate(4, "wide-last")` | `minmax(0,1fr) minmax(0,1fr) minmax(0,1fr) minmax(0,2fr)` |
| column-grid-012 | default-split-equal, marks-split | Render with no `split` | `data-split="equal"` |

## Edge Cases

- **No children.** `Children.toArray` yields nothing, the count is 0 and `columnGridTemplate` clamps it to 2, so `--cols` holds two `minmax(0,1fr)` tracks over an empty grid. Behavior MUST match the clamp.
- **One child.** The count is clamped up to 2, so the single child fills the first of two equal tracks and the second track stays empty. A one-child `wide-first` still makes the first track `2fr`.
- **More than four children.** The template is clamped to 4 tracks. Extra children are not rejected; the grid places them on a further row under normal grid auto-placement, in the implicit tracks. This is the CSS consequence of the clamp, not separate source logic.
- **Non-element children.** Strings, numbers, `null` and booleans are not valid elements and are not counted, though text children are still rendered inside the grid.
- **Fragments.** A fragment is one valid element, so it counts as one column even if it contains several nodes.
- **Out-of-range count passed directly.** `columnGridTemplate` clamps any number (0, negative, 99) into 2 through 4. `NaN` is not handled specially: `Math.max` and `Math.min` return `NaN`, so `Array.from({ length: NaN })` yields no tracks. The template is an empty string for `equal` and `wide-last` (the write at index `NaN - 1` is not a track) and a single `minmax(0,2fr)` for `wide-first` (the write at index 0 adds one track).
- **Unknown split.** `split` is typed to three values. An untyped value outside them matches neither `wide-first` nor `wide-last`, so the tracks are equal while `data-split` still carries the given value.
- **Wide content.** Because tracks are `minmax(0, ...)`, an overflowing child such as a code block or a table overflows within its column's box and is expected to scroll there; the grid does not widen.
- **Narrow viewport.** Below `sm` the `--cols` property is set but unused, and the grid is one column.
- **Concurrent access.** Not applicable: the component is a synchronous render of props and holds no shared state.
- **Error and offline states.** Not applicable: the component performs no I/O and has no failure path of its own.
- **Prop order.** `className` is passed through `cn()` with the base classes; no remaining props are spread, so ids and other attributes are not forwarded.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `split` | `"equal" \| "wide-first" \| "wide-last"` | `"equal"` | How the width is divided: all tracks equal, the first track twice the others, or the last track twice the others. |
| `children` | `ReactNode` | none | The columns; each valid element becomes one column. |
| `className` | `string` | none | Extra classes merged with the grid classes. |

`columnGridTemplate(count: number, split: ColumnSplit = "equal"): string` takes the column count (clamped to 2 through 4) and the split, and returns the `grid-template-columns` string.

## Deep Linking

Not applicable: ColumnGrid is a layout container with no navigation behavior or URL.

## Localization

Not applicable: ColumnGrid renders no strings of its own; its content is the consumer's children.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: ColumnGrid has no animation or transition. |
| Increase Contrast | Not applicable: ColumnGrid draws no color, border or text. |
| Differentiate Without Color | Not applicable: ColumnGrid uses no color to carry meaning. |

## Feature Flags

Not applicable: ColumnGrid is a primitive library component; the source contains no flag check, and flagging belongs to consuming applications.

## Analytics

Not applicable: ColumnGrid is static, has no handlers and emits no events.

## Privacy

- **Data collected**: None.
- **Storage**: None.
- **Transmission**: None; the component renders its children locally.
- **Retention**: Not applicable.

## Logging

Not applicable: ColumnGrid has no logic that could fail and the source logs nothing.

## Platform Notes

- **SwiftUI**: There is no direct equivalent of a count-driven fractional grid. Use an `HStack` of children with `.frame(maxWidth: .infinity)` for equal columns and a layout weight for the wide column, or a custom `Layout` that divides the proposed width by 1 or 2 and gives the wide column twice the others. For the stack-below-`sm` behavior use `ViewThatFits` over a `VStack` and the `HStack`, or switch on `horizontalSizeClass`. Set the spacing to 12 points. Add `.frame(minWidth: 0)` and wrap wide content in a `ScrollView(.horizontal)` so it scrolls inside its column.
- **Compose**: Use a `Row` whose children take `Modifier.weight(1f)` or `Modifier.weight(2f)` for the wide column, with `Arrangement.spacedBy(12.dp)`. For the narrow layout use `BoxWithConstraints` and switch to a `Column` when `maxWidth` is below 640.dp. A weighted child with `fillMaxWidth` shrinks to its share, and wide content needs `Modifier.horizontalScroll` to scroll inside it.
- **React/Web**: Source is `packages/web/packages/ui/src/components/column-grid.tsx`: a function component that counts valid element children with `Children.toArray` and `isValidElement`, writes the template to an inline `--cols` custom property, and lets Tailwind apply it from the `sm` breakpoint with `sm:[grid-template-columns:var(--cols)]`. `cn()` from `../lib/utils` merges classes. It sets `data-slot` and `data-split` for styling hooks. It has no state and no `"use client"` directive, so it renders in server components. `columnGridTemplate` is exported as a pure helper for tests and other callers.
- **AppKit / UIKit**: Use an `NSStackView` (AppKit) or `UIStackView` (UIKit) with `.horizontal` orientation, `distribution = .fill` and `spacing = 12`. Give equal columns equal-width constraints, and the wide column a `widthAnchor` multiplier of 2 against a sibling. For the narrow layout, switch `axis` to `.vertical` when `traitCollection.horizontalSizeClass` is compact or the width falls below 640 points. A stack view does not clip, so put wide content in its own `NSScrollView` or `UIScrollView`.
- **WinUI 3**: Use a `Grid` with `ColumnSpacing="12"` and one `ColumnDefinition` per child: `Width="*"` for equal columns, with `Width="2*"` on the first or last for `wide-first` or `wide-last`. Place each child with `Grid.Column`. A star column measures its content with unbounded width and can grow past its share, which is the case `minmax(0, ...)` prevents on the web, so set `MinWidth="0"` on each `ColumnDefinition` and put wide content such as a code block or a table in a `ScrollViewer` with `HorizontalScrollBarVisibility="Auto"` inside the cell. For the stack below 640 epx, define two `VisualState` entries in a `VisualStateManager`, one with `AdaptiveTrigger MinWindowWidth="640"` that holds the column layout, and a default state whose `Setter` entries move each child to `Grid.Row="0, 1, 2"` and `Grid.Column="0"`, and set the extra `ColumnDefinition` widths to 0. Because a `Grid` has fixed definitions, building the columns in code for a variable child count is easier; `ItemsRepeater` with `UniformGridLayout` suits equal columns only and has no wide-column option. A `Grid` is not a tab stop, so keyboard order follows the child order, which matches the source.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/components/column-grid.tsx` | unverified |

## Design Decisions

**Decision**: Column count comes from the number of valid element children, clamped to 2 through 4, rather than from a `columns` prop.
**Rationale**: The source comment describes "one column per child (2 to 4)", so the content decides the count and the caller never has to keep a prop and the children in step. The clamp holds the layout to the range the mockup shows.
**Approved**: pending

**Decision**: The template is written to an inline `--cols` custom property and applied only from `sm`, instead of setting `grid-template-columns` inline.
**Rationale**: An inline `grid-template-columns` would apply at every width and could not be overridden by a breakpoint, so the stack below `sm` would be impossible. The custom property keeps the dynamic value inline while the breakpoint stays in the class list.
**Approved**: pending

**Decision**: Every track is `minmax(0, ...)` instead of a bare `fr`.
**Rationale**: The source comment says wide content (a code block, a table) then scrolls inside its column instead of stretching the grid. A bare `1fr` has an automatic minimum of its content width and would let the content widen the track.
**Approved**: pending

**Decision**: The wide column is a fixed `2fr` against `1fr`, and only the first or last column can be wide.
**Rationale**: The source offers `wide-first` and `wide-last` only, following the mockup's `.cols2` card; no arbitrary ratios are supported.
**Approved**: pending

**Decision**: `columnGridTemplate` is exported as a pure function.
**Rationale**: It holds the clamping and track rules in one testable place, which the source tests call directly with counts of 1 and 6 without rendering.
**Approved**: pending

**Decision**: Extra children beyond four are not trimmed or rejected.
**Rationale**: The source clamps only the template. The renderer's adapter passes all of an element's children, so a fifth child is placed on a new row by grid auto-placement rather than dropped.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |

`should-separate-ui-logic-and-data` passes: `columnGridTemplate` holds the pure track and clamp logic, `ColumnGrid` only counts element children and renders a `div`, and class merging is delegated to `cn()` from `../lib/utils`. `must-unit-test-business-logic` is partial: three tests in `site-elements-a.test.tsx` cover the grid classes, all three splits at three children and the clamp at 1 and 6, but nothing asserts `data-split`, non-element children, `className` merging, or the zero-children case. `should-follow-wai-aria-authoring-practices` passes because the grid is a plain `div` that adds no role and never reorders its children, so reading order matches visual order.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.0 | 2026-12-01 | Mike Fullerton | Initial creation from column-grid.tsx |
