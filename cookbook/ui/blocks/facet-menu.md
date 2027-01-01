---
id: 60a907a2-2cc8-4c0c-bb54-3b0516d280b6
title: "Facet Menu"
type: ingredient
version: 1.1.3
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Multi-select filter menu with count badge and quick-select actions."
platforms:
  - typescript
  - web
tags:
  - filter
  - multi-select
  - menu
depends-on:
  - c61a220c-b63e-4dcd-a12b-715de20f7b5d
  - f3c25236-d72f-4a7b-839a-b7f335b3acd0
  - a105b6cf-307d-4156-8b73-468f627f3c9b
related: []
references:
  - https://unicode-org.github.io/icu/userguide/format_parse/messages/
  - https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html
  - https://www.w3.org/WAI/WCAG22/Understanding/target-size-enhanced.html
approved-by: ""
approved-date: ""
---

# Facet Menu

## Overview

A facet menu is a multi-select filter control presented as a button with a popover. The trigger button displays the filter label and a count of selected values. The popover provides checkboxes for each option, along with quick-select "All" and "None" actions, and it stays open across repeated selections — it is not a dismiss-on-pick menu, because that would end the multi-select interaction after the first checkbox toggle. This component is used to narrow result sets in lists or tables without removing the visual indication of active filters.

## Behavioral Requirements

- **render-trigger**: The component MUST render a button trigger displaying the label text and a count of selected items in parentheses (e.g., "Category (3)") when one or more items are selected.
- **omit-count-when-empty**: The component MUST NOT display the count when zero items are selected; only the label text MUST be shown in the trigger.
- **disable-trigger**: The component MUST disable the trigger button when the options list is empty.
- **show-chevron**: The component MUST display a chevron-down icon in the trigger, marked as decorative (`aria-hidden="true"`).
- **trigger-expanded-state**: The trigger MUST expose its expanded/collapsed state and that it controls a popup (`aria-expanded`, `aria-haspopup`), supplied by the underlying Popover trigger component.
- **render-popover**: The component MUST display a popover when the trigger is clicked, containing the option list and quick-select buttons, and the popover MUST remain open while options are toggled.
- **render-options**: The component MUST render each option as a checkbox with an associated label, derived from the options array.
- **label-transform**: The component MAY accept a `labelOf` function to transform option values into display labels; if not provided, the option value MUST be displayed as-is.
- **toggle-on-checkbox-click**: The component MUST add or remove an option from the selection when its checkbox is toggled (by click or by keyboard activation), invoking the `onChange` callback with the updated selection.
- **compute-from-current-prop**: Each `onChange` call MUST be computed from the current `selected` prop at the moment of the toggle. The component holds no selection state of its own and does not accumulate toggles between prop updates.
- **render-all-button**: The component MUST render an "All" quick-select button that selects every option and invokes `onChange`.
- **disable-all-button**: The component MUST disable the "All" button when all options are already selected.
- **render-none-button**: The component MUST render a "None" quick-select button that clears all selections and invokes `onChange`.
- **disable-none-button**: The component MUST disable the "None" button when zero items are currently selected.
- **handle-overflow**: The component MUST allow the option list to scroll vertically when the number of options exceeds available space (max-height 16rem, vertical scrolling enabled).
- **preserve-selection-state**: The component MUST NOT alter the selection when the popover is opened or closed.
- **empty-selection-semantics**: The component MUST NOT assign any filtering meaning to the selection itself — it only tracks which values are checked. Whether an empty selection means "no filter is applied" is the host application's decision, not the component's.
- **stale-selection-values**: If `selected` contains a value not present in `options`, that value remains selected and continues to count toward the trigger's badge, but is not rendered as a checkbox. When "All" is enabled (see **disable-all-button** — some current option is not yet selected), clicking it MUST replace the selection with exactly the current `options` (dropping the stale value); clicking "None" MUST always replace the selection with an empty set (also dropping the stale value), since **disable-none-button** only disables "None" when the selection — stale values included — is already empty. If every current option is already selected alongside a stale value, **disable-all-button** disables "All", so "All" cannot drop the stale value in that state; only "None", or the host clearing it directly, can. Because the component is fully controlled, the host MAY clear a stale value directly by calling `onChange` itself, even while the trigger is disabled for having zero options.

