---
id: a00ae32f-afca-48d0-82f0-f9d7b963509b
title: "CheckboxListDialog"
type: recipe
version: 1.0.1
status: review
language: en
created: 2026-12-14
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A dialog that asks which of a list of things to choose: a checkbox row per thing with a label, an optional detail and note, Cancel and a host-named confirm, the checked ids handed back, and the toggles forgotten on close."
platforms:
  - typescript
  - web
tags:
  - dialog
  - modal
  - checkbox
  - list
ingredients:
  - 972be0d0-a9f5-45cd-a23b-c8329410b3d1
  - a105b6cf-307d-4156-8b73-468f627f3c9b
  - f3c25236-d72f-4a7b-839a-b7f335b3acd0
  - c9e70ad4-89c9-4c44-a2d6-a64da32a64af
depends-on: []
related:
  - 550f00f7-bfb2-415e-9b15-bd5dce015500
  - 3dadb531-590c-421d-910b-7b1363b54a6d
  - fe16d4e0-8d92-4c13-a273-2abadb1707c2
references: []
approved-by: ""
approved-date: ""
---

# CheckboxListDialog

## Overview

A dialog in `@adh-sdk/ui/blocks` that asks which of a list of things to choose. There is one row per thing, each with a checkbox, a label, an optional detail beside the label and an optional note under it. Cancel and a confirm button sit in the footer, and the host names the confirm button's label ("Save", "Upload"). Use it when the reader must pick any number of items from a list the host already has, and the choice is made and sent as a whole. A choice of exactly one item, or a form with typed fields, belongs to another dialog.

