---
id: ac2df2de-29a8-4dc3-84db-68ac1e3da1e1
title: "TypedConfirmDialog"
type: recipe
version: 1.0.2
status: review
language: en
created: 2026-12-03
modified: 2027-01-01
author: mfullerton
copyright: 2026 mfullerton
license: MIT
summary: "A destructive confirm dialog whose button arms only when the reader types the record's exact identifier; it locks while the action runs and shows a failure inside itself."
platforms:
  - typescript
  - web
tags:
  - dialog
  - deletion
  - confirmation
ingredients:
  - 972be0d0-a9f5-45cd-a23b-c8329410b3d1
  - f3c25236-d72f-4a7b-839a-b7f335b3acd0
  - 0f5b7167-b375-4f44-977b-566f720a453d
  - c5703986-6d14-4341-8719-b89e44f2ab80
  - c9e70ad4-89c9-4c44-a2d6-a64da32a64af
depends-on: []
related:
  - 96bc198e-c726-476a-bc4a-ddc1d5c0c2f8
  - 3dadb531-590c-421d-910b-7b1363b54a6d
  - 0d85c3a1-c754-4d8b-8aab-6565dfee6100
references: []
approved-by: ""
approved-date: ""
---

# TypedConfirmDialog

## Overview

The type-to-confirm step of a destructive action. A modal asks the reader to
type the record's exact identifier (a slug, a name) before its destructive
button arms, so a delete cannot happen by a stray click or a held Enter. The
caller supplies the title, the description, the value to type, every label,
and the action; the dialog owns the typing, the armed rule, the busy lock, the
failure line and the reset.

It was extracted from the confirm step that
[adhsdk.recipe.adh.hub.admin.delete-entity-section](cookbook:96bc198e-c726-476a-bc4a-ddc1d5c0c2f8)
renders, so a feature can ask the same question without that section's
disclosure. Its first caller outside the hub is the Danger zone of the Sites
settings dialog
([adhsdk.recipe.ui.blocks.settings-dialog](cookbook:3dadb531-590c-421d-910b-7b1363b54a6d)),
where Delete confirms on its own and acts at once. It differs from
[adhsdk.ingredient.ui.blocks.category-delete-dialog](cookbook:0d85c3a1-c754-4d8b-8aab-6565dfee6100)
in that the host there owns `busy` and `error`; here the dialog runs the action
itself and owns both.

## Ingredients

| Name | Ingredient | Role | Required | Configuration |
|------|------------|------|----------|---------------|
| Dialog | [adhsdk.ingredient.ui.components.overlays.dialog](cookbook:972be0d0-a9f5-45cd-a23b-c8329410b3d1) | The modal shell: title, description, body, footer, close affordance | Yes | `showClose` follows the busy state; `initialFocus` is the input |
| Button | [adhsdk.ingredient.ui.components.actions.button](cookbook:f3c25236-d72f-4a7b-839a-b7f335b3acd0) | Cancel (ghost, small) and the confirm action (destructive, small) | Yes | disabled rules in Integration Requirements |
| Input | [adhsdk.ingredient.ui.components.inputs.input](cookbook:0f5b7167-b375-4f44-977b-566f720a453d) | Where the reader types the identifier | Yes | focused by the dialog on open (never `autoFocus`), no autocomplete, no spellcheck, placeholder is the value to type |
| Label | [adhsdk.ingredient.ui.components.inputs.label](cookbook:c5703986-6d14-4341-8719-b89e44f2ab80) | The input's accessible name | Yes | visible or screen-reader-only |
| ErrorText | [adhsdk.ingredient.ui.components.inputs.error-text](cookbook:c9e70ad4-89c9-4c44-a2d6-a64da32a64af) | The failure line under the input | Yes | renders nothing for an empty or null message |

## Integration Requirements

