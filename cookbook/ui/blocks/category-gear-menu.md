---
id: 76eee228-2fd5-4524-a84e-d221c2e4c8ad
title: "Category Gear Menu"
type: ingredient
version: 2.0.1
status: review
language: en
created: 2026-09-22
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "Dropdown menu for managing category actions: add, rename, move, file, and delete."
platforms:
  - typescript
  - web
tags:
  - menu
  - dropdown
  - category-management
depends-on:
  - cebee4d7-3d01-440d-a35e-6220957c1603
  - 25de0c8f-b6cb-4e9f-ba30-38afca642232
related: []
references: []
approved-by: ""
approved-date: ""
---

# Category Gear Menu

## Overview

A dropdown menu triggered by a gear icon that presents five actions for managing categories in a hierarchical list. The menu dynamically disables actions based on whether a user has selected an editable target. "Add" is always enabled and creates a new category at the list level. "Rename", "Move", "File", and "Delete" are enabled only when a valid target is selected. Menu items are labeled with the target name when available, so the user reads what will be acted upon.

## Behavioral Requirements

- **render-trigger**: Component MUST render a gear icon trigger labeled with "{Noun} actions" (noun is singular and capitalized; defaults to "Category actions").
- **render-five-items**: Component MUST render five dropdown items corresponding to the actions: "Add {noun}…", "Rename…", "Move…", "Also file in…", and "Delete…" (the bare verb forms shown when no target name is applied; see **show-target-in-labels**).
- **show-target-in-labels**: Component MUST include the target name in menu item labels when `targetName` is not null and `canEditTarget` is true. Label format is `Rename “{targetName}”…`, `Move “{targetName}”…` and `Delete “{targetName}”…` for rename, move and delete, and `Also file “{targetName}” in…` for the file action.
- **omit-target-when-not-editable**: Component MUST omit the target name from item labels when `canEditTarget` is false, even if `targetName` is not null; labels use the bare verb form ("Rename…", "Also file in…") in that case.
- **disable-target-actions-when-not-editable**: Component MUST disable the `rename`, `move`, `file` and `delete` items when `canEditTarget` is false.
- **enable-add-always**: Component MUST keep the `add` item ("Add {noun}…") enabled regardless of `canEditTarget`.
- **render-separators**: Component MUST render a visual separator (DropdownMenuSeparator) between the `add` item and the target actions, and another separator between the `file` item and the `delete` item.
- **invoke-callback-on-action**: Component MUST invoke the `onAction` callback with the action type ("add", "rename", "move", "file", or "delete" — the `CategoryGearAction` union) when a menu item is clicked.
- **respect-disabled-prop**: Component MUST render the trigger as disabled when the `disabled` prop is true.
- **style-delete-destructive**: Component MUST style the "Delete" menu item using the platform's destructive/error styling.
- **align-to-end**: Component MUST align the dropdown menu content to the trailing (end) edge of the trigger; in right-to-left layouts, the trailing edge is the left side.

## Appearance

- **Trigger**: Uses `GearMenuTrigger` component (its appearance is owned by the [adhsdk.ingredient.ui.blocks.gear-menu-trigger](cookbook:cebee4d7-3d01-440d-a35e-6220957c1603) ingredient; this component passes through only `className` and the disabled flag).
- **Menu items**: Standard dropdown menu item appearance, inherited from `DropdownMenuItem` component.
- **Delete item**: Styled with the platform's destructive/error treatment (see Platform Notes; `text-apt-red` on web).
- **Separators**: Visual dividers rendered by `DropdownMenuSeparator` component.

## States

| State | Appearance change | Trigger behavior |
|-------|------------------|------------------|
| Not editable (`canEditTarget=false`) | `rename`, `move`, `file` and `delete` items visually disabled (grayed); `add` enabled | Only `add` is functional; the other items do not respond to click |
| Target selected (`canEditTarget=true`) | All five items visible and enabled | User can click any item |
| Disabled | Trigger appears disabled (visual state depends on GearMenuTrigger) | Trigger does not respond to click |
| Menu open | Dropdown content displays aligned per **align-to-end** | User can click any enabled item |

## Accessibility

- **role**: Trigger element MUST have a button role; menu MUST have a menu role and menu items MUST have menuitem role (provided by DropdownMenu and DropdownMenuItem components).
- **trigger-label**: Trigger MUST be labeled "{Noun} actions" to describe its purpose to assistive technology users.
- **disabled-state-announcement**: Disabled menu items MUST be announced as disabled to assistive technology.
- **touch-target-size**: NEEDS REVIEW: Not implemented in source. `GearMenuTrigger` is 24×24 CSS px (`size-6`) with a 14px icon, below the 44×44 CSS px, 44×44pt and 48×48dp platform minimums; settling it needs a decision on whether this dense header control is held to those minimums (WCAG 2.2 sets 24×24 CSS px as its floor) or the trigger is enlarged.
- **keyboard-navigation**: Menu MUST support arrow keys and Enter/Space to select items (delegated to DropdownMenu component).

