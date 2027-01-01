---
id: 49cc1b1a-d756-441f-ae9d-75971876472a
title: "TableSkeleton"
type: ingredient
version: 1.0.1
status: review
language: en
created: 2026-12-03
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A full-pane table's loading placeholder: a header bar and a set number of pulsing rows, announced as a status."
platforms:
  - typescript
  - web
tags:
  - loading
  - placeholder
  - table
depends-on:
  - 4a3761c5-5809-43c9-9a45-6f91fe82ae97
related: []
references: []
approved-by: ""
approved-date: ""
---

# TableSkeleton

## Overview

TableSkeleton is the loading state of a full-pane table. While the table's rows are still being read, it draws a short header bar and a column of full-width placeholder rows inside a bordered box, in the table's own shape, so the pane does not jump when the rows arrive. The placeholder blocks are the Skeleton primitive ([adhsdk.ingredient.ui.components.display.skeleton](cookbook:4a3761c5-5809-43c9-9a45-6f91fe82ae97)), which pulses. Because the blocks say nothing, the caller gives the component a `label` ("Loading data") that a screen reader announces as a status. The Sites feature uses it for its sites list, Data, Files, Archived, Settings and Layout panes.

## Behavioral Requirements

- **status-role**: The component MUST render its root container with the `status` role.
- **status-label**: The component MUST set the root container's accessible name to the `label` prop, verbatim.
- **header-bar**: The component MUST render exactly one header placeholder as the first child of the root: 16px tall and one third of the container's width.
- **row-count**: The component MUST render exactly `rows` row placeholders after the header placeholder.
- **default-rows**: The component MUST render 5 row placeholders when `rows` is not provided.
- **row-shape**: Each row placeholder MUST be 28px tall and span the container's full width.
- **placeholder-pulse**: Every placeholder (the header and each row) MUST be a Skeleton primitive, so each pulses.
- **row-gap**: The component MUST stack the header and the rows in a single column with an 8px gap between consecutive placeholders.
- **bordered-box**: The component MUST draw the column inside a box with a 1px border in the neutral border color, a large corner radius (8px) and 12px padding on every side.
- **class-merge**: The component MUST merge the `className` prop into the root container's classes, so a caller can size or place the box.
- **no-interaction**: The component MUST NOT contain any focusable or interactive element.

## Appearance

- **Corner radius**: 8px (`rounded-lg`) on the outer box; each placeholder carries the Skeleton primitive's own 6px radius (`rounded-md`).
- **Padding**: 12px on every side (`p-3`).
- **Font**: Not applicable: the component renders no text.
- **Background**: The outer box has no background of its own; each placeholder is the Skeleton primitive's `apt-surface-2` fill.
- **Foreground/Text**: Not applicable: the component renders no text or icons.
- **Border**: 1px, `apt-border` (the neutral border/divider token).
- **Shadow**: None.
- **Min/Max size**: Header placeholder 16px tall (`h-4`) at one third of the width (`w-1/3`); each row 28px tall (`h-7`) at full width (`w-full`); 8px gap between placeholders (`gap-2`). The box's overall width comes from its container and from `className`.

**Design tokens**: the `apt-*` classes are semantic tokens the host project's Tailwind config must define; each maps to a platform-neutral color role:
- `apt-border`: neutral border/divider color (the outer box)
- `apt-surface-2`: secondary surface fill (each placeholder, through the Skeleton primitive)

## States

| State | Appearance change |
|-------|------------------|
| Default | The bordered box with a header bar and `rows` pulsing rows |
| Pressed | Not applicable: the component is not interactive. |
| Disabled | Not applicable: the component has no disabled form. |
| Focused | Not applicable: the component holds no focusable element. |
| Loading | The component is itself a loading state; it has no further loading form. The caller replaces it with the table once the rows arrive. |

## Accessibility