- **modal-when-open**: The dialog MUST render as a modal when `open` is true and MUST render no dialog when `open` is false.
- **title-and-description**: The dialog MUST show the caller's `title` as the dialog title and the caller's `description` as its description.
- **input-labelled**: The input MUST carry the caller's `inputLabel` as its accessible name, associated to the input.
- **label-visibility**: The label MUST be drawn above the input in small muted text when `showLabel` is true, and MUST be read only by assistive technology when `showLabel` is false (the default).
- **input-hint**: The input MUST show `confirmValue` as its placeholder.
- **input-starts-focused**: The input MUST take focus when the dialog opens, through the dialog's own initial focus and never the input's `autoFocus`: an input that focuses itself does so before the dialog notes what had focus, and closing then returns focus to nothing.
- **input-suppresses-assist**: The input MUST turn off autocomplete and spellcheck.
- **starts-empty**: The input MUST be empty each time the dialog opens, and the failure line MUST be absent.
- **arm-on-exact-match**: The confirm button MUST be enabled only when the typed text equals `confirmValue` exactly, character for character.
- **match-is-case-sensitive**: The match MUST be case-sensitive; `Abc` does not arm `abc`.
- **match-is-untrimmed**: The match MUST NOT trim; a leading or trailing space in the typed text disarms the button.
- **empty-value-never-arms**: When `confirmValue` is the empty string, the confirm button MUST stay disabled, even though the empty input equals it.
- **confirm-label**: The confirm button MUST read `confirmLabel` while idle and `busyLabel` while the action runs.
- **confirm-style**: The confirm button MUST use the destructive style.
- **cancel-label**: NEEDS REVIEW: Not implemented in source. The Cancel text is fixed English "Cancel" with no prop to override it, unlike every other label; whether callers need a localized or reworded Cancel would settle it.
- **confirm-runs-action**: Activating an armed confirm button MUST call `onConfirm` once, and an unarmed one MUST NOT call it.
- **enter-does-not-confirm**: Pressing Enter in the input MUST NOT run `onConfirm`; only the confirm button runs it.
- **busy-lock-buttons**: While `onConfirm` runs, the confirm button and the Cancel button MUST both be disabled.
- **busy-lock-dismiss**: While `onConfirm` runs, the close (×) affordance MUST be hidden and `onClose` MUST NOT be called by Cancel, ×, or Escape.
- **busy-announcement**: NEEDS REVIEW: Not implemented in source. The confirm button's text changes to `busyLabel` but no live region announces that the action has started; a screen-reader pass over the running state would settle it.
- **close-on-success**: When `onConfirm` resolves, the dialog MUST call `onClose` exactly once.
- **failure-stays-open**: When `onConfirm` throws, the dialog MUST stay open, MUST NOT call `onClose`, and MUST show the failure message under the input.
- **failure-message-source**: The failure message MUST be the thrown error's `message` when the thrown value is an `Error`, and MUST be `failureMessage` for any other thrown value.
- **failure-marks-input**: While a failure message is shown, the input MUST be marked invalid.
- **failure-is-retryable**: After a failure the busy lock MUST release, so the reader can retry or cancel; the typed text MUST be kept.
- **failure-clears-on-retry**: Starting the next confirm MUST clear the previous failure message before the action runs.
- **close-paths**: When not busy, Cancel, the × affordance and Escape MUST each call `onClose`.
- **backdrop-does-not-dismiss**: A click outside the dialog MUST NOT call `onClose`.
- **final-focus**: When the dialog closes, focus MUST move to the caller's `finalFocus` when it passes one, and otherwise return to the element that had focus when the dialog opened. A caller that opens it from another dialog, whose controls are gone by then, MUST pass `finalFocus`.
- **reset-on-close**: When `open` becomes false, the typed text, the busy state and the failure message MUST all reset.
- **contrast**: NEEDS REVIEW: Not implemented in source. The failure line uses the theme's red text token and the shown label its muted text token, and the source cannot say whether either meets 4.5:1 against the dialog surface; the contrast of those tokens in both themes would settle it.
- **target-size**: NEEDS REVIEW: Not implemented in source. Both buttons use the small size and the source sets no minimum hit area; the rendered size of the small button against the platform minimum (44 by 44 points on Apple, 48 by 48 dp on Android) would settle it.

## Layout

```
+--------------------------------------------+
| <title>                                [x] |
| <description>                              |
|                                            |
| <label, when showLabel>                    |
| [ <typed text or placeholder = value>    ] |
| <failure message, when there is one>       |
|                                            |
|                         [Cancel] [<confirm>] |
+--------------------------------------------+
```