## Appearance

- **Trigger Button**:
  - Variant: ghost (low prominence)
  - Size: small
  - Text: label, followed by count in parentheses (when count > 0)
  - Icon: ChevronDown, 14×14px, margin-left 4px
  - Background: transparent in default state, platform-standard hover/pressed backgrounds
  - Foreground: inherit from button component

- **Popover**:
  - Width: 14rem (224px)
  - Background: platform-standard panel background
  - Alignment: start (left-aligned to trigger)
  - Padding: 8px

- **Quick-Select Buttons** ("All" and "None"):
  - Variant: ghost
  - Size: small
  - Arranged horizontally
  - Gap: 4px
  - Row gap: 8px below buttons to option list

- **Option Checkboxes**:
  - Checkbox: 16×16px
  - Label text: 14px (small body text style), rendered inline with checkbox
  - Inline gap: 8px between checkbox and label
  - Row padding: 2px vertical (0.125rem) per row, giving a row about 20px tall; on touch platforms each row MUST have a minimum height of 44px (the web reference implementation does not set one, see the touch-target check in Compliance)
  - Cursor: pointer on label (entire row is clickable)

## States

| State | Appearance Change |
|-------|------------------|
| Trigger Default | Ghost button, chevron down, no count if selection empty |
| Trigger Disabled | Opacity reduced, non-interactive (when options.length === 0) |
| Trigger Hover | Platform-standard ghost button hover (if enabled) |
| Trigger Pressed | Platform-standard ghost button pressed |
| Popover Open | Popover visible, stacked "All"/"None" buttons above scrollable option list |
| Popover Closed | Popover hidden |
| "All" Button Enabled | Clickable, standard ghost appearance |
| "All" Button Disabled | Opacity reduced (all options already selected) |
| "None" Button Enabled | Clickable, standard ghost appearance |
| "None" Button Disabled | Opacity reduced (selection already empty) |
| Checkbox Checked | Checkmark visible, aria-checked="true" |
| Checkbox Unchecked | No checkmark, aria-checked="false" |

## Accessibility