## Conformance Test Vectors

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| cgm-001 | render-trigger | Default render | Trigger displays labeled "Category actions" |
| cgm-002 | render-five-items | Menu opened, canEditTarget=false | Five items are visible: "Add category…", "Rename…", "Move…", "Also file in…", "Delete…" |
| cgm-003 | show-target-in-labels | targetName="Q3", canEditTarget=true | `Rename “Q3”…`, `Move “Q3”…`, `Also file “Q3” in…`, `Delete “Q3”…` |
| cgm-004 | omit-target-when-not-editable | targetName="Q3", canEditTarget=false | "Rename…", "Move…", "Also file in…", "Delete…" (target name omitted); "Add category…" unaffected |
| cgm-005 | disable-target-actions-when-not-editable | canEditTarget=false | `rename`, `move`, `file` and `delete` items are disabled; `add` is enabled |
| cgm-006 | enable-add-always | canEditTarget=false, no target | "Add category…" is enabled and clickable |
| cgm-007 | render-separators | Menu opened | Two visual separators present: one after "Add", one before "Delete" |
| cgm-008 | invoke-callback-on-action | Click "Add category…" | onAction("add") is called |
| cgm-009 | invoke-callback-on-action | Click `Delete “Q3”…` with canEditTarget=true | onAction("delete") is called |
| cgm-010 | respect-disabled-prop | disabled=true | Trigger is visually disabled and does not open menu |
| cgm-011 | style-delete-destructive | Menu opened | "Delete" item uses the platform's destructive/error styling (e.g., red text via `text-apt-red` on web) |
| cgm-012 | align-to-end | Menu opened, LTR locale | Menu content aligns to the right edge of the trigger |
| cgm-013 | align-to-end | Menu opened, RTL locale | Menu content aligns to the left edge of the trigger (its trailing edge under RTL) |
| cgm-014 | render-trigger | noun="item" | Trigger displays "Item actions"; the "Add item…" item is present |
| cgm-015 | show-target-in-labels | targetName=null, canEditTarget=true | Bare verb labels: "Rename…", "Move…", "Also file in…", "Delete…"; the four items are enabled |
| cgm-016 | respect-disabled-prop, disable-target-actions-when-not-editable | disabled=true, canEditTarget=false | Trigger is disabled and does not open the menu |
| cgm-017 | show-target-in-labels | Menu open, targetName changes from "Q3" to "Q4", canEditTarget=true | Labels update to `Rename “Q4”…`, `Move “Q4”…`, `Also file “Q4” in…`, `Delete “Q4”…` without closing the menu |
| cgm-018 | render-trigger | noun="" | Trigger label reads " actions" (leading space) and the add item reads "Add …" (see Edge Cases, Empty string noun) |
## Edge Cases

- **Null targetName**: When targetName is null (no selection), labels use the bare verb form without a target name reference (e.g., "Rename…" instead of `Rename “{name}”…`).
- **Omitted noun**: When the `noun` prop is not provided, the default parameter substitutes "category" (lowercase in item labels, capitalized to "Category" in the trigger label).
- **Empty string noun**: When `noun=""` is passed explicitly, the default parameter does not apply (defaults only substitute for `undefined`, not for an empty string), so the noun stays empty: item labels read "Add …" and the trigger label reads " actions" (leading space, no noun).
- **Custom noun**: When noun is provided (e.g., "tag", "note"), labels and trigger are updated accordingly (e.g., trigger reads "Tag actions", add reads "Add tag…").
- **Disabled with no target**: When both disabled=true and canEditTarget=false, the trigger is disabled and all target-specific actions are also disabled in the UI.
- **Rapid clicking**: The component does not debounce. Each activation of an enabled item invokes `onAction` once; whether an item can be activated twice before the menu closes is the dropdown primitive's behavior, not this component's.
- **Dynamic targetName change**: If targetName prop changes while menu is open, labels reflect the new target immediately.