- **Header**: the title above the description, from the shared dialog header.
- **Body**: one column, 8 px between the label, the input and the failure line (`gap-2`).
- **Footer**: Cancel (ghost) then the confirm button (destructive) at the right, from the shared dialog footer.
- **Close affordance**: the × at the top right, present only while the action is not running.
- **Size**: the shared dialog's own size; this component sets none.

Not applicable: the component has no responsive variant of its own; it does not use the dialog's phone-sheet option, so a small window gets the floating dialog.

## Shared State

| State | Source | Consumer | Direction | Mechanism |
|-------|--------|----------|-----------|-----------|
| typed text | the input | the armed rule | one-way | local state, reset when `open` becomes false |
| busy | `onConfirm` running | both buttons, the close affordance, the confirm label | one-way | local state, set around the awaited action |
| failure message | the thrown value | the failure line, the input's invalid mark | one-way | local state, cleared at the next confirm and on close |
| `open` | the caller | the dialog | one-way | controlled prop; the dialog never opens or closes itself |

## Integration Test Vectors

The unit test is `packages/web/packages/ui/src/__tests__/typedConfirmDialog.test.tsx`, which asserts tcd-002, tcd-004, tcd-010 and tcd-014. `packages/web/packages/adh-ui/src/__tests__/deleteEntitySection.test.tsx` drives the dialog through DeleteEntitySection and asserts tcd-003 and tcd-005 (T5), tcd-006 (T7), tcd-007 (T6), tcd-008 (T17), tcd-009 (T8), tcd-011 (T16) and tcd-021 (T20). The browser spec `packages/web/packages/ui/e2e/dialog-blocks.spec.ts` asserts tcd-005, tcd-007 (its log reads "deleted closed"), tcd-008, the Escape half of tcd-009, and tcd-022. The other vectors (tcd-001, tcd-012, tcd-013 and tcd-015 to tcd-020) are derived from the code paths, not from a named test.

| ID | Requirements | Input | Expected |
|----|-------------|-------|----------|
| tcd-001 | modal-when-open, title-and-description | `open={true}`, title "Permanently delete Foo?" | a modal shows that title and the description |
| tcd-002 | arm-on-exact-match | `confirmValue="narratives-run"`, type `narratives-run` | the confirm button is enabled |
| tcd-003 | arm-on-exact-match | `confirmValue="narratives-run"`, type `narratives-ru` | the confirm button is disabled |
| tcd-004 | match-is-case-sensitive | `confirmValue="abc"`, type `ABC` | the confirm button is disabled |
| tcd-005 | match-is-untrimmed | `confirmValue="abc"`, type `abc ` (trailing space) | the confirm button is disabled |
| tcd-006 | empty-value-never-arms | `confirmValue=""`, nothing typed | the confirm button is disabled |
| tcd-007 | confirm-runs-action, close-on-success | armed; press the confirm button; `onConfirm` resolves | `onConfirm` is called once, then `onClose` is called once |
| tcd-008 | busy-lock-buttons, confirm-label | armed; press confirm; `onConfirm` still pending | the confirm button reads `busyLabel` and is disabled; Cancel is disabled |
| tcd-009 | busy-lock-dismiss | `onConfirm` pending; press Escape | `onClose` is not called; the × is not shown |
| tcd-010 | failure-stays-open, failure-message-source | `onConfirm` rejects with `new Error("Site is locked")` | the dialog stays open; "Site is locked" shows under the input; `onClose` is not called |
| tcd-011 | failure-message-source | `onConfirm` rejects with the string `"boom"` and `failureMessage="Failed to delete the site."` | "Failed to delete the site." shows under the input |
| tcd-012 | failure-is-retryable, failure-marks-input | after tcd-010 | the input is marked invalid, still holds the typed text, and the confirm button is enabled again |
| tcd-013 | failure-clears-on-retry | after tcd-010, press confirm again with `onConfirm` pending | the failure line is gone while the action runs |
| tcd-014 | reset-on-close | type `abc`, then the caller sets `open={false}` and back to `true` | the input is empty and no failure line shows |
| tcd-015 | close-paths | idle; press Cancel, then separately × and Escape | each calls `onClose` once |
| tcd-016 | backdrop-does-not-dismiss | idle; click outside the dialog | `onClose` is not called |
| tcd-017 | enter-does-not-confirm | armed; press Enter in the input | `onConfirm` is not called |
| tcd-018 | label-visibility, input-labelled | `showLabel={false}`, then `true` | the input has `inputLabel` as its accessible name in both; the label is visible only in the second |
| tcd-019 | input-hint, input-starts-focused, input-suppresses-assist | open the dialog | the placeholder equals `confirmValue`; the input has focus; autocomplete and spellcheck are off |
| tcd-020 | confirm-style, cancel-label | open the dialog | the confirm button has the destructive style; the other button reads "Cancel" |
| tcd-021 | final-focus | open it from a button that hands it a `finalFocus` ref to another control; press Cancel | focus lands on the `finalFocus` control (`packages/web/packages/adh-ui/src/__tests__/deleteEntitySection.test.tsx`) |
| tcd-022 | final-focus, input-starts-focused | in a browser, open it from a button with no `finalFocus`; press Escape; open it again, type the value and confirm | the input has focus while it is open; after each close, focus is back on the button (`packages/web/packages/ui/e2e/dialog-blocks.spec.ts`, at 375, 768 and 1440 px) |