- **Role**: The trigger MUST be a button (`<button>` or `role="button"`).
- **Label**: The trigger MUST have accessible text from its label content (e.g., "Category").
- **Count Semantics**: The count in the trigger (e.g., "(3)") MUST be included in the accessible label to convey how many filters are active; see **stale-selection-values** for how it counts values no longer present in `options`, and #localization/facet.trigger_count for how the format must be produced.
- **Chevron Icon**: The chevron-down icon MUST be marked `aria-hidden="true"`. It is decoration only — the collapsible/expanded state is not conveyed by the label or the chevron, but by **trigger-expanded-state** (`aria-expanded`/`aria-haspopup` on the trigger itself).
- **Checkbox Labels**: Each checkbox MUST have an associated label via `<label>` wrapping. The label text is derived from the option value or the `labelOf` function; the base checkbox component points `aria-labelledby` at the wrapping `<label>` automatically.
- **Checkbox State**: Each checkbox MUST have `aria-checked` set to match the checked state (the checkbox is an ARIA-pattern control, not a native `<input type="checkbox">`, so this state is not implicit).
- **Popover Accessibility**: The popover MUST be exposed with `role="dialog"` (provided by the underlying Popover component) — a non-modal disclosure surface, not a menu. Focus SHOULD move to the first interactive element in the popover (per platform conventions).
- **Keyboard Navigation**: The popover MUST be navigable by keyboard (Tab moves between checkboxes and buttons; Enter or Space toggles a checkbox); the Escape key MUST close the popover, and clicking outside SHOULD close it, without altering the selection (see **preserve-selection-state**).
- **Touch Target**: All interactive elements (trigger button, checkboxes, quick-select buttons) MUST have a touch target of at least 44×44px on touch-enabled platforms; on web with mouse/pointer input, 16×16px is acceptable for checkboxes if the associated label is large enough to encompass a 44×44px target.

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| facet-001 | render-trigger, omit-count-when-empty, empty-selection-semantics | options: ["A", "B"], selected: empty | Trigger displays "Label" only, no count; `onChange` is never called on render |
| facet-002 | render-trigger, omit-count-when-empty | options: ["A", "B"], selected: {"A"} | Trigger displays "Label (1)" |
| facet-003 | disable-trigger | options: [], selected: empty | Trigger button's `disabled` attribute is `true`; clicking it does not open the popover |
| facet-004 | show-chevron | options: ["A", "B"], selected: empty | ChevronDown icon is visible and aria-hidden="true" |
| facet-005 | render-popover | options: ["A", "B"], trigger clicked | Popover opens, displaying "All", "None", and checkbox list |
| facet-006 | render-options | options: ["Apple", "Banana"], selected: empty | Checkboxes labeled "Apple" and "Banana" are rendered |
| facet-007 | label-transform | options: ["a", "b"], labelOf: (v) => v.toUpperCase(), selected: empty | Checkboxes labeled "A" and "B" are rendered |
| facet-008 | toggle-on-checkbox-click | options: ["A", "B"], selected: {"A"}, click checkbox "B" | onChange called with {"A", "B"} |
| facet-009 | render-all-button | options: ["A", "B", "C"], selected: empty | "All" button is rendered and clickable |
| facet-010 | disable-all-button | options: ["A", "B"], selected: {"A", "B"} | "All" button is disabled |
| facet-011 | render-none-button | options: ["A"], selected: {"A"} | "None" button is rendered and clickable |
| facet-012 | disable-none-button | options: ["A"], selected: empty | "None" button is disabled |
| facet-013 | handle-overflow | options: [40 items], selected: empty | Option list scrolls vertically when popover is open |
| facet-014 | preserve-selection-state | options: ["A", "B"], selected: {"A"}, open and close popover | Selection remains {"A"} |
| facet-015 | trigger-expanded-state | options: ["A", "B"], selected: empty, popover closed then opened | Trigger's `aria-expanded` is "false" when closed and "true" when open; `aria-haspopup` is present at all times |
| facet-016 | render-all-button | options: ["A", "B", "C"], selected: {"A"}, click "All" | onChange called with {"A", "B", "C"} |
| facet-017 | render-none-button | options: ["A", "B"], selected: {"A", "B"}, click "None" | onChange called with an empty Set |
| facet-018 | toggle-on-checkbox-click | options: ["A", "B"], selected: {"A", "B"}, click checkbox "A" (uncheck) | onChange called with {"B"} |
| facet-019 | disable-trigger | options: [], attempt to activate trigger via Enter or Space | Popover does not open |
| facet-020 | toggle-on-checkbox-click | options: ["A"], selected: empty, checkbox "A" focused via keyboard, press Space | onChange called with {"A"} |
| facet-021 | preserve-selection-state | options: ["A", "B"], selected: {"A"}, popover open, press Escape | Popover closes; selection remains {"A"} |
| facet-022 | stale-selection-values | options: ["B"], selected: {"A", "B"} (A stale), popover opened | Only checkbox "B" is rendered; trigger displays "Label (2)" |
| facet-023 | stale-selection-values, disable-all-button | options: ["B", "C"], selected: {"A", "B"} ("A" stale, "C" unselected), click "All" | "All" is enabled (not every current option is selected); onChange called with {"B", "C"} (stale "A" dropped) |
| facet-024 | stale-selection-values | options: ["B"], selected: {"A", "B"}, click "None" | onChange called with an empty Set (stale "A" dropped) |
| facet-025 | compute-from-current-prop | options: ["A", "B"], selected: {"A"}, checkbox "B" clicked twice in immediate succession with no intervening prop update | onChange is invoked twice, each call computed from selected={"A"} (both calls yield {"A", "B"}); the component does not accumulate a running selection internally |
| facet-026 | stale-selection-values, disable-all-button, disable-none-button | options: ["B"], selected: {"A", "B"} ("A" stale, every current option selected), popover opened | "All" is disabled; "None" is enabled and, when clicked, calls onChange with an empty Set |
| facet-027 | label-transform | options: ["a"], labelOf: () => "", selected: empty | One checkbox is rendered with an empty label text; no error is thrown |
## Edge Cases