- **Role**: The root carries the `status` role, a polite live region, so assistive technology announces it without moving focus.
- **Label**: The root's accessible name is the `label` prop. The placeholders carry no text, so the label is the only thing a screen reader hears; a caller MUST pass a label that names what is loading (the Sites panes pass "Loading sites", "Loading data", "Loading files", "Loading archived sites", "Loading the settings" and "Loading the layout").
- **Keyboard**: The component holds nothing focusable and is skipped in the tab order.
- **Minimum tap target**: Not applicable: the component contains no interactive control.
- **Contrast**: The placeholders are decorative and carry no information, so WCAG 2.1 non-text contrast (3:1) does not bind them; the `apt-border` and `apt-surface-2` tokens are named only, with no resolved values in source.
- **Reduced motion**: The pulse comes from the Skeleton primitive's `animate-pulse` class; the component adds no reduced-motion handling of its own (see Accessibility Options).

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| table-skeleton-001 | status-role, status-label | `label="Loading data"` | `getByRole("status", { name: "Loading data" })` finds the root container |
| table-skeleton-002 | default-rows, header-bar | `label="Loading files"` (no `rows`) | The root holds 6 Skeleton elements: the first has the `h-4 w-1/3` classes, the other 5 have `h-7 w-full` |
| table-skeleton-003 | row-count | `label="Loading sites"` `rows={3}` | The root holds 4 Skeleton elements: 1 header and 3 rows |
| table-skeleton-004 | row-count | `label="Loading"` `rows={0}` | The root holds exactly 1 Skeleton element, the header; no row placeholders |
| table-skeleton-005 | placeholder-pulse, row-shape | `label="Loading"` `rows={2}` | Every child carries `data-slot="skeleton"` and the `animate-pulse` class; both rows carry `h-7 w-full` |
| table-skeleton-006 | bordered-box, row-gap | `label="Loading"` | The root's classes include `flex`, `flex-col`, `gap-2`, `rounded-lg`, `border`, `border-apt-border` and `p-3` |
| table-skeleton-007 | class-merge | `label="Loading"` `className="mx-4"` | The root's classes include `mx-4` alongside the base classes |
| table-skeleton-008 | no-interaction | `label="Loading"` `rows={5}` | The root contains no element with a non-negative `tabIndex`, and tabbing through the page never lands inside it |

## Edge Cases

- **Empty label** (`label=""`): The status region has an empty accessible name and a screen reader announces nothing for it. The component does not guard against this (MUST, by the **status-label** requirement, pass the value through verbatim); the caller is responsible for a non-empty label.
- **Zero rows** (`rows={0}`): The component MUST render only the header placeholder inside the box (table-skeleton-004).
- **Negative or fractional rows**: `rows` is passed to `Array.from({ length: rows })`, which treats a negative length as 0 and truncates a fraction, so `rows={-1}` renders only the header and `rows={2.7}` renders 2 rows. A non-finite value such as `Infinity` throws a `RangeError`. This is the behavior the source has; the component SHOULD be given a whole number from 0 up, because nothing in the Sites feature passes anything else.
- **Very large rows**: The component draws every row it is asked for and does not cap the count; the box grows past the pane and scrolls with it (SHOULD stay at the handful of rows a pane shows at once; the Sites feature passes 3 or the default 5).
- **Concurrent access**: Not applicable: the component is a stateless render of its props with no shared state.
- **Error states**: Not applicable: the component fetches nothing and cannot fail; the caller swaps it for an error view when its read fails (the Sites panes show a "Couldn't load …" message with Try again).
- **Offline or disconnected**: Not applicable: the component makes no network request; how long it stays up is the caller's concern.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `label` | string | (required) | The status a screen reader announces while the table loads |
| `rows` | number | `5` | How many placeholder rows to draw beneath the header bar |
| `className` | string | `undefined` | Extra classes merged into the root container |

## Deep Linking

Not applicable: TableSkeleton is a passive loading placeholder with no route or navigable state of its own.

## Localization

TableSkeleton holds no strings of its own. Its only text is the `label` prop, which the caller supplies already translated.

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| (none) | (none) | The component has no built-in strings; `label` comes from the caller |

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | The component adds no handling of its own; whether the pulse stops depends on the Skeleton primitive's `animate-pulse` class and the host's reduced-motion styles. |
| Increase Contrast | No change; the placeholders are decorative. |
| Differentiate Without Color | No change; the placeholders carry no meaning in color. |

## Feature Flags

Not applicable: TableSkeleton defines and reads no feature flags; it renders whenever its caller draws it.

## Analytics

Not applicable: TableSkeleton emits no analytics events.

## Privacy

- **Data collected**: None.
- **Storage**: None.
- **Transmission**: None; the component makes no request.
- **Retention**: Not applicable.

## Logging

Not applicable: TableSkeleton writes no log output.

## Platform Notes

