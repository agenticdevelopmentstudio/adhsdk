---
id: a14244f8-c1c6-47b2-9135-bcf14ab044fe
title: "StepTrack"
type: ingredient
version: 1.0.1
status: review
language: en
created: 2026-12-01
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A row of named steps joined by connectors showing which are done, which is current (or failed) and which are still to come; wraps on narrow widths."
platforms:
  - typescript
  - web
tags:
  - progress
  - steps
  - status
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# StepTrack

## Overview

StepTrack is a read-only progress row. It takes an ordered list of step names and the index of the current step, and shows each step as a small round mark followed by its name, with a thin connector rule between neighbours. A step before the current one is done and shows a tick; the current step shows its number on the accent colour, or a cross on red when the run failed there; a later step shows its number, dim. The source comment names it the "Steps" card in the ADH Sites element mockups.

The component is purely presentational. The host owns the step names, the current index and the failed flag; StepTrack keeps no state, reads nothing, and has no interactive controls. The row wraps onto further lines on narrow widths, and each connector shrinks to a short rule rather than pushing a step off the edge.

The state of a step is derived by an exported pure function, `stepTrackState(index, current, failed)`, which returns one of `done`, `current`, `failed` or `todo`. The component renders from it, and a host may call it directly.

## Behavioral Requirements

- **ordered-list**: The component MUST render the steps as an ordered list, one list item per entry of `steps`, in the order given.
- **no-reorder**: The component MUST NOT sort, deduplicate or filter `steps`; two steps with the same name each render their own item.
- **step-name**: Each step's list item MUST contain the step's name as text after its mark.
- **state-before-current**: A step whose index is less than `current` MUST be in the `done` state.
- **state-at-current**: The step whose index equals `current` MUST be in the `current` state, or in the `failed` state when `failed` is true.
- **state-after-current**: A step whose index is greater than `current` MUST be in the `todo` state.
- **failed-scope**: The `failed` flag MUST affect only the step at index `current`; steps before it stay `done` and steps after it stay `todo`.
- **none-started**: When `current` is -1, every step MUST be in the `todo` state and no step MUST carry `aria-current`.
- **all-done**: When `current` equals the number of steps, every step MUST be in the `done` state and no step MUST carry `aria-current`.
- **out-of-range-failed**: When `current` is outside the range 0 to the number of steps minus one, `failed` MUST have no visible effect, because no step is at index `current`.
- **state-attribute**: Each step's list item MUST carry its state as a `data-state` attribute with one of the values `done`, `current`, `failed` or `todo`.
- **mark-done**: A `done` step's mark MUST show the tick glyph.
- **mark-failed**: A `failed` step's mark MUST show the cross glyph.
- **mark-number**: A `current` or `todo` step's mark MUST show the step's one-based number (index plus one).
- **current-marker**: A step in the `current` or `failed` state MUST carry `aria-current="step"`, and a step in the `done` or `todo` state MUST NOT.
- **done-announcement**: A `done` step MUST include visually hidden text " (done)" after its name.
- **failed-announcement**: A `failed` step MUST include visually hidden text " (failed)" after its name.
- **mark-hidden**: The round mark MUST be hidden from assistive technology, so the tick, cross or number is not read aloud.
- **connector-placement**: The component MUST render a connector before every step except the first, so N steps have N minus 1 connectors and a single step has none.
- **connector-hidden**: Each connector MUST be hidden from assistive technology.
- **connector-flex**: A connector MUST grow to fill free space in the row and MUST NOT shrink below 14px (`min-w-3.5`), with 8px of horizontal margin (`mx-2`) either side.
- **row-wrap**: The row MUST wrap onto further lines when its steps do not fit, with 8px of vertical gap (`gap-y-2`) between lines.
- **name-no-wrap**: A step's mark and name MUST stay together on one line (`whitespace-nowrap`); a long name moves to the next row of the track rather than breaking inside the step.
- **mark-colours**: A `done` mark MUST use a green outline and glyph; a `current` mark MUST use a filled gold circle with bold text in the page background colour; a `failed` mark MUST use a filled red circle with bold text in the page background colour; a `todo` mark MUST use a border-colour outline only.
- **label-colours**: A step's name MUST be muted for `done`, gold for `current`, red for `failed` and dim for `todo`.
- **class-merge**: The component MUST append a host-supplied `className` to the list's own classes.
- **slot-marker**: The list MUST carry `data-slot="step-track"`.
- **stateless**: The component MUST render only from its props and MUST NOT hold state, so a changed `current` or `failed` takes effect on the next render.
- **helper-pure**: `stepTrackState` MUST be pure and MUST default `failed` to false.