SHOULD requirements: the recipe has none, so none is left without a vector. The four open questions (`cancel-label`, `busy-announcement`, `contrast`, `target-size`) have no vector beyond tcd-020 for the Cancel text, because the source defines no behavior to assert.

## Edge Cases

- **Null and empty input**: `confirmValue` of `""` MUST keep the button disabled (vector tcd-006); an empty `title`, `description` or label renders an empty element and has no other effect.
- **Boundary values**: typed text one character short of, or one character beyond, `confirmValue` MUST NOT arm the button (vector tcd-003); the match has no length limit of its own.
- **Whitespace and case**: a space at either end or a different case MUST NOT arm the button (vectors tcd-004, tcd-005).
- **Error with an empty message**: when `onConfirm` throws an `Error` whose `message` is `""`, the failure line renders nothing, because the error line treats an empty message as no error; the dialog still stays open and unlocked. This is source behavior the recipe records, not a requirement to hide the failure.
- **Value changes while open**: if the caller changes `confirmValue` while the dialog is open, the armed rule re-evaluates against the new value at once; the typed text is not cleared.
- **Double activation**: a second press during the run MUST NOT call `onConfirm` again, because the button is disabled and the confirm handler returns unless the button is armed (vector tcd-008).
- **Caller closes while the action runs**: if the caller sets `open` to false mid-action, the typed text, busy state and failure message reset at once, but the pending `onConfirm` is not cancelled; when it resolves the dialog still calls `onClose`, and when it throws it sets a failure message that stays hidden until the next opening resets it. A caller MUST NOT rely on closing the dialog to cancel the action.
- **Failure then typing**: editing the input after a failure does not clear the failure line; it clears only at the next confirm or on close.
- **Concurrent access**: not applicable beyond double activation; the component's state is local to one mounted instance and updated from one UI thread.
- **Offline or disconnected state**: not applicable to the component itself; connectivity is the action's concern, and a network failure reaches the dialog as a thrown value handled by `failure-message-source`.

## Platform Notes

