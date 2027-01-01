---
id: e1859aa2-d0c4-4d9a-b926-203dd5fbbca3
title: "AddUsersModal"
type: recipe
version: 1.1.3
status: review
language: en
created: 2026-06-26
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
summary: "A controlled dialog that stages users in a growing DataTable via an inline entry row, then hands the collected rows to an onAdd callback."
platforms:
  - typescript
  - web
tags:
  - modal
  - dialog
  - table
  - users
ingredients:
  - d04eef56-2dbf-4148-964b-c095f242227f
  - 550f00f7-bfb2-415e-9b15-bd5dce015500
depends-on: []
related: []
references: []
approved-by: ""
approved-date: ""
---

# AddUsersModal

## Overview

A modal in `@adh-sdk/ui` for building a list of users to add. It composes
`Dialog` + `DataTable` + `Input` + `UnsavedChangesAlert` + `Button`. Each "Add" appends
the entry row to a table above; the dialog's final "Add" hands the rows to a
caller callback (`onAdd`).

It is a controlled dialog: a growing `DataTable` of staged users on top, an
inline entry row (name / email / phone / admin note) below it with an **Add**
button, and a footer (Cancel / Add).

## Ingredients

| Name | rdid | Role | Required | Configuration |
|---|---|---|---|---|
| DataTable | [adhsdk.ingredient.ui.components.data.data-table](cookbook:d04eef56-2dbf-4148-964b-c095f242227f) | Growing table of staged `DraftUser` rows | yes | columns Name · Email · Phone · Admin note; selection; empty label |
| AlertAndDialog | [adhsdk.recipe.alert-and-dialog](cookbook:550f00f7-bfb2-415e-9b15-bd5dce015500) | The modal `Dialog` shell (`DialogContent max-w-2xl`) + the discard-confirm `UnsavedChangesAlert` | yes | modal semantics; discard-confirm copy |

Composed shared primitives without their own recipes: `Input` and `Field`
(the entry row inputs) and `Button` (entry Add + footer Cancel/Add).

## Integration Requirements

- **add-row-on-enter-or-button**: The AddUsersModal MUST append a `DraftUser`
  to the staged `DataTable`, clear the entry fields, and refocus the Name input
  when Enter is pressed in any entry field or the entry **Add** button is
  activated.
- **ignore-blank-entry**: The AddUsersModal MUST treat an entry with no name,
  email, or phone as fully blank and MUST NOT append a row, even if an admin
  note is present. A note-only entry is a no-op for row-adding purposes, but
  the note field is NOT cleared (only a successful add, or a close that
  resets state, clears the entry fields); a note-only entry still counts as
  dirty for **confirm-cancel-when-dirty** below.
- **tab-order**: The entry row MUST follow DOM order Name → Email → Phone →
  Note → **Add**. The `flex-1` element between Note and Add is layout spacing
  only; it has no effect on tab order.
- **disable-footer-add-when-empty**: The footer **Add** button MUST be
  `disabled` while the staged `DataTable` contains no rows.
- **disable-footer-add-when-busy**: The footer **Add** button MUST be
  `disabled` when `busy` is true.
- **call-onadd-and-close**: Activating the footer **Add** MUST call
  `onAdd(stagedRows)`, then reset internal state (staged rows, selection, and
  entry fields), and call `onClose()` — immediately, regardless of `busy`. The
  modal does not wait for `busy` to clear before calling `onClose()`; the
  caller's `open` prop still governs whether the dialog remains mounted.
  `onAdd` returns `void`, so the modal cannot tell whether the caller's submit
  succeeded: a caller that wants to retry after a failure MUST keep its own
  copy of the rows.
- **confirm-cancel-when-dirty**: Cancel or Esc MUST open a discard-confirm
  `UnsavedChangesAlert` when the staged table has rows OR the entry row has
  content (name, email, phone, or note is non-blank); otherwise it MUST close
  immediately. A backdrop click is inert: the shared `Dialog` sets
  `disablePointerDismissal`, so a backdrop click neither closes the dialog nor
  opens the confirm, regardless of dirty state. `busy` does not disable Cancel
  or Esc. State resets on close.

## Layout