## Appearance

- **Corner radius**: The mark is a full circle (`rounded-full`).
- **Padding**: The list has no padding or margin of its own (`m-0 p-0`). Each step holds its mark and name with a 6px gap (`gap-1.5`). A connector has 8px of horizontal margin.
- **Font**: The row is `text-xs`. The mark's glyph is 0.68rem; it is bold for `current` and `failed` and regular otherwise.
- **Background**: The list has none. The `current` mark fills with the gold accent (`apt-gold`) and the `failed` mark with red (`apt-red`); `done` and `todo` marks have no fill. A connector is a 1px rule in the border colour (`apt-border`).
- **Foreground/Text**: A step's name takes the colour for its state: `apt-text-muted` for done, `apt-gold` for current, `apt-red` for failed and `apt-text-dim` for todo. A `done` mark's glyph is `apt-green`; a `current` or `failed` glyph is the page background colour (`apt-bg`) on its fill; a `todo` mark's number inherits the dim label colour.
- **Border**: Every mark has a 1px border: `apt-green` for done, `apt-gold` for current, `apt-red` for failed and `apt-border` for todo.
- **Shadow**: None.
- **Min/Max size**: The mark is 20 by 20px (`size-5`) and does not shrink (`flex-none`). A connector is 1px high and at least 14px wide. The list has no width or height limit.

## States

The state is per step, set by position against `current` and by `failed`. The component has no pressed, hover, disabled, focused or loading state.

| State | Appearance change |
|-------|------------------|
| done | Green outlined mark with a tick; muted name; hidden text " (done)" |
| current | Gold filled mark with the step number in bold; gold name; `aria-current="step"` |
| failed | Red filled mark with a cross in bold; red name; `aria-current="step"`; hidden text " (failed)" |
| todo | Border-colour outlined mark with the step number; dim name |
| Pressed | Not applicable: the component has no interactive element and no pressed style. |
| Disabled | Not applicable: nothing in the component can be operated, so it has nothing to disable. |
| Focused | Not applicable: no element is focusable and the source defines no focus style. |
| Loading | Not applicable: the component renders from props and never fetches; the `current` state is the in-progress indication and there is no spinner. |

## Accessibility

- **role-and-structure**: The row is an ordered list (`ol`) of list items, so the order and the count of steps are conveyed by the native list semantics.
- **current-step**: The `current` and `failed` steps carry `aria-current="step"`; no other step does, and when `current` is out of range no step does.
- **state-text**: A done or failed step is announced with hidden text (" (done)", " (failed)") because the tick and cross are `aria-hidden`; the `current` and `todo` states have no hidden text, the current one being carried by `aria-current` and a todo step by the absence of both.
- **decorative-parts**: The marks and the connectors are `aria-hidden`. A connector is itself a list item (`li`) with `aria-hidden`, so it does not add to the announced list.
- **not-colour-alone**: The state is shown by glyph and fill as well as colour: a tick for done, a cross for failed, a number on a filled circle for current and a number on an empty outline for todo.
- **keyboard**: Not applicable: the list has no interactive element, so it has no keyboard path to provide.
- **touch-target**: Not applicable: the marks are 20px but are not controls, so no tap or click target applies.
- **list-accessible-name**: The list takes no `aria-label` or `aria-labelledby` and has no accessible name of its own; the component forwards only `className`, so a host can only name it from outside the component. The site renderer's steps adapter passes no name either.
- **contrast-ratio**: NEEDS REVIEW: Not implemented in source. Behavior undefined. Contrast is not checked or asserted: the dim todo name (`apt-text-dim`) and the gold, red and green marks at 0.68rem against `apt-bg`, and the page-background glyph on the gold and red fills, depend on theme token values the component does not define. Measuring the token pairs in the light and dark themes would settle it.

## Conformance Test Vectors