## Configuration

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| targetName | string &#124; null | (required) | The name of the selected category row to display in action labels. When null, labels do not include a target. |
| canEditTarget | boolean | (required) | Whether the target-specific actions (rename, move, file, delete) are available. Controls the disabled state of four menu items. |
| noun | string | "category" | Singular, lowercase noun used in labels and trigger title. E.g., "tag", "item", "note". Capitalized in trigger label. |
| onAction | (action: "add" &#124; "rename" &#124; "move" &#124; "file" &#124; "delete") => void | (required) | Callback invoked when any menu item is clicked. Receives the action type — the `CategoryGearAction` union: "add", "rename", "move", "file", or "delete". |
| disabled | boolean | false | When true, the trigger is disabled and the menu cannot be opened. |
| className | string | undefined | Optional CSS class to apply to the trigger element (passed to GearMenuTrigger). |

## Deep Linking

Not applicable: This is a UI component block for inline menu rendering, not a routable feature. Deep linking is managed by the host application.

## Localization

Applicable. The component currently builds every label by concatenating a verb, an optional quoted target name, and a suffix (`labelFor`) at render time, and capitalizes the noun for the trigger label. Concatenation breaks in languages whose word order differs from English, so each label MUST be authored as a single, whole, localized template string with named placeholders — never assembled from separately translated fragments:

| String Key | Default (en) | Context |
|-----------|-------------|---------|
| category_gear_menu.trigger_label | "{noun} actions" | Trigger label; `{noun}` is the capitalized noun |
| category_gear_menu.add | "Add {noun}…" | Add item label |
| category_gear_menu.rename | "Rename…" | Rename item label, no target |
| category_gear_menu.rename_target | "Rename “{target}”…" | Rename item label, with target |
| category_gear_menu.move | "Move…" | Move item label, no target |
| category_gear_menu.move_target | "Move “{target}”…" | Move item label, with target |
| category_gear_menu.file | "Also file in…" | File item label, no target |
| category_gear_menu.file_target | "Also file “{target}” in…" | File item label, with target |
| category_gear_menu.delete | "Delete…" | Delete item label, no target |
| category_gear_menu.delete_target | "Delete “{target}”…" | Delete item label, with target |

The trigger label's initial-letter capitalization of `noun` is a casing transform and therefore locale-sensitive: implementations MUST apply the current locale's casing rules (e.g., a locale-aware title-case call), never an invariant-culture uppercasing call, since which letters change case — and whether capitalization applies at all — varies by language.

## Accessibility Options

Not applicable: The source code does not check or respond to accessibility display options such as Reduce Motion or Increase Contrast. Implementations SHOULD respect platform accessibility display options at the host level.

## Feature Flags

Not applicable: No feature flags are defined in the component source.

## Analytics

Not applicable: The component does not emit analytics events. Event tracking is the responsibility of the host application that calls the onAction callback.

## Privacy

Not applicable: The component does not collect, store, or transmit any data.

## Logging

Not applicable: No logging is implemented in the component.

## Platform Notes

- **React/Web**: Use the `DropdownMenu`, `DropdownMenuContent`, `DropdownMenuItem`, and `DropdownMenuSeparator` primitives, which provide ARIA menu semantics (roles, keyboard navigation) out of the box; `GearMenuTrigger` provides the icon trigger. Render the menu content with `align="end"` so it tracks the trigger's trailing edge under both LTR and RTL. Apply the platform's destructive/error text class (`text-apt-red`) to the delete item.
- **SwiftUI**: Start with SwiftUI's `Menu` control, using a gear icon from `Image(systemName: "gearshape.fill")` as the trigger. Render all five items unconditionally and apply `.disabled(!canEditTarget)` to the four target actions — never omit them conditionally, since omitting rather than disabling contradicts **disable-target-actions-when-not-editable**. Use `Button(role: .destructive)` for the delete item so the platform applies its own destructive styling. Include the target name in action labels using string interpolation when available.
- **Compose**: Build from Compose's `DropdownMenu` and `DropdownMenuItem` composables. Use Material Design 3 Menu specs for spacing and elevation. Apply conditional *enabled* states based on `canEditTarget` — disable, never omit, the four target items. Use the app's error color token (e.g. `MaterialTheme.colorScheme.error`) for the delete item text. Icon rendering uses Compose Material Icons (gear icon).
- **AppKit / UIKit**: On macOS (AppKit), use `NSMenu` with `NSMenuItem` for each action; set the menu's `autoenablesItems = false` and set each item's `isEnabled` explicitly so the four target items can be disabled, and style the delete item's destructive state with an attributed title using `NSColor.systemRed` (AppKit has no destructive-role menu attribute). On iOS (UIKit), use `UIMenu` and `UIAction`; set `.attributes = .disabled` on the four target actions when `canEditTarget` is false, and `.attributes = .destructive` on the delete action so the system applies its own destructive styling. The gear icon comes from `UIImage(systemName: "gearshape.fill")`.
- **WinUI 3**: Use `MenuFlyout` with `MenuFlyoutItem` controls. Bind the `IsEnabled` of "Rename", "Move", "File", and "Delete" items to the `canEditTarget` property. Use a `MenuFlyoutSeparator` between logical groups. Set `Foreground` to the app's error color resource (e.g. `{ThemeResource SystemFillColorCriticalBrush}`) for the delete item. Position the menu with `Placement="BottomEdgeAlignedRight"`, which anchors to the trigger's trailing edge and mirrors correctly under RTL layouts.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/blocks/category-gear-menu.tsx` | confirmed (2.0.0) |
| apple | (planned) | planned |
| android | (planned) | planned |
| windows | (planned) | planned |

## Design Decisions

**Decision**: The menu exposes two distinct verbs, Move and File, rather than a single combined action.
**Rationale**: Move rewrites the filing the user walked in through — one place becomes another — while File adds a second filing without touching the first, which is the only way to expose the DAG's ability for a category to live in two branches at once; the label reads "Also file … in" rather than a word like "Duplicate" because it names the graph operation (adding a filing), and "Also" signals that the original filing is kept.
**Approved**: pending

**Decision**: The component is intentionally stateless (a "dumb" component): it makes no decisions about what is editable, when dialogs open, or what data is valid.
**Rationale**: All of that logic lives in the host, which tracks the current selection and can update the target independently of the menu's own lifecycle; if the menu instead closed over the target at registration time, a rename would leave it acting on stale data after the rename completed.
**Approved**: pending

**Decision**: The "Add" action is always enabled, regardless of `canEditTarget`.
**Rationale**: Add creates a new category at the list's own level (a new root in the root list), a question the current selection cannot answer, so there is no selection state that should ever disable it.
**Approved**: pending

**Decision**: Action labels include the target's name when one is available (e.g. `Rename “Q3”…`) rather than a bare verb.
**Rationale**: The menu can be opened from a header that is not the current selection; without the name, a bare "Rename…" would leave the user guessing whether the action applies to the header, the selected row, or something else.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| must-support-rtl-languages ([adc.guideline.implementing.internationalization.rtl-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4cb7c242-3ade-4d59-9c74-67c1d5f9c107)) | partial | Internationalization |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The screen-reader, keyboard, and should-follow-wai-aria-authoring-practices statuses rest on the `DropdownMenu`/`DropdownMenuItem`/`GearMenuTrigger` primitives this component composes, each with its own recipe; must-size-targets-for-accurate-input is partial because the trigger is 24×24 CSS px, below the platform minimums (see the open question on must-size-targets-for-accurate-input), and must-meet-wcag-aa-contrast is partial because the color-token values live in the theme, not in this source; the internationalization statuses rest on `labelFor` and the JSX literals in `category-gear-menu.tsx`, which build every label from hardcoded English fragments with no localization resource lookup. Best-practices statuses rest on the component being, in the source's own words, "deliberately DUMB" — composing `DropdownMenu` primitives and reporting the chosen action via `onAction`, with no data access or business rule of its own (should-separate-ui-logic-and-data: passed) — and on `categoryGearMenu.test.tsx` directly rendering `CategoryGearMenu` and asserting its behavior (must-unit-test-business-logic: passed).

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 2.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 2.0.0 | 2026-11-14 | Mike Fullerton | Verified against source: corrected behavior, states and platform notes |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Added best-practices compliance rows (separation-of-concerns: passed, unit-test-coverage: passed). |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: renamed requirements to subject-only kebab-case throughout (bullets, test vectors, edge cases); fixed the "file" and "delete" item label text to match `labelFor`'s actual output ("Also file in…" / "Delete…") and corrected the resulting States/Configuration/test-vector text; added the `omit-target-when-not-editable` requirement and test vector for the `targetName`-set-but-`canEditTarget`-false case; resolved the States "Default" contradiction with the Configuration default; reworded `style-delete-destructive` and `align-to-end` to name platform-native destructive styling and trailing-edge/RTL alignment instead of a hardcoded color or "(right)", and added an RTL test vector; corrected cgm-012's expectation and requirement mapping; restructured Design Decisions into Decision/Rationale/Approved form and clarified the Move-vs-File rationale; defined `CategoryGearAction` inline in Configuration; marked Localization applicable with whole-string templated keys and a note on locale-sensitive casing; added a Compliance table; dropped source-only implementation detail (Radix/relative-path mention, "no debouncing in source") from Platform Notes and Edge Cases in favor of spec language; corrected Platform Notes (SwiftUI/UIKit native destructive controls instead of ad hoc color, SwiftUI disables rather than conditionally renders, AppKit enable/destructive guidance, WinUI 3 `Placement`/theme-resource names); gave the touch-target minimum per platform; split the "Empty noun" edge case into omitted-prop vs. empty-string behavior; added `gear-menu-trigger` and `dropdown-menu` to `depends-on`. |
| 1.0.0 | 2026-09-22 | Mike Fullerton | Initial creation |