- **Empty options array**: When `options.length === 0`, the trigger MUST be disabled and the popover MUST NOT open. The selection is unchanged (even if it was previously populated).
- **Selected items not in options**: If the `selected` set contains a value not present in the current `options` array, that value MUST remain in the selection and continue to count toward the trigger's badge, but MUST NOT be rendered as a checkbox in the popover. (This can occur if options are dynamically filtered and a selected value is removed from the list.) How "All" and "None" resolve this is specified once, in `#requirements/stale-selection-values`.
- **All selected after filtering**: If options are filtered and all remaining options become selected, the "All" button MUST be disabled.
- **Rapid onChange calls**: Multiple rapid checkbox clicks MUST result in multiple separate `onChange` calls; no debouncing or coalescing is performed by the component. See **compute-from-current-prop**: each call is computed from whatever `selected` prop the component currently has, so clicks made before the host re-renders with the previous call's result will each compute from the same starting selection rather than building on each other. Host note: the host MUST apply each `onChange` to `selected` before the next toggle is processed.
- **LabelOf function returns empty string**: If `labelOf(option)` returns an empty string, the checkbox is rendered with no visible label text (the label container is still present for accessibility but empty); a host SHOULD NOT return an empty label.
- **Very long option labels**: Long labels MUST wrap at word boundaries onto additional lines within the popover width and MUST NOT be truncated; no minimum or maximum label length is enforced. A single unbreakable word wider than the list scrolls horizontally inside the option list.

## Configuration

Not a runtime-configurable component — `FacetMenu` is controlled entirely through its props:

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `label` | `string` | — (required) | Text shown in the trigger, before the count |
| `options` | `string[]` | — (required) | The full set of selectable values, in render order |
| `selected` | `Set<string>` | — (required) | The currently checked values; owned by the host |
| `onChange` | `(next: Set<string>) => void` | — (required) | Invoked with the updated selection on every toggle, "All", or "None" |
| `labelOf` | `(value: string) => string` | identity (value shown as-is) | Optional transform from an option value to its display label |

## Deep Linking

Not applicable: FacetMenu is a UI component without navigation semantics; it does not participate in deep linking.

## Localization

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| `facet.all` | "All" | Quick-select button to select all options |
| `facet.none` | "None" | Quick-select button to clear all selections |
| `facet.trigger_count` | "{label} ({count})" | Trigger text combining the filter label with its selected count; MUST be produced through a locale-aware, plural-capable formatter (e.g., ICU MessageFormat) rather than a fixed "(N)" template, since numeral placement and pluralization are not the same across locales |

The component does not provide i18n keys for option labels; label strings come from the `options` array or the `labelOf` function, which are the responsibility of the host application to localize. If a host's `labelOf` applies a casing transform (for example, upper-casing an option value), that transform is locale-sensitive and MUST use a locale-aware casing API — never an invariant-culture call — because the option label is user-facing text.

## Accessibility Options