The tests are the `StepTrack` block of `packages/web/packages/ui/src/__tests__/site-elements-b.test.tsx`. Vectors that name a test are derived from its assertions; the others are derived from the source.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| step-track-001 | state-before-current, state-at-current, state-after-current, state-attribute | steps Collect, Extract, Card, Draft; `current` 1 (test "marks done, current and later steps") | `data-state` values in order: done, current, todo, todo |
| step-track-002 | current-marker, step-name, mark-number | same input as 001 | The one `aria-current="step"` item contains "Extract" and "2" |
| step-track-003 | mark-done | same input as 001 | The `done` item's text contains the tick glyph |
| step-track-004 | state-at-current, failed-scope, mark-failed, current-marker | same steps; `current` 2, `failed` (test "marks a failed current step with a cross") | States in order: done, done, failed, todo; the `aria-current="step"` item has `data-state="failed"` and contains the cross glyph |
| step-track-005 | none-started, current-marker | same steps; `current` -1 (test "has no current step before the start or after the end") | All four items are `todo`; no `aria-current="step"` item exists |
| step-track-006 | all-done, current-marker | same steps; `current` 4 (same test) | All four items are `done`; no `aria-current="step"` item exists |
| step-track-007 | ordered-list, slot-marker | any non-empty `steps` | The root element is an `ol` with `data-slot="step-track"` |
| step-track-008 | done-announcement, failed-announcement | steps A, B, C; `current` 1, `failed` true | Item A's text ends with hidden " (done)"; item B's text ends with hidden " (failed)"; item C has neither |
| step-track-009 | connector-placement, connector-hidden | steps A, B, C | Two `aria-hidden` connector items, none before A, one between A and B and one between B and C |
| step-track-010 | connector-placement | steps A only | No connector item |
| step-track-011 | out-of-range-failed | steps A, B; `current` 2, `failed` true | Both items `done`; no `failed` item and no cross glyph |
| step-track-012 | helper-pure, state-at-current | `stepTrackState(1, 1)` and `stepTrackState(1, 1, true)` | "current" and "failed" |
| step-track-013 | no-reorder | steps Review, Review; `current` 0 | Two items, both named Review, in states current then todo |
| step-track-014 | mark-hidden, mark-number | steps A, B; `current` 0 | Each mark is `aria-hidden`; B's mark shows 2 |
| step-track-015 | class-merge | `className="w-full"` | The root element's class list contains `w-full` and the base `flex` and `flex-wrap` classes |

Vectors 007 to 015 have no test in the repo. The requirements `connector-flex`, `row-wrap`, `name-no-wrap`, `mark-colours` and `label-colours` are layout and colour requirements that jsdom cannot lay out; they have no vector and are checked by inspecting the class strings and the rendered page. `stateless` is covered by 001 and 004 rendering the same steps in different states.

## Edge Cases

- **Empty steps**: With `steps` empty the component MUST render an empty list: no items and no connectors. No empty-state text is defined.
- **Single step**: A single step MUST render with no connector (vector step-track-010).
- **Negative current**: `current` of -1 MUST leave every step `todo` (vector step-track-005). Any other negative number behaves the same, because no index is below or equal to it.
- **Current past the end**: `current` equal to or greater than the number of steps MUST leave every step `done` and carry no `aria-current` (vector step-track-006).
- **Non-integer current**: A fractional `current` such as 1.5 is not rejected: steps 0 and 1 are `done`, no step is current, and none carries `aria-current`. The source neither validates nor documents this; the site renderer's adapter accepts only integer indexes or step names before it calls the component.
- **Failed with no current step**: `failed` with an out-of-range `current` has no effect (vector step-track-011).
- **Duplicate step names**: Duplicate names MUST each render their own item; the key combines the index and the name, so it does not collide.
- **Step list changes between renders**: A change to `steps` or `current` MUST show on the next render with no stale state, because the component holds none.
- **Long step names**: A long name MUST stay on one line within its step and push the step onto the next row of the track rather than breaking mid-step. A single name wider than the whole row is not shrunk or truncated and may overflow its container; the source defines no truncation.
- **Many steps**: There is no cap on step count; the row wraps as needed. A connector can sit at the end of a line or the start of the next, because connectors are ordinary flex items between steps.
- **Concurrent access**: Not applicable: the component is a synchronous render of props with no state, timers or shared data.
- **Error states and offline**: Not applicable: the component makes no network or storage calls. A run that failed is reported by the host through `failed`; the component does not detect failure.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `steps` | `readonly string[]` | (required) | Step names in display order. |
| `current` | `number` | (required) | Index of the current step. -1 means none has started; the length of `steps` means all are done. |
| `failed` | `boolean` | `false` | The current step failed: it shows a cross, in red. |
| `className` | `string` | `undefined` | Extra classes for the list element. |

The module also exports `stepTrackState(index, current, failed = false)` and the type `StepTrackState`, the union of `done`, `current`, `failed` and `todo`.

## Deep Linking

Not applicable: StepTrack is an inline display block and reads or writes no URL or route.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `step_track.done` | " (done)" | Visually hidden text after the name of a done step |
| `step_track.failed` | " (failed)" | Visually hidden text after the name of the failed step |

Both strings are hardcoded English with no override prop, and they include a leading space. The step names are host-supplied and are the host's to translate. The glyphs (tick, cross) and the step numbers are fixed and not locale-formatted, so a host that needs non-Western digits has no way to change them. The layout uses symmetric margins (`mx-2`) and a flex row, so a right-to-left page lays the steps out from the right, but the source has no direction-specific handling.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Not applicable: the source defines no animation or transition on any element. |
| Increase Contrast | Not handled: the component has no contrast-preference branch; contrast depends on the theme tokens named under Appearance. |
| Differentiate Without Color | The state is carried by glyph and fill as well as colour: a tick on done, a cross on failed, a filled circle on current and an empty outline on todo. |

## Feature Flags

Not applicable: the source has no flag lookup; whether StepTrack appears is the host's concern.

## Analytics

Not applicable: the source emits no events and has no interactive element to instrument.

## Privacy

- **Data collected**: None. The component displays the names it is given.
- **Storage**: None. The component has no state.
- **Transmission**: None.
- **Retention**: None.

## Logging

Not applicable: the source performs no logging.

## Platform Notes

- **SwiftUI**: Source platform is web, so this is translation guidance. Build the track as a custom `Layout` or a `ViewThatFits` of an `HStack` and a wrapping flow, since SwiftUI has no flex-wrap; each step is an `HStack(spacing: 6)` of a 20pt `Circle` overlaid with a `Text` glyph and a `Text(name)` set to `.fixedSize()` so a name never breaks. Draw the connector as a `Rectangle().frame(height: 1)` with `frame(minWidth: 14)` and `layoutPriority` so it takes free space. Derive the state with a small `enum StepState` and a function matching `stepTrackState`. Hide the marks and connectors with `.accessibilityHidden(true)`, group each step with `.accessibilityElement(children: .combine)`, add " (done)" or " (failed)" to the accessibility label, and add `.accessibilityAddTraits(.isSelected)` on the current step because SwiftUI has no aria-current trait. Use the system accent in place of the gold token where the HIG prefers it.
- **Compose**: Use a `FlowRow` (with `verticalArrangement = Arrangement.spacedBy(8.dp)`) of step `Row`s, each with a 20.dp `Box` clipped to `CircleShape` and a `Text`; connectors are `Spacer`s with `Modifier.height(1.dp).widthIn(min = 14.dp)` and, because `FlowRow` has no flex-grow, `Modifier.weight(1f)` on a connector inside a `FlowRow` item scope. Hide marks with `Modifier.clearAndSetSemantics {}` on the `Box` and add the status words to the step's `contentDescription` or `stateDescription`. Mark the current step with `Modifier.semantics { selected = true }`. Material 3 has no stepper component, so this is a custom composition.
- **React/Web**: `packages/web/packages/ui/src/blocks/step-track.tsx`. A function component with no `"use client"` directive and no hooks, so it can render on the server. It uses the app's `apt-*` Tailwind tokens and the shared `cn` helper from `../lib/utils`, and wraps each step in a `Fragment` keyed by index and name so the connector and the step stay together. It exports `StepTrack`, `StepTrackProps`, `stepTrackState` and `StepTrackState`; the site renderer's status element in `packages/web/packages/site-renderer/src/elements/status.tsx` converts a step name or integer into the index before it renders the block. Tests sit in `packages/web/packages/ui/src/__tests__/site-elements-b.test.tsx`.
- **AppKit / UIKit**: On iOS use a `UIStackView` (horizontal, `alignment = .center`) per line, or a `UICollectionView` with a flow layout that wraps, since a stack view does not wrap; each step is a horizontal stack of a 20pt `UILabel` with `layer.cornerRadius = 10` and a name label, and the connector is a 1pt `UIView` with a width constraint of at least 14 and a low content-hugging priority. Set `isAccessibilityElement = false` on marks and connectors, make each step one accessibility element whose `accessibilityLabel` is the name plus the state, and add `.selected` to `accessibilityTraits` on the current step. On macOS use an `NSStackView` with `NSTextField` labels and `NSView` layer-backed marks; wrapping needs a custom `NSCollectionViewFlowLayout`.
- **WinUI 3**: Use an `ItemsRepeater` with a `UniformGridLayout` or, better, a `WrapPanel` from the Windows Community Toolkit as its `Layout`, one item per step; there is no built-in flex-wrap with growing connectors, so put the connector inside each item's `DataTemplate` (a `Grid` with `ColumnDefinitions` of `Auto`, `*` and `Auto`) or compute it in a custom `VirtualizingLayout`. The step item is a `StackPanel Orientation="Horizontal" Spacing="6"` holding a `Border Width="20" Height="20" CornerRadius="10"` (the mark) with a centred `TextBlock` of 11px text, and a `TextBlock` for the name with `TextWrapping="NoWrap"`. Drive the four states with a `VisualStateManager` group named `StepStates` (Done, Current, Failed, Todo), setting the mark's `Background`, `BorderBrush` and `BorderThickness="1"` and the name's `Foreground` through `ThemeResource` brushes (`SystemFillColorSuccessBrush` for done, `AccentFillColorDefaultBrush` for current, `SystemFillColorCriticalBrush` for failed, `ControlStrokeColorDefaultBrush` for todo) so high-contrast themes substitute system colours. Connectors are a `Rectangle Height="1" MinWidth="14"` with `Fill` of `DividerStrokeColorDefaultBrush`. For automation, set `AutomationProperties.AccessibilityView="Raw"` on marks and connectors, set `AutomationProperties.Name` on each item to the name plus " (done)" or " (failed)", and expose the current step with `AutomationProperties.ItemStatus` or a `SelectionItemPattern` peer (UI Automation has no direct aria-current). The Fluent 2 guidance for a step indicator may suggest a progress ring or `ProgressBar`; neither carries named steps, so the composition above stays the starting point.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/blocks/step-track.tsx` | unverified |