The host hands the dialog the state it has (each row's `checked`) and reads back the ids that end up checked. The dialog keeps the reader's toggles itself until it closes, so a host never mirrors them. With no rows the dialog shows the host's empty message, and the host may offer one extra action (its first consumer uses "Add a file list"), which usually adds a row.

The confirm is asynchronous and owned by the host. While it runs the list and both buttons are held and nothing dismisses the dialog. A failure shows inside the dialog and leaves it open; success closes it. Closing forgets the toggles, so every opening starts from the rows.

First consumer: the Files topic of the Sites feature, where an element is checked for each part of a page that shows a file (`SiteFilesPane.tsx`). The block sits in the same family as the other fixed dialogs that share the `BusyLock` from `dialog-chrome.tsx`.

## Ingredients

| Name | Ingredient | Role | Required | Configuration |
|------|------------|------|----------|---------------|
| Dialog | [adhsdk.ingredient.ui.components.overlays.dialog](cookbook:972be0d0-a9f5-45cd-a23b-c8329410b3d1) | The modal shell: title, optional description, footer, close ×, focus trap, Escape, no backdrop dismissal | Yes | `max-w-lg`; `showClose` off while busy |
| Checkbox | [adhsdk.ingredient.checkbox](cookbook:a105b6cf-307d-4156-8b73-468f627f3c9b) | One box per row | Yes | controlled `checked`; `aria-labelledby` the label; `aria-describedby` the note |
| Button | [adhsdk.ingredient.ui.components.actions.button](cookbook:f3c25236-d72f-4a7b-839a-b7f335b3acd0) | Cancel (`ghost`, `sm`), confirm (`sm`), extra action (`outline`, `sm`) | Yes | disabled while busy |
| ErrorText | [adhsdk.ingredient.ui.components.inputs.error-text](cookbook:c9e70ad4-89c9-4c44-a2d6-a64da32a64af) | The one error line above the footer | Yes | the failure, else the host's `error` |

Composed shared primitive without its own ingredient: `BusyLock`, exported by `blocks/dialog-chrome.tsx`, a disabled and inert `fieldset` with `display: contents` that locks the list and the extra action while the confirm runs. The `RecordSettingsDialog` and `MultiStepDialog` blocks share it.

## Integration Requirements

Dialog-level behavior that the shared `Dialog` primitive supplies (modal semantics, focus trap and restore, Escape and × closing, no dismissal by a click outside) is described in the Dialog ingredient and relied on here; the rows below state only what this block adds or depends on observably.

### Rows

- **row-per-item**: The dialog MUST render one row, in the order given, for each entry of `rows`, and each row MUST contain one checkbox.
- **row-label**: A row's checkbox MUST take its accessible name from the row's `label`.
- **row-label-display**: A row's `label` MUST be shown on one line, truncated with an ellipsis when it does not fit.
- **row-detail**: A row MUST show its `detail` beside the label when `detail` is present, and the detail MUST NOT shrink or truncate before the label does.
- **row-note-display**: A row MUST show its `note` on a line under the label when `note` is present.
- **row-note-description**: A row's checkbox MUST be described by the row's note when `note` is present, and MUST have no description when it is absent.
- **row-click-target**: Activating a row's label, detail or note MUST toggle that row's checkbox, because the whole row is the checkbox's label.
- **row-initial-state**: Each checkbox MUST open in the state its row's `checked` says.
- **row-disabled**: A row whose `disabled` is true MUST show its checkbox disabled and MUST NOT change state when activated.
- **row-ids-unique**: Row ids SHOULD be unique within `rows`. The rationale is in the Design Decisions entry on duplicate ids.

### State kept by the dialog

- **toggle-kept**: A toggle the reader makes MUST stay in place until the dialog closes, including across host re-renders that pass the same rows.
- **toggle-back-follows-row**: A row the reader has toggled back to the state its own `checked` says MUST again follow its `checked`, so a later change of that row's `checked` by the host MUST show in the box.
- **row-added-while-open**: A row the host adds while the dialog is open MUST open in the state its `checked` says and MUST NOT disturb the toggles of other rows.
- **close-forgets**: When `open` becomes false, the dialog MUST discard every toggle, the busy state and its own failure, so the next opening starts from the rows' `checked`.

### Confirming

- **confirm-label**: The confirm button MUST show `confirmLabel` while no confirm is running.
- **confirm-set**: Activating the confirm MUST call `onConfirm` once with a set holding the id of each row that is checked at that moment.
- **confirm-set-disabled-rows**: A disabled row that is checked MUST be in the set handed to `onConfirm`.
- **confirm-nothing-checked**: The confirm button MUST stay enabled when no row is checked, and MUST then call `onConfirm` with an empty set.
- **confirm-no-rows**: The confirm button MUST stay enabled when there are no rows, and MUST then call `onConfirm` with an empty set.
- **confirm-success-closes**: When `onConfirm` returns or resolves, the dialog MUST call `onClose` once.
- **confirm-failure-stays-open**: When `onConfirm` throws or rejects, the dialog MUST NOT call `onClose` and MUST stay open.
- **failure-text-error**: When the thrown value is an `Error`, the dialog MUST show its `message` above the buttons.
- **failure-text-other**: When the thrown value is not an `Error`, the dialog MUST show `failureMessage`, which defaults to "Something went wrong.".
- **failure-retry**: After a failure the list and both buttons MUST be enabled again, with the reader's toggles unchanged, so the confirm can be activated again.
- **failure-cleared**: A new confirm MUST clear the previous failure before `onConfirm` runs.
- **host-error**: The host's `error`, when it is non-empty, MUST be shown above the buttons while the dialog has no failure of its own, and the dialog's own failure MUST take precedence over it.
- **error-announced**: The error line MUST be exposed with the `alert` role.

### While the confirm runs

- **busy-label**: While `onConfirm` runs, the confirm button MUST show `busyLabel`, or `confirmLabel` when no `busyLabel` is given.
- **busy-buttons**: While `onConfirm` runs, the Cancel and confirm buttons MUST be disabled.
- **busy-list**: While `onConfirm` runs, every checkbox and the extra action MUST be disabled and MUST NOT respond to pointer or keyboard input, and the list's container MUST be exposed as busy.
- **busy-no-dismiss**: While `onConfirm` runs, the × MUST be hidden and neither Escape nor any other route MUST call `onClose`.
- **confirm-once**: A second activation of the confirm while `onConfirm` runs MUST be ignored.

### Cancelling

- **cancel-closes**: Activating Cancel, the ×, or Escape while no confirm runs MUST call `onClose` once and MUST NOT call `onConfirm`.
- **cancel-label**: The cancel button MUST read "Cancel".
- **outside-click**: A click outside the dialog MUST NOT call `onClose`.

### Header, empty state and extra action

- **title-shown**: The dialog MUST show `title` as its heading.
- **description-shown**: The dialog MUST show `description` below the title only when it is given.
- **empty-message**: With no rows, the dialog MUST show `emptyMessage` in place of the list when it is given, and MUST show no list and no message when it is not.
- **extra-action**: When `extraAction` is given, the dialog MUST show a button with its `label` below the list, or below the empty message, and activating it MUST call its `onClick`.
- **extra-action-disabled**: The extra action MUST be disabled when `extraAction.disabled` is true.

### Appearance and identification

- **list-scroll**: The list MUST scroll vertically once it is taller than 20rem (320 CSS pixels at the default root size), and the dialog MUST NOT grow past that for the list.
- **dialog-width**: The dialog MUST be at most 32rem (512 CSS pixels) wide unless the host's `className` overrides it, and `className` MAY override it where the rows need more room.
- **dialog-mark**: The dialog's content element MUST carry the `data-checkbox-list-dialog` attribute, which a host's tests use to find the shared dialog.
- **theme-tokens**: Every colour MUST come from an `apt-*` theme token class, never a raw colour value.

### Open questions

- **target-size**: NEEDS REVIEW: Not implemented in source. The box is 16 by 16 CSS pixels (`size-4`) and the row is its label with 8px of horizontal and 6px of vertical padding around one line of `text-sm` text, which the source does not measure against a minimum target size. Settled by a decision whether the row, not the box, is the target and by a measured height against the platform's target-size figure (44 by 44 points on Apple platforms, 48 by 48 dp on Android).
- **text-contrast**: NEEDS REVIEW: Not implemented in source. The detail, note, description and empty message use `text-apt-text-muted`, and the hover fill is `bg-apt-surface-2`, but the source does not state a contrast ratio for either pairing. Settled by computing the ratios of those tokens in the light and dark themes against WCAG 2.1 AA (4.5:1 for normal text).

## Layout

```
┌ {title} ───────────────────────────────────── × ┐   max 32rem wide
│  {description}                                    │   only when given
│                                                   │
│  ┌ list: scrolls past 20rem ───────────────────┐ │
│  │ [x] label                      detail       │ │   one row per thing
│  │     note under the label                    │ │
│  │ [ ] label                                   │ │
│  └─────────────────────────────────────────────┘ │
│  — or, with no rows: {emptyMessage} —             │
│  [ extra action ]                                 │   outline, small
│                                                   │
│  {error line, red}                                │   only when there is one
│                          [ Cancel ]  [ Confirm ]  │   footer, right aligned
└───────────────────────────────────────────────────┘
```

- The header, the busy-locked body, the error line and the footer stack in a grid with the Dialog's own gap.
- Each row is a label that spans the row: the box at the left, top aligned with the first line, then the label and detail on one baseline, then the note.
- Row gap is 4px (`gap-1`); a row has 8px of horizontal and 6px of vertical padding and a `bg-apt-surface-2` fill on hover.
- The × is shown only while no confirm runs.

## Shared State

| State | Source | Consumer | Direction | Mechanism |
|-------|--------|----------|-----------|-----------|
| `open` | Host | Dialog, close reset | one-way | prop; the dialog asks to close through `onClose` |
| `rows` (id, label, detail, note, checked, disabled) | Host | Row list | one-way | prop |
| toggles (map of id to the reader's choice, held only where it differs from the row's `checked`) | CheckboxListDialog | Each row's box, the confirm set | two-way inside the dialog | component state, reset when `open` turns false |
| checked set | CheckboxListDialog | Host's `onConfirm` | one-way up | callback argument, built from `rows` at the moment of confirm |
| `busy` | CheckboxListDialog | BusyLock, buttons, ×, extra action | one-way | component state, set around `onConfirm` |
| failure | CheckboxListDialog | Error line | one-way | component state, set from the thrown value |
| `error` | Host | Error line | one-way | prop, shown only when there is no failure |
| `extraAction` | Host | Extra button | one-way up on activation | prop with an `onClick` callback |

## Integration Test Vectors

Vectors marked "test" come from `packages/web/packages/ui/src/__tests__/checkboxListDialog.test.tsx` (the suite is labelled 4.4.22); the others are derived from the component source and have no test of their own yet. Rows used below: A is "Downloads", detail "File list", checked; B is "File link", note "Now links brief.pdf; it will be replaced.", unchecked.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| clb-001 | row-per-item, row-label, row-initial-state, row-detail, row-note-display, dialog-mark | Test "4.4.22 opens each box as its row says, with the row's detail and note": open with A and B | Checkbox "Downloads" has `aria-checked` true; "File link" false; "File list" and the note text are visible; the dialog has `data-checkbox-list-dialog` |
| clb-002 | row-note-description, row-label | Open with A and B and read the accessibility tree | Checkbox "File link" is described by the note text; checkbox "Downloads" has no description |
| clb-003 | row-click-target | Click the note text of row B | Checkbox "File link" becomes checked |
| clb-004 | row-disabled, confirm-set-disabled-rows | Open with row B `disabled: true, checked: true`; click it; click Save | Box stays checked and disabled; the set handed to `onConfirm` contains `b` |
| clb-005 | toggle-kept, confirm-set, confirm-success-closes, confirm-label | Test "4.4.22 confirms with the ids left checked, then closes": click "Downloads" off and "File link" on, click Save | `onConfirm` called once with the set `{b}`; `onClose` called once; the dialog is gone |
| clb-006 | toggle-back-follows-row | Click "File link" on, click it off, then re-render with row B `checked: true` | Checkbox "File link" is checked |
| clb-007 | row-added-while-open | Test "4.4.22 a row the host adds while open opens as it says, and is confirmed": empty rows, click "Add a file list", which adds `{id: "new", checked: true}`, click Save | Checkbox "New file list" is checked; `onConfirm` receives the set `{new}` |
| clb-008 | toggle-kept, row-added-while-open | Open with A and B, click "File link" on, host adds row C checked | "File link" is still checked; C is checked |
| clb-009 | cancel-closes | Test "4.4.22 Cancel confirms nothing and closes": click "File link", click Cancel | `onConfirm` not called; `onClose` called once |
| clb-010 | cancel-closes | Press Escape while no confirm runs | `onClose` called once; `onConfirm` not called |
| clb-011 | close-forgets | Test "4.4.22 closing forgets the toggles: the next opening starts from the rows": click "File link" on, Cancel, then Reopen | "File link" is unchecked |
| clb-012 | confirm-failure-stays-open, failure-text-error, error-announced | Test "4.4.22 keeps a failure inside the open dialog": `onConfirm` rejects with `Error("Couldn't save the layout.")`; click Save | The text "Couldn't save the layout." is shown (in an element with role `alert`, from ErrorText; the test does not check the role); the dialog is still open; `onClose` not called |
| clb-013 | failure-text-other | `onConfirm` rejects with the string "boom" and `failureMessage` is not given | The text "Something went wrong." is shown; the dialog stays open |
| clb-014 | failure-text-other | As clb-013 with `failureMessage="Couldn't save the layout."` | The text "Couldn't save the layout." is shown |
| clb-015 | confirm-failure-stays-open | `onConfirm` throws synchronously `new Error("nope")` | The text "nope" is shown; the dialog stays open |
| clb-016 | failure-retry, failure-cleared | After clb-012, make `onConfirm` resolve and click Save again | While it runs the old message is gone; on resolve `onClose` is called once; the toggles made before the failure were still in place at the retry |
| clb-017 | busy-label, busy-buttons, confirm-success-closes | Test "4.4.22 holds the buttons while the confirm runs": `onConfirm` returns a pending promise; click Save | A button named "Saving…" is disabled; Cancel is disabled; after the promise resolves the dialog closes |
| clb-018 | busy-label | As clb-017 with no `busyLabel` | The confirm button still reads "Save" and is disabled |
| clb-019 | busy-list, busy-no-dismiss | As clb-017, then click a checkbox and press Escape | The checkbox does not change; the × is not rendered; `onClose` not called |
| clb-020 | busy-list | As clb-017 with an `extraAction` | The extra button is disabled |
| clb-021 | confirm-once | As clb-017, activate the confirm a second time | `onConfirm` has been called exactly once |
| clb-022 | confirm-nothing-checked | Uncheck every row, click Save | The Save button is enabled; `onConfirm` is called with an empty set |
| clb-023 | confirm-no-rows, empty-message | Test "4.4.22 shows the empty message with no rows, and offers the extra action": rows empty, `emptyMessage` "This page has no file list, file link or image."; then (derived, not in the test) click Save | The message is shown and no checkbox is present (test); `onConfirm` is called with an empty set (derived) |
| clb-024 | empty-message | Rows empty, no `emptyMessage` | No list and no message are rendered |
| clb-025 | extra-action, extra-action-disabled | Same test as clb-023: click "Add a file list"; then render it with `disabled: true` | `onClick` called once; with `disabled: true` the button is disabled |
| clb-026 | host-error | Host passes `error="Offline"` and the confirm has not failed | "Offline" is shown above the buttons |
| clb-027 | host-error | Host passes `error="Offline"`; `onConfirm` rejects with `Error("Refused")` | Only "Refused" is shown |
| clb-028 | title-shown, description-shown | Open with `title` "Where is run.png shown?" and no description | The title is the dialog's heading; no description element exists |
| clb-029 | outside-click | Click on the backdrop | `onClose` not called; the dialog stays open |
| clb-030 | list-scroll | Open with 30 rows | The list's height is 320 CSS pixels and scrolls vertically; the dialog height does not grow with the rows |
| clb-031 | row-label-display, row-detail | A row with a 200-character label and detail "File list" | The label shows on one line with an ellipsis; the detail text is fully visible |
| clb-032 | dialog-width | Open with no `className`; then with `className="max-w-2xl"` | The first is at most 512 CSS pixels wide; the second is wider |
| clb-033 | cancel-label, confirm-label | Open with `confirmLabel="Upload"` | Buttons read "Cancel" and "Upload" |
| clb-034 | row-ids-unique | Two rows with the same id, one checked and one not; click one | Both boxes show the same state, and the confirm set holds that id once |
| clb-035 | theme-tokens | Search the block's source for colour literals | None found; only `apt-*` classes |

The two open questions have no vector: `target-size` and `text-contrast` need a measurement, not an input and an expected output. `row-ids-unique` is a SHOULD and is covered by clb-034.

## Edge Cases

Offline or disconnected state: not applicable to the dialog itself, which makes no network request. Whatever `onConfirm` sends is the host's, and a failure it throws is handled as in the failure rows below.

Concurrent access: not applicable beyond the confirm: the dialog is one component instance with state held in React, and a second activation while `onConfirm` runs is ignored (**confirm-once**).

- No rows, no `emptyMessage`: the body shows nothing for the list, any `extraAction` still shows, and the confirm stays enabled and returns an empty set (MUST; **empty-message**, **confirm-no-rows**).
- No rows and an `emptyMessage` plus an `extraAction`: the message shows with the button under it (MUST; **empty-message**, **extra-action**).
- A row with no `note` and no `detail`: the row shows the box and the label only, and the box has no description (MUST; **row-note-description**).
- A very long label: truncated on one line with an ellipsis and no tooltip; the detail keeps its width (MUST; **row-label-display**, **row-detail**).
- Many rows: the list scrolls inside 20rem; the dialog does not grow (MUST; **list-scroll**).
- Every row checked, or none checked: the confirm hands back every id, or an empty set, and is never disabled for either (MUST; **confirm-nothing-checked**).
- A disabled row: it cannot be toggled and still counts in the confirm set when checked (MUST; **row-disabled**, **confirm-set-disabled-rows**). The dialog does not look at `disabled` when it builds the set.
- A row removed from `rows` while open: the confirm set is built from the current `rows`, so its id is not in the set whatever its toggle was (MUST; **confirm-set**).
- A row's `checked` changed by the host while the reader has not touched it: the box follows the new value (MUST; **toggle-back-follows-row**). Once the reader has toggled it, the reader's value is kept.
- Duplicate row ids: the dialog does not check for them; the rows share one toggle entry, so they change together, and the set holds the id once (SHOULD be avoided; **row-ids-unique**).
- `onConfirm` throws synchronously, rejects, or rejects with a value that is not an `Error`: the dialog stays open, shows the message or `failureMessage`, and can confirm again (MUST; **confirm-failure-stays-open**, **failure-retry**).
- `onConfirm` throws an `Error` whose message is an empty string: the dialog's failure becomes the empty string, which is not null, so the host's `error` is hidden and no line is drawn; the failure is silent (actual behavior; the dialog stays open, MUST per **confirm-failure-stays-open**).
- The host's `error` and a failure of the dialog's own at once: only the dialog's failure shows (MUST; **host-error**).
- `onClose` called after the confirm resolves but the host does not set `open` false: the dialog stays open with its toggles intact, because `open` is the host's (MUST; **confirm-success-closes** is a call, not a close).
- The host sets `open` false while `onConfirm` is still running: the dialog resets as for any close, but the running confirm still settles afterwards, calling `onClose` on success or setting a failure on error. The dialog does not cancel the confirm (actual behavior; hosts SHOULD NOT close the dialog while a confirm runs).
- Escape, ×, Cancel and a click outside while a confirm runs: none closes the dialog (MUST; **busy-no-dismiss**, **outside-click**).
- A click outside the dialog at any time: ignored, by the shared Dialog's pointer-dismissal setting (MUST; **outside-click**).
- A row whose `label` is empty: the box has an empty accessible name; the source does not guard it (actual behavior).

## Platform Notes

- **SwiftUI**: Start from a `.sheet` holding a `NavigationStack` and a `List` of rows; use `Toggle(isOn:)` per row with `.toggleStyle(.checkbox)` on macOS, and on iOS a `Button` that shows a `checkmark.square` or `square` SF Symbol, since iOS has no checkbox toggle style. Place Cancel with `ToolbarItem(placement: .cancellationAction)` and the confirm with `.confirmationAction`, as the [Apple sheets guidance](https://developer.apple.com/design/human-interface-guidelines/sheets) shows. Keep the toggles in a `@State` dictionary and clear it when the sheet disappears. Hold the list and buttons with `.disabled(busy)` and keep the sheet open while busy with `.interactiveDismissDisabled(busy)`. The note is a `Text` under the label and `.accessibilityHint`; the row is one `.accessibilityElement(children: .combine)`. Differs from the source: there is no `inert`, and the confirm is an `async` closure in a `Task`.
- **Compose**: Start from `Dialog` or `AlertDialog` with a `LazyColumn` capped by `Modifier.heightIn(max = 320.dp)`; each row is a `Row` with `Modifier.toggleable(role = Role.Checkbox)` over a `Checkbox` and a `Column` for label, detail and note, so the whole row is the target as in the source. Use `DialogProperties(dismissOnClickOutside = false, dismissOnBackPress = !busy)` for the source's dismissal rules, `confirmButton` and `dismissButton` for the footer, and hold toggles in `rememberSaveable { mutableStateMapOf<String, Boolean>() }` that is dropped when the dialog leaves composition. Material 3 sets the minimum target at 48 dp ([Material 3 checkbox](https://m3.material.io/components/checkbox/overview), [dialogs](https://m3.material.io/components/dialogs/overview)). Differs: Compose has no `inert`; set `enabled = !busy` on each control.
- **React/Web**: The source files are `packages/web/packages/ui/src/blocks/checkbox-list-dialog.tsx`, exported from `blocks/index.ts`, with its test in `packages/web/packages/ui/src/__tests__/checkboxListDialog.test.tsx` and first consumer `packages/web/packages/features/adh-sites/src/SiteFilesPane.tsx`. It composes the shared `Dialog`, `Checkbox` (a Base UI checkbox, so its state shows as `aria-checked`), `Button`, `ErrorText` and `BusyLock`. Toggles are kept in a `Map` in state and reset by adjusting state while rendering the change of `open`, not in an effect. For accessibility on the web, follow [WCAG 2.1](https://www.w3.org/TR/WCAG21/) AA.
- **AppKit / UIKit**: On macOS, present a sheet with `NSWindow.beginSheet` containing an `NSTableView` or `NSStackView` of `NSButton` checkboxes made with `NSButton(checkboxWithTitle:target:action:)`, a Cancel button with the Escape key equivalent and a default confirm button on Return, as in the macOS [sheets guidance](https://developer.apple.com/design/human-interface-guidelines/sheets). On iOS, use a `UITableViewController` in a `UINavigationController` presented modally, with `accessoryType = .checkmark` on checked rows and `UIBarButtonItem`s for Cancel and the confirm; set `isModalInPresentation = true` while busy. iOS rows toggle on `didSelectRowAt`, and the whole cell is the target. Differs: the note is the cell's `detailTextLabel` or a second label, and disabling during busy means `isUserInteractionEnabled = false` on the table.
- **WinUI 3**: Start from `ContentDialog` (see the [Windows dialogs guidance](https://learn.microsoft.com/windows/apps/design/controls/dialogs-and-flyouts/dialogs) and [Fluent 2](https://fluent2.microsoft.design/)). Set `Title` from the title, `PrimaryButtonText` to the confirm label and `CloseButtonText` to "Cancel", and set `XamlRoot` before `ShowAsync`. Put a `StackPanel` in `Content` with the description in a `TextBlock`, a `ListView` with `SelectionMode="None"` and `MaxHeight="320"` whose `ItemTemplate` holds a `CheckBox` (`IsChecked` two-way, `IsEnabled` from the row's `disabled`) whose `Content` is a vertical `StackPanel` of the label (`TextTrimming="CharacterEllipsis"`), the detail and the note, so the whole row is the click target as with the source's label. Set `AutomationProperties.Name` to the label and `AutomationProperties.HelpText` to the note. For the extra action use a `Button`, and for the empty message a `TextBlock` shown with `Visibility`. The checkbox's own visual states cover pointer-over, pressed, checked, unchecked and disabled, so no template is needed. Run the confirm in `PrimaryButtonClick`: take `args.GetDeferral()`, set `IsPrimaryButtonEnabled` and `IsSecondaryButtonEnabled` false and the `ListView` disabled while busy, then complete the deferral on success, or on failure set `args.Cancel = true`, show the message in an `InfoBar` (`Severity="Error"`, `IsClosable="False"`) above the buttons, and re-enable. Handle `Closing` and set `args.Cancel = true` while busy so Escape does not dismiss it. Differs: `ContentDialog` has no close ×, and only one `ContentDialog` may be open per window at a time. Keep the toggles in a `Dictionary` on the view model and clear it in `Closed`.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/blocks/checkbox-list-dialog.tsx` | confirmed (1.0.0) |

## Design Decisions

**Decision**: The dialog keeps the reader's toggles itself, as a map holding an entry only where the choice differs from the row's `checked`, and the host reads back only the checked ids.
**Rationale**: The host hands over the state it has and gets one answer, so it never mirrors toggles. Holding only differences means a row the host adds while the dialog is open, and a row the reader has toggled back, both follow the host's `checked`. The first consumer's "Add a file list" depends on that.
**Approved**: pending

**Decision**: Closing the dialog forgets the toggles, the busy state and the failure, and this is done while rendering the change of `open`, not in an effect.
**Rationale**: Each opening then starts from the rows. Adjusting during render avoids a frame in which the stale toggles show, as the source comment on the pattern says ("never synced in an effect after it").
**Approved**: pending

**Decision**: While `onConfirm` runs, nothing dismisses the dialog: the buttons and the list are disabled, the × is hidden, and Escape does nothing.
**Rationale**: A dismissal mid-action would leave the host unsure whether the choice was sent. The source comment says "never dismiss mid-action". The list is held with `BusyLock`, which is both disabled and inert so that the custom checkbox, which `:disabled` does not reach, is also locked.
**Approved**: pending

**Decision**: A failure of `onConfirm` stays inside the dialog, above the buttons, and the dialog stays open with the toggles as they were.
**Rationale**: The reader can retry without choosing again, and sees the reason next to the buttons rather than behind a closed dialog.
**Approved**: pending

**Decision**: The whole row is a `label` for the checkbox, and the checkbox is named by `aria-labelledby` the label text alone, with the note as its description.
**Rationale**: A click on the words toggles the box, which makes a larger target than the 16px box, and a screen reader reads the label as the name and the note as supporting text rather than one long name. This is a source choice; the open question on `target-size` still stands.
**Approved**: pending

**Decision**: A disabled row still counts in the confirm set when it is checked, and the confirm button stays enabled with nothing checked.
**Rationale**: The source builds the set from each row's checked state and never reads `disabled` there, and it never disables the confirm for an empty choice. The dialog treats an empty choice as an answer like any other. A host that wants a minimum must check the set itself and throw from `onConfirm`.
**Approved**: pending

**Decision**: Row ids SHOULD be unique, and the dialog does not check them.
**Rationale**: The source comment calls the id "Unique in the list" and keys both rows and toggles by it. Rows with one id share one toggle and appear once in the set. Checking at runtime was not built, and a host that cannot guarantee unique ids can derive one.
**Approved**: pending

**Decision**: An `Error` with an empty message produces a silent failure, and a host's `error` is hidden by any failure of the dialog's own, including that one.
**Rationale**: The source takes `e.message` as is and combines the two errors with `??`, which treats an empty string as a value. This is recorded as the actual behavior, not as a recommendation. A host whose confirm can throw an empty message should throw a message instead.
**Approved**: pending

**Decision**: A confirm that settles after the host has closed the dialog still calls `onClose` or sets a failure.
**Rationale**: The source resets state on the change of `open`, but the pending confirm is not cancelled and runs its settle code. The dialog gives the reader no way to close it mid-confirm, so only a host can.
**Approved**: pending

**Decision**: "Cancel" is a literal in the block, the failure default is the literal "Something went wrong.", and the confirm labels come from the host.
**Rationale**: The host names its action ("Save", "Upload") because the dialog does not know the action; the fixed words were not moved to a translation layer. The source has no translation call, so the compliance row for hardcoded strings is failed.
**Approved**: pending

**Decision**: The list is capped at 20rem and the dialog at 32rem, and a host may widen the dialog through `className`.
**Rationale**: The rows are short lines with an ellipsis, so a narrow dialog fits them; a long list scrolls in place so the dialog's footer stays on screen.
**Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | passed | reliability |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | platform-compliance |

Measured against `CheckboxListDialog` in `packages/web/packages/ui/src/blocks/checkbox-list-dialog.tsx`. `should-separate-ui-logic-and-data` passes: the block owns the toggles, the busy state and the failure line, while the rows, the confirm's work and the empty and extra-action content belong to the host, and the dialog shell, checkbox, button, error line and busy lock are the shared components. `must-unit-test-business-logic` passes: `checkboxListDialog.test.tsx` has eight tests with real assertions on the initial states, the confirm set, Cancel, a failure, the busy hold, the empty message with the extra action, a row added while open and the reset on close; they do not cover disabled rows, Escape, the host `error`, a non-`Error` throw or the layout limits, which clb-004, clb-010, clb-013, clb-026 and clb-030 record. `should-return-typed-errors` is partial: a throw or rejection is caught and shown, but an `Error` with an empty message is silent, as the Edge Cases say. `should-retry-transient-failures` passes: the dialog stays open after a failure with the toggles kept and the confirm can run again. `must-fully-support-screen-readers` passes: each box is named by its label, described by its note, the error line has the `alert` role and the busy body is marked `aria-busy`. `must-support-keyboard-and-switch-control` is partial: the boxes and buttons are native or Base UI controls and Escape and Cancel close through the Dialog, but the block adds no key handling of its own and its tests drive only the pointer. `must-size-targets-for-accurate-input` is partial: the row is the target, not the 16px box, and its height is not measured (the open question on `target-size`). `must-meet-wcag-aa-contrast` is partial: every colour is an `apt-*` token whose ratio the block does not state (the open question on `text-contrast`). `must-make-user-facing-strings-localizable` fails: "Cancel" and "Something went wrong." are English literals with no translation call. `must-support-platform-theming` passes: every colour is an `apt-*` class and the block holds no raw colour value.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