- **React/Web**: `packages/web/packages/ui/src/blocks/typed-confirm-dialog.tsx`, exported from the blocks index and imported as `@adh-sdk/ui/blocks/typed-confirm-dialog`. A client component (it begins with the `"use client"` directive). It composes the shared `Dialog`, `Button`, `Input`, `Label` and `ErrorText`. Escape and the × reach `onClose` through the dialog's open-change callback, which the component filters while busy; the shared `Dialog` sets `disablePointerDismissal`, which is what keeps a backdrop click from dismissing it. The label's association uses a generated id. Its failure line is a `p` with `role="alert"` placed outside the dialog description, so it is announced when it appears. WCAG 2.1 AA applies to the web build; see [WCAG 2.1](https://www.w3.org/TR/WCAG21/).
- **SwiftUI**: Present a `.sheet` (not `.alert`, which cannot swap its button for a busy label or show an inline failure line) with a `TextField`, a `Button(role: .destructive)` and a Cancel `Button(role: .cancel)`. Hold the typed text, a busy flag and an optional error string in `@State`; arm the button with `.disabled(!(value.isEmpty == false && typed == value && !busy))`, using the exact string comparison (Swift `==` on `String` compares canonical equivalence, so decide whether to compare `unicodeScalars` to stay character-exact). Block dismissal with `.interactiveDismissDisabled(busy)`. Use `.autocorrectionDisabled()` and `.textInputAutocapitalization(.never)`, and `.focused` set on appear for autofocus. Follow the [Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/) for sheet and destructive-button conventions.
- **Compose**: A Material `AlertDialog` with a `confirmButton` in the error color and a `dismissButton`, an `OutlinedTextField` with `isError = error != null` and `supportingText` for the failure line. Keep typed, busy and error in `rememberSaveable`/`remember` state keyed to `open`, and reset them in a `LaunchedEffect` when the dialog leaves composition. Pass `DialogProperties(dismissOnBackPress = !busy, dismissOnClickOutside = false)` to mirror the busy lock and the backdrop rule, and request focus on the field with a `FocusRequester`. Material 3 sets a 48 by 48 dp touch target ([Material Design 3](https://m3.material.io/)).
- **AppKit / UIKit**: On macOS an `NSAlert` with an accessory `NSTextField` can hold the field, but it cannot disable its default button while busy or hide the close, so use a sheet panel (`beginSheet`) with a destructive-styled `NSButton` whose `isEnabled` follows `controlTextDidChange`, and keep the sheet from ending while busy. On iOS use a `UIAlertController` with a text field and an action whose `isEnabled` is toggled from the field's `UITextField.textDidChangeNotification`, or a custom modal when the busy label or an inline failure line is needed. Set `isAutomaticTextCompletionEnabled`/`autocorrectionType = .no` and `isContinuousSpellCheckingEnabled = false` for the input.
- **WinUI 3**: Implement as a `ContentDialog` with `Title`, a `Content` of a `StackPanel` holding the description `TextBlock`, a `TextBox` and an error `TextBlock`, `PrimaryButtonText` set to the confirm label with the destructive look (a `Style` based on `AccentButtonStyle` with the `SystemFillColorCriticalBrush` background) and `CloseButtonText` "Cancel". Keep the primary button disabled by setting `IsPrimaryButtonEnabled` from the `TextBox.TextChanged` handler: `confirmValue.Length > 0 && textBox.Text == confirmValue && !busy`, using ordinal comparison (`StringComparison.Ordinal`) for the exact, case-sensitive match. Run the action in the `PrimaryButtonClick` handler, taking a `ContentDialogButtonClickDeferral` and setting `args.Cancel = true` so the dialog stays open on a failure; show the error in the `TextBlock` and set `TextBox`'s validation state through the `ErrorTemplate` or a `VisualStateManager` state. While busy, set both `IsPrimaryButtonEnabled` and `IsSecondaryButtonEnabled` to false and swap `PrimaryButtonText` to the busy label. `ContentDialog.Closing` fires with `ContentDialogResult.None` for Escape and for light dismiss alike; set `args.Cancel = true` whenever busy. Light-dismiss is not offered by `ContentDialog`, which matches the backdrop rule. Focus the `TextBox` in the `Opened` event. Follow [Fluent 2](https://fluent2.microsoft.design/) for the critical-action color.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/blocks/typed-confirm-dialog.tsx` | confirmed (1.0.0) |

## Design Decisions

- **Decision**: The match is exact, case-sensitive and untrimmed, and an empty `confirmValue` never arms the button.
  **Rationale**: The point of typing the identifier is that the reader read it; a loose match (case-insensitive, trimmed) lets a near-miss delete the wrong record. An empty value would otherwise equal the empty input and arm the button with nothing typed, so the source guards it explicitly.
  **Approved**: pending
- **Decision**: The dialog runs `onConfirm` itself and owns `busy` and the failure line, where the category delete dialog leaves both to the host.
  **Rationale**: Every caller wants the same lock and the same in-dialog failure, so the dialog holds them once. A caller that must drive busy and error from outside needs a different component.
  **Approved**: pending
- **Decision**: While the action runs nothing can dismiss the dialog: both buttons disable, the × is hidden, and Escape is ignored.
  **Rationale**: A delete that has started cannot be abandoned from the UI, and closing would hide the outcome; the failure appears inside the dialog so it cannot be missed.
  **Approved**: pending
- **Decision**: A thrown value that is not an `Error` shows the caller's `failureMessage`; an `Error` shows its own message, even when empty.
  **Rationale**: The caller knows the right words for an unknown failure; an `Error` message is usually the more specific reason. The empty-message case falls out of the error line's truthy guard and is recorded as a quirk, not endorsed.
  **Approved**: pending
- **Decision**: The failure line is a `p` placed in the body, not inside the dialog description.
  **Rationale**: The shared description is itself a paragraph, so a second paragraph would be moved out of it by the browser; the body placement keeps the alert role on the line that appears.
  **Approved**: pending
- **Decision**: Enter in the input does not confirm.
  **Rationale**: The input is not inside a form, so Enter does nothing; for a destructive action the deliberate click on the confirm button is the only way to run it.
  **Approved**: pending
- **Decision**: Cancel's text is fixed English, unlike the confirm and busy labels, which the caller passes.
  **Rationale**: The source gives no reason; it is recorded as the open question on `cancel-label` rather than defended.
  **Approved**: pending

## Compliance

| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-size-targets-for-accurate-input ([adc.guideline.implementing.ui.touch-click-targets](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/73b254b4-c611-434a-a9f4-67c8a7155576)) | partial | accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | internationalization |
| must-default-to-the-safest-option ([adc.principle.explicit-over-implicit](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/e114c41c-d203-454c-bc7c-cc128f6ebadd)) | passed | user-safety |

Statuses rest on `typed-confirm-dialog.tsx`. should-separate-ui-logic-and-data is passed because the component owns only the typing, armed rule, busy lock and failure line, takes every string and the action from the caller, and composes the shared dialog, button, input, label and error components. must-unit-test-business-logic is partial: its unit test, `packages/web/packages/ui/src/__tests__/typedConfirmDialog.test.tsx`, asserts the exact-match rule (tcd-002, tcd-004), a failure kept inside the dialog (tcd-010) and the reset on reopening (tcd-014); `packages/web/packages/adh-ui/src/__tests__/deleteEntitySection.test.tsx` asserts the near misses (tcd-003, tcd-005), the empty value (tcd-006), the confirm and close (tcd-007), the busy lock (tcd-008, tcd-009), the fallback failure message (tcd-011) and `finalFocus` (tcd-021); the browser spec `packages/web/packages/ui/e2e/dialog-blocks.spec.ts` asserts the trailing-space miss (tcd-005), the confirm and close (tcd-007), the busy lock (tcd-008, tcd-009) and focus (tcd-022); the other vectors (tcd-001, tcd-012, tcd-013, tcd-015 to tcd-020) are derived from the code, not from an assertion. must-support-keyboard-and-switch-control and must-trap-focus-in-modals are passed because the controls are the shared native button and input, the input takes focus on open, and Escape and the × close the dialog through the shared dialog's keyboard handling. must-fully-support-screen-readers is partial because the input is labelled and the failure line has the alert role, but no live region announces the running state (the open question on `busy-announcement`). must-meet-wcag-aa-contrast and must-size-targets-for-accurate-input are partial because the source relies on theme tokens and the small button size and cannot show their values (the open questions on `contrast` and `target-size`). must-make-user-facing-strings-localizable is partial because every label is a prop except "Cancel" (the open question on `cancel-label`). must-default-to-the-safest-option is passed because the button starts disabled, an empty `confirmValue` never arms it, and the show-label option defaults to off without affecting the match.

## Change History

| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.0.2 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.0.1 | 2026-12-04 | Mike Fullerton | The compliance note and the test vectors name the unit test, typedConfirmDialog.test.tsx, and the other tests that assert vectors; unit-test-coverage is partial, not failed |
| 1.0.0 | 2026-12-03 | Mike Fullerton | Initial version, written from typed-confirm-dialog.tsx |