```
┌ Add users ─────────────────────────────────────────────────────┐
│  DataTable: Name · Email · Phone · Admin note                   │  staged rows
│  ┌──────────────────────────────────────────────────────────┐  │
│  │ Ada     │ ada@x.io   │ +1 555 0100 │ priority             │  │
│  └──────────────────────────────────────────────────────────┘  │
│  [ name ][ email ][ phone ][ admin note ]        ……    [ Add ]  │  entry row
│                                                                 │
│                                       [ Cancel ]   [ Add ]      │  footer
└─────────────────────────────────────────────────────────────────┘
```

- `DialogContent` (`max-w-2xl` — the table needs width); the staged `DataTable`
  above; the entry row a `flex items-end gap-2` of `Field`-wrapped `Input`s + a
  `flex-1` spacer + the Add `Button`. Footer right-justified `[ Cancel ][ Add ]`.
- The staged table supports `DataTable` selection (`selectedIds` /
  `onSelectionChange`); at minimum the table shows what is queued.
- No raw hex; no `!important`.

## Shared State

| State | Source | Consumer | Direction | Mechanism |
|---|---|---|---|---|
| stagedRows (`DraftUser[]`) | AddUsersModal | DataTable, footer Add (enabled state), `onAdd` | Down / Up | Component state + prop; `onAdd` callback |
| entryFields {name, email, phone, note} | AddUsersModal | Entry `Input`s | Down / Up | Component state + input `onChange` |
| discardConfirm open | AddUsersModal | AlertAndDialog (UnsavedChangesAlert) | Down | Boolean state |
| busy | Caller | Footer Add | Down | Prop |
| open | Caller | Dialog | Down | Prop (`open`); `onClose` callback up |

## Integration Test Vectors