- **SwiftUI**: Start from a `VStack(alignment: .leading, spacing: 8)` inside a rounded `RoundedRectangle(cornerRadius: 8).stroke(...)` overlay with 12pt padding; draw each placeholder as a `RoundedRectangle` with a secondary fill, or apply `.redacted(reason: .placeholder)` to a real row template. Give the container `.accessibilityElement(children: .ignore)` and `.accessibilityLabel(label)`, and post the label as an announcement, since SwiftUI has no live-region role. Gate the shimmer on `@Environment(\.accessibilityReduceMotion)`.
- **Compose**: A `Column(verticalArrangement = Arrangement.spacedBy(8.dp))` inside a `Box` with `Modifier.border(1.dp, ..., RoundedCornerShape(8.dp)).padding(12.dp)`; placeholders are `Box`es with a surface-variant background and an infinite-transition alpha pulse. Set `Modifier.semantics { contentDescription = label; liveRegion = LiveRegionMode.Polite }` on the container.
- **React/Web**: Implemented in `packages/web/packages/ui/src/blocks/table-skeleton.tsx` as a client component (`"use client"`), exported from the UI package's blocks index with `TableSkeletonProps`. It composes the `Skeleton` primitive from `components/skeleton` and merges classes with `cn`; the `role="status"` and `aria-label` live on the root `div`.
- **AppKit / UIKit**: An `NSStackView`/`UIStackView` (vertical, spacing 8) inside a bordered container view with an 8pt corner radius; placeholder views with a secondary fill and a repeating opacity animation, skipped when `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` or `UIAccessibility.isReduceMotionEnabled` is set. Mark the container as an accessibility element with the label and post `UIAccessibility.post(notification: .announcement, ...)` (or `NSAccessibility.post` with `.announcementRequested`) when it appears.
- **WinUI 3**: A `Border` (`BorderThickness="1"`, `CornerRadius="8"`, `Padding="12"`, `BorderBrush` from `CardStrokeColorDefaultBrush`) holding a `StackPanel` with `Spacing="8"`. Each placeholder is a `Rectangle` (or a `Border`) with `RadiusX`/`RadiusY` of 6 and a `ControlFillColorSecondaryBrush` fill: the header `Height="16"` bound to a third of the width, each row `Height="28"` with `HorizontalAlignment="Stretch"`. The Windows Community Toolkit's `Shimmer` control can stand in for the pulse; otherwise a `Storyboard` repeating an `Opacity` `DoubleAnimation`, skipped when `UISettings.AnimationsEnabled` is false. Set `AutomationProperties.Name` to the label and `AutomationProperties.LiveSetting="Polite"` on the `Border`, and raise `LiveRegionChanged` from its automation peer when it is shown.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/blocks/table-skeleton.tsx` | confirmed (1.0.0) |

## Design Decisions

**Decision**: The placeholder takes the table's shape (a short header bar over full-width rows) rather than a spinner.
**Rationale**: The source comment states it: the pane must not jump when the rows arrive, so the loading state occupies the space the table will.
**Approved**: pending

**Decision**: `label` is required and is the root's accessible name on a `status` region.
**Rationale**: The pulsing blocks say nothing, so without a label a screen reader user would hear nothing while the table loads; the source makes the caller name what is loading ("Loading data").
**Approved**: pending

**Decision**: The row count defaults to 5 and is the caller's to set.
**Rationale**: A pane that usually holds few rows (the Sites list passes 3) can draw fewer placeholders, so the jump on arrival stays small.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | partial | Accessibility |
| must-show-progress-past-200ms ([adc.guideline.implementing.ui.always-show-progress](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8d52028b-d358-4965-93a1-030fc8405068)) | passed | Performance |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

Statuses rest on `table-skeleton.tsx`: the root is a `role="status"` region named by the required `label` (must-fully-support-screen-readers, should-follow-wai-aria-authoring-practices passed); the pulse comes from the Skeleton primitive's `animate-pulse` and the component adds no reduced-motion handling of its own (must-respect-reduced-motion partial); the component shows the table's shape while rows load (must-show-progress-past-200ms passed); it holds no strings, taking its only text from the caller (must-make-user-facing-strings-localizable passed); it is pure presentation over the Skeleton primitive with no data access (should-separate-ui-logic-and-data passed); and no test file beside it or in the UI package exercises it (must-unit-test-business-logic failed).

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.0 | 2026-12-03 | Mike Fullerton | Initial creation |