| Option | Behavior |
|--------|----------|
| Reduce Motion | Popover opening/closing animation SHOULD be disabled or simplified; checkbox state changes SHOULD not animate. Popover positioning SHOULD occur instantly. |
| Increase Contrast | Button and checkbox backgrounds and borders SHOULD use increased contrast colors per platform guidelines. Label and value text MUST meet WCAG AA contrast ratio (4.5:1 for normal text, 3:1 for large text). |
| Differentiate Without Color | State distinctions (checked vs. unchecked, enabled vs. disabled) MUST NOT rely on color alone; checkboxes MUST use a checkmark or fill pattern to indicate state. |

## Feature Flags

Not applicable: FacetMenu is a foundational UI component with no feature flags. It is always enabled.

## Analytics

Not applicable: FacetMenu does not generate analytics events. The host application is responsible for instrumenting selection changes via the `onChange` callback if analytics are desired.

## Privacy

Not applicable: FacetMenu does not collect, store, or transmit user data. It is a stateless UI component that emits selection state changes to the host application via the `onChange` callback.

## Logging

Not applicable: FacetMenu is a UI component and does not perform logging. Errors in the `onChange` callback or `labelOf` function are the responsibility of the host application to handle and log.

## Platform Notes

- **SwiftUI**: Implement with `.popover(isPresented:)` (or an equivalent overlay) attached to the trigger `Button`, not `Menu` — `Menu` and its toggle items dismiss after each selection, which breaks the multi-select toggle interaction. Inside the popover, lay out the "All"/"None" buttons above a `ScrollView` of checkbox-style `Toggle` rows. Apply `.disabled()` to the trigger `Button` when `options` is empty.

- **Compose**: Implement with a custom, non-dismissing dropdown surface (e.g. a themed `Popup` or `DropdownMenu` composable configured to stay open on item selection) anchored to the trigger `Button` — not `ExposedDropdownMenuBox`, which is a single-select text-field pattern that closes on pick. Render "All"/"None" as `Button`s above a `Column` of checkbox rows constrained with `Modifier.heightIn(max = 256.dp)` and vertical scrolling.

- **React/Web**: Implement using this package's `Popover`/`PopoverTrigger`/`PopoverContent`, `Button`, and `Checkbox` components, as shown in `blocks/facet-menu.tsx`: the trigger is a ghost `Button` (disabled when `options` is empty, so it is non-interactive); the popover content holds "All"/"None" ghost `Button`s above a vertically scrollable (`max-h-64 overflow-auto`) column of `<label>`-wrapped `Checkbox` rows.

- **AppKit / UIKit**: Implement with a custom, non-dismissing popover — `NSPopover` on macOS, a custom-anchored or sheet-presented view controller on iOS — rather than `NSMenu`/`UIMenu`, both of which close after a single item is picked and would break the multi-select toggle. The popover content mirrors the React layout: "All"/"None" buttons above a scrollable checkbox list.