## Design Decisions

**Decision**: The state of a step is derived by an exported pure function, `stepTrackState`, rather than inline in the render.
**Rationale**: The source keeps it separate and exports it with the `StepTrackState` type, so the mapping from index, current and failed to a state can be tested and reused without rendering. This follows from the source structure; no comment states the reason.
**Approved**: pending

**Decision**: `current` of -1 means none has started, and `current` equal to the length of `steps` means all are done; both are legal and neither marks a step as current.
**Rationale**: The prop comment states both conventions. They let a host show a run before it starts and after it finishes without a separate flag, at the cost that `aria-current` is absent in both.
**Approved**: pending

**Decision**: `failed` applies to the current step only, with earlier steps staying done and later ones todo.
**Rationale**: The prop comment says "The current step failed: it shows a cross, in red", and the state function returns `failed` only at the current index. A run that fails stops there, so nothing later has started.
**Approved**: pending

**Decision**: The row wraps, and each connector shrinks to a short rule (14px minimum) instead of pushing a step off the edge.
**Rationale**: The source comment states "The row wraps on narrow widths, and each connector shrinks to a short rule rather than pushing a step off the edge." The step itself stays on one line (`whitespace-nowrap`) so a name is never broken in half.
**Approved**: pending

**Decision**: The tick and cross are read as words, not glyphs: the marks are `aria-hidden` and a hidden " (done)" or " (failed)" follows the name.
**Rationale**: The source hides the mark and says the state in words, so the glyph is not read aloud; no comment states the reason. The current and todo states have no hidden text; the source marks the current step with `aria-current="step"` instead. The hidden strings are hardcoded English, recorded under Localization as technical debt that affects the component's behaviour in other languages.
**Approved**: pending

**Decision**: Connectors are list items with `aria-hidden` rather than elements outside the list.
**Rationale**: A list may only contain list items, so the source makes each connector an `li` and hides it; the visible list count is therefore steps only. The source gives no comment; this follows from the markup.
**Approved**: pending

**Decision**: The component has no accessible name and no step-number text for the screen reader.
**Rationale**: The source takes no label prop and hides the number. This is recorded under `list-accessible-name` as a fact rather than invented as a requirement, because the source does not handle it.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | passed | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

should-separate-ui-logic-and-data passes because the host owns the step names, the current index and the failure flag, the state mapping is a separate pure function, and the component holds no state. must-unit-test-business-logic is partial: the three `StepTrack` tests cover the state sequence, `aria-current`, the tick and cross glyphs and both boundary indexes, but nothing tests the hidden " (done)" and " (failed)" text, the connectors, the class merge or `stepTrackState` directly, which are vectors 007 to 015. should-follow-wai-aria-authoring-practices passes because the track is an `ol` of `li` items with `aria-current` on the active step. must-fully-support-screen-readers is partial because the state words are present for done and failed but the list has no accessible name of its own (see `list-accessible-name`). must-meet-wcag-aa-contrast is partial because the token values live in the theme; the open question on `must-meet-wcag-aa-contrast` records the pairs to measure. must-respect-reduced-motion passes because the source animates nothing. The two string checks fail because " (done)" and " (failed)" are English literals with no override.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