| ID | Requirements | Input | Expected |
|---|---|---|---|
| T1 | add-row-on-enter-or-button | Type a name, press Enter in a field | Row appended to staged table; entry cleared; Name refocused |
| T2 | add-row-on-enter-or-button | Activate the entry **Add** button (click, not Enter) with a valid entry | Row appended to staged table; entry cleared; Name refocused |
| T3 | ignore-blank-entry | Empty entry, press Enter / activate Add | No row added (no-op) |
| T4 | ignore-blank-entry | Entry has only an admin note (name/email/phone blank), press Enter / activate Add | No row added (no-op); note remains in the field, not cleared |
| T5 | disable-footer-add-when-empty | 0 staged rows | Footer Add disabled |
| T6 | disable-footer-add-when-empty | ≥1 staged row | Footer Add enabled |
| T7 | disable-footer-add-when-busy | `busy=true` | Footer Add disabled |
| T8 | call-onadd-and-close | Footer Add with staged rows | `onAdd(stagedRows)` called with rows containing only `{name, email, phone, note}` (no internal id); internal state resets; `onClose()` called immediately |
| T9 | confirm-cancel-when-dirty | Cancel with staged rows or entry content | Discard-confirm `UnsavedChangesAlert` opens |
| T10 | confirm-cancel-when-dirty | Esc with staged rows or entry content | Discard-confirm `UnsavedChangesAlert` opens |
| T11 | confirm-cancel-when-dirty | Backdrop click with staged rows or entry content | No-op: backdrop click is inert (shared `Dialog`'s `disablePointerDismissal`); dialog stays open, no confirm opens |
| T12 | confirm-cancel-when-dirty | Cancel with empty table and empty entry | Closes immediately, no confirm |
| T13 | confirm-cancel-when-dirty | `busy=true`, Cancel activated with a dirty state | Discard-confirm `UnsavedChangesAlert` opens; `busy` does not disable Cancel |
| T14 | tab-order | Tab from Note | Focus lands on the Add button |
| T15 | confirm-cancel-when-dirty | Add rows, discard via `UnsavedChangesAlert`, then reopen (`open=true` again) | Staged table and entry fields are empty (state was reset on close) |

| T16 | add-row-on-enter-or-button | Enter only an email (name and phone blank), press Enter | Row appended to staged table; entry cleared |
| T17 | add-row-on-enter-or-button | Enter only a phone (name and email blank), press Enter | Row appended to staged table; entry cleared |
## Edge Cases

- A fully blank or note-only entry: see **ignore-blank-entry**.
- Footer Add is disabled at 0 staged rows; an empty staged table shows the
  `DataTable` empty label.
- `busy`: see **disable-footer-add-when-busy** and **confirm-cancel-when-dirty**; Cancel/Esc remain enabled while busy.
- Cancel, Esc and backdrop click, dirty or clean: see **confirm-cancel-when-dirty**.
- State resets on close (staged rows, selection, and entry fields), so
  reopening starts with an empty entry row and table.

## Platform Notes

- **SwiftUI**: Start from a modal presentation using `.sheet()` or an overlay container. Compose with a List or LazyVStack for staged rows, TextFields for input, and Buttons for actions. Differs: SwiftUI state binding and @State management patterns; TextField validation and keyboard handling; native modal dismissal semantics with `.interactiveDismissDisabled()` when dirty.
- **Compose**: Start from a Dialog composable with a LazyColumn for the user list, TextField composables for input fields, and Row/Column for layout. Differs: Compose's state hoisting pattern; Material Design 3 theming and elevation; TextField focus and keyboard handling via Compose's Focus API; back-button handling via `BackHandler`.
- **React/Web**: Composes Dialog*, DataTable, Input, Field, Button, and UnsavedChangesAlert components. Uses Tailwind for layout and spacing; focus management via useRef and requestAnimationFrame for post-render refocus on entry Name field.
- **AppKit / UIKit**: On iOS, use a sheet presentation controller with UITableViewController for staged rows and UITextFields for input. On macOS, use a sheet or window-modal presentation with `NSTableView` for staged rows and `NSTextField` for input. Differs: UIControl delegate patterns for input handling; platform keyboard lifecycle management; safe area insets and view controller transitions; UITableView cell reuse patterns on iOS vs. `NSTableViewDataSource` on macOS.
- **WinUI 3**: Use `ContentDialog` with a `ListView` for staged rows (the Community Toolkit's `DataGrid` control is not built into WinUI 3) and `TextBox` controls for input fields. Layout with `StackPanel`; use `Button` controls with `Command` bindings. Differs: XAML markup for UI definition; `ItemsSource` binding for the list; `TextBox` `TextChanged` events vs. React `onChange`; `ContentDialog` command patterns. WinUI 3 allows only one `ContentDialog` open at a time, so opening the discard-confirm on top of the main dialog throws; show the confirm as an in-dialog overlay or `Flyout` inside the main dialog, or hide the main dialog, show the confirm, then re-show it.

## API

`@adh-sdk/ui/blocks/add-users-modal`:

```ts
interface DraftUser { name: string; email: string; phone: string; note: string }
interface AddUsersModalProps {
  open: boolean
  onAdd: (users: DraftUser[]) => void
  onClose: () => void
  busy?: boolean
  title?: string        // default "Add users"
}
export function AddUsersModal(props: AddUsersModalProps): React.ReactElement
```

## Accessibility

`Dialog` modal semantics with focus trap and restore; entry inputs are
labeled via `Field`. Tab order is the one in **tab-order**. Esc closes
the dialog (subject to the discard-confirm rule) but is not itself a tab
stop. Enter-to-add keeps focus flowing back to Name for fast repeated entry.
The empty staged table displays the `DataTable` empty label.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/blocks/add-users-modal.tsx` | confirmed (1.1.2) |

## Design Decisions

- **Decision**: A row needs at least a name, email, or phone to be added; an
  admin note alone does not cause a row to be appended, so a note-only entry
  is a no-op for row-adding — but the note is not cleared, and it does count
  as dirty for `confirm-cancel-when-dirty`.
  **Rationale**: Avoids staging rows with no usable identity or contact
  information, while still treating a typed note as work the user could lose.
  **Approved**: pending
- **Decision**: Enter-to-add refocuses Name.
  **Rationale**: Enables fast repeated keyboard entry.
  **Approved**: pending
- **Decision**: Explicit DOM tab order ends on Add after Note; the flexible
  spacer between them is layout only and does not itself produce the order.
  **Rationale**: Predictable keyboard flow to the primary entry action.
  **Approved**: pending
- **Decision**: Cancel confirms only when dirty.
  **Rationale**: Avoids nagging the user when there is nothing to lose.
  **Approved**: pending
- **Decision**: `busy` disables the footer Add button only; does not block
  Esc or Cancel. A backdrop click is always inert, independent of `busy`,
  because the shared `Dialog` sets `disablePointerDismissal` (dismissal only
  via an explicit button, per the family's dialog-dismissal policy).
  **Rationale**: Prevents accidental duplicate submissions while allowing
  users to abandon unsaved work via Esc/Cancel if needed.
  **Approved**: pending
- **Decision**: The AddUsersModal validates only presence (name/email/phone
  non-blank), not email or phone format; format validation is the caller's
  responsibility, before or after `onAdd` is invoked.
  **Rationale**: The component stages contact rows for the caller to submit;
  format rules typically depend on the caller's backend and are out of scope
  for the staging UI.
  **Approved**: pending
- **Decision**: Each staged row carries an internally generated id
  (`` `${Date.now()}-${index}` ``, where `index` is the length of the staged array at insert time) used only for `DataTable` selection
  identity; the id is stripped before rows are passed to `onAdd`, so the
  public `DraftUser` shape has no id field.
  **Rationale**: Two staged rows can have identical name/email/phone/note
  values, so a stable per-row key is needed for selection even though the
  caller-facing type doesn't need one.
  **Approved**: pending

## Compliance

| Check | Status | Category |
|---|---|---|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Passed statuses rest on the source's explicit `aria-label`s on every input and
button, `Dialog` focus-trap/restore plus the explicit Enter-key and tab-order
handling, the minimal name/email/phone/note field set, and an accent
theme token for the title (no raw hex). Partial statuses reflect that ARIA roles are
delegated to the `Dialog`/`Field` primitives (not shown in this file), that
React's default output escaping runs without any explicit email/phone format
validation, and that button/column-header/empty-label strings are hardcoded
except for the overridable `title` prop. Best-practices statuses reflect that
`addRow`/`requestCancel`/`commit` embed the draft-row state machine directly
in the component rather than a separated hook (should-separate-ui-logic-and-data:
partial), and that `addUsersModal.test.tsx` exercises entry, cancel-discard,
and the nested-dialog contract with real assertions (must-unit-test-business-logic:
passed).

## Change History

| Version | Date | Author | Summary |
|---|---|---|---|
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.2 | 2026-11-14 | Mike Fullerton | Stated that callers must keep their own rows to retry after onAdd, trimmed repeated rules in Edge Cases and Accessibility to references, moved API and Accessibility before Design Decisions, renamed the Domain column to rdid, added a WinUI 3 single-ContentDialog workaround, added email-only, phone-only and payload-shape vectors, and defined the staged-row index. |
| 1.1.1 | 2026-09-25 | Mike Fullerton | Backdrop is inert per disablePointerDismissal (not a confirm trigger); note-only entry counts as dirty but isn't discarded; moved API/Accessibility after Compliance for template order. Added best-practices compliance rows (separation-of-concerns: partial, unit-test-coverage: passed). |
| 1.1.0 | 2026-09-22 | Mike Fullerton | Lint pass: rename requirements to subject-only kebab-case everywhere they're cited; state that footer Add calls `onAdd` then `onClose()` immediately regardless of `busy`; define the blank-entry rule inline and cover note-only entries; add a design decision scoping format validation to the caller; align all `AlertModal` mentions to the source's `UnsavedChangesAlert`; fix tab-order wording and drop the unverified row-removal claim; document the internal staged-row id; add test vectors for Esc/backdrop, state reset on reopen, the entry Add button, and Cancel while busy; reword the busy/dismiss edge case; correct SwiftUI/Compose/WinUI 3/AppKit Platform Notes APIs; approve all Design Decisions with pending status; rebuild Compliance with real catalog checks; fix 1.0.1 row author. |
| 1.0.1 | 2026-09-22 | Mike Fullerton | Restructure Platform Notes with all five platform guidance bullets; correct `busy` behavior to match source; update domain URIs from agenticdeveloperhub to agenticdevelopercookbook; refine requirements for source fidelity. |
| 1.0.0 | 2026-06-26 | Mike Fullerton | Initial conversion from legacy UI spec. |