- **WinUI 3**: Implement with a `Flyout` attached to the trigger `Button` (not a plain `ComboBox`, which is a single-select text field, and not `InfoBar`, which is a notification banner — neither fits a multi-select filter). Place "All"/"None" `Button`s in the flyout content above a `ScrollViewer` bounded to a fixed height (e.g. `MaxHeight="256"`) containing `CheckBox` rows.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/blocks/facet-menu.tsx` | confirmed (1.1.2) |

## Design Decisions

- **Decision**: The count displayed in the trigger (e.g., "Category (3)") is shown whenever one or more values are selected, not hidden by default.
  **Rationale**: Operators rely on this count to verify that filters are active without opening the popover; a hidden count risks acting on a filtered set as though it were the full list — for example, deleting the "wrong" rows when a filter is invisibly active.
  **Approved**: pending

- **Decision**: Both "All" and "None" quick-select buttons are kept, even though they overlap as shortcuts.
  **Rationale**: They serve different interaction purposes: "All" is the starting point for excluding a single option ("everything except this"), which requires the boxes to actually be checked to represent that intent; "None" is the way back to an empty selection. The trigger's count (N vs. 0) makes the two states visibly distinct.
  **Approved**: pending

- **Decision**: Checkboxes do not carry an individual `aria-label`; each is wrapped in a `<label>` element with text content, and the base checkbox component points `aria-labelledby` at that wrapping label.
  **Rationale**: Adding an `aria-label` on top of the `<label>`/`aria-labelledby` association would make the computed accessible name announce the option text twice.
  **Approved**: pending

- **Decision**: The option list is constrained to a maximum height (16rem / 256px) with vertical scrolling enabled; a horizontal scrollbar appears only when a single unbreakable word is wider than the list.
  **Rationale**: This keeps the popover from exceeding the visible viewport on small screens and keeps the behavior consistent across platforms; long labels wrap onto additional lines within the popover width (see the "Very long option labels" edge case).
  **Approved**: pending

- **Decision**: FacetMenu is implemented and documented as a popover that stays open across multiple selections, not as a native auto-dismissing menu.
  **Rationale**: A native menu (SwiftUI `Menu`, `NSMenu`/`UIMenu`, a dismiss-on-pick WinUI `MenuFlyout`) closes after each item is picked, which breaks the multi-select toggle interaction the component depends on.
  **Approved**: pending

- **Decision**: "All" replaces the selection with exactly the current `options`, and "None" replaces it with an empty set — both drop any stale selected values not present in `options`; the full rules are in `#requirements/stale-selection-values`.
  **Rationale**: The component only ever sets `selected` to values it can see, so neither quick-select action can special-case a value that has no representation in the current option list.
  **Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-format-with-locale-apis ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The trigger, checkboxes, and quick-select buttons are built on ARIA-pattern primitives (base-ui `Popover`, `Checkbox`) that supply keyboard support, so `must-support-keyboard-and-switch-control` passes; contrast, touch-target sizing on non-web platforms, `aria-expanded`/`aria-haspopup` exposure, and dynamic type scaling are inherited from those shared components and platform theming rather than demonstrated in this source, so they read as `partial`; the "All"/"None" strings are already keyed (`facet.all`, `facet.none`) while the trigger's "(N)" count is a fixed, non-plural-aware template baked into the component (`facet.trigger_count`), so `should-store-in-platform-resource-files`/`must-make-user-facing-strings-localizable` are `partial` and `must-format-with-locale-apis` `failed`. `should-separate-ui-logic-and-data` passes because `facet-menu.tsx` delegates all keyboard/focus/dismissal behavior to base-ui's `Popover`/`Checkbox` primitives and owns only the selection-set logic (All/None, disabled state) a filter widget needs. `must-unit-test-business-logic` passes: `facetMenu.test.tsx` renders `FacetMenu` directly and exercises ticking, All/None, and the disabled-trigger state.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Stated the stale-value rules once, removed filtering meaning from the All/None rationale, renamed synchronous-selection-update to compute-from-current-prop, specified label wrapping, made Escape a MUST, added depends-on and standards references, and added two test vectors. |
| 1.1.1 | 2026-09-25 | Mike Fullerton | All-button disables when every option selected; stale-selection, facet-023, edge case fixed. |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed all requirements to subject-only kebab-case; rewrote Overview, Popover Accessibility, and Platform Notes to describe a non-dismissing popover instead of a native menu; added trigger-expanded-state, empty-selection-semantics, stale-selection-values, and synchronous-selection-update requirements grounded in the source's controlled-Set behavior; filled Configuration with the prop types; reformatted Design Decisions into Decision/Rationale/Approved form and added two new decisions; replaced the "Not applicable" Compliance section with a check table and supporting sentence; fixed the Tailwind-class and self-contradictory padding value in Appearance; added a localization key and casing-transform note for the trigger count; added conformance vectors for All/None payloads, unchecking, the disabled-menu case, keyboard toggling, Escape, and stale selections; replaced facet-003's nondeterministic assertion with a `disabled`-attribute check |
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation |
