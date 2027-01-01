---
title: "MultiStepDialog"
type: recipe
status: draft
summary: "A create or setup dialog split into steps: one size across every step, one footer with Back at the left and Cancel then the step's action at the right, and only the steps that apply listed."
platforms:
  - typescript
  - web
tags:
  - modal
  - dialog
  - wizard
  - create
ingredients:
  - 550f00f7-bfb2-415e-9b15-bd5dce015500
  - 9e36a0ef-67ef-485d-8ace-68886add841c
depends-on: []
related:
  - 9f87b4cd-f3a0-482b-830d-c1482ed51bbe
  - 0bba1f5b-bc8d-4f76-b1c9-329b627f7ee8
references: []
approved-by: ""
approved-date: ""
id: fe16d4e0-8d92-4c13-a273-2abadb1707c2
version: 1.2.1
language: en
created: 2026-12-03
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
---

# MultiStepDialog

## Overview

The rule for a dialog that takes the reader through steps, such as a "New
site" wizard. It sits beside
[adhsdk.ingredient.ui.blocks.create-resource-dialog](cookbook:9f87b4cd-f3a0-482b-830d-c1482ed51bbe):
a create that fits one form uses that dialog; a create that needs choices
made in order (a template, then its layout, then the details) uses this one.
Both are modals over the stack, and both obey the stack's create-in-modal
rule
([adhsdk.recipe.ui.blocks.hierarchical-topic-detail](cookbook:0bba1f5b-bc8d-4f76-b1c9-329b627f7ee8)):
the stack does not move while the dialog is open, and a create ends by
selecting the new record.

The dialog keeps one size and one footer across every step, so the buttons
never move under the reader's pointer, and it lists only the steps that
apply to the choices made so far.

## Ingredients

| Name | rdid | Role | Required | Configuration |
|---|---|---|---|---|
| AlertAndDialog | [adhsdk.recipe.alert-and-dialog](cookbook:550f00f7-bfb2-415e-9b15-bd5dce015500) | The modal `Dialog` shell | yes | modal semantics; fixed size (Layout) |
| UnsavedChangesAlert | [adhsdk.ingredient.ui.components.overlays.unsaved-changes-alert](cookbook:9e36a0ef-67ef-485d-8ace-68886add841c) | The Discard / Stay confirm when closing part-way | yes | Discard / Stay, Stay focused |

Composed shared primitives without their own recipes: `Button` (footer) and
the theme's step-list style.

## Integration Requirements

- **one-size-every-step**: The dialog MUST keep one size across all its steps, 960 by 736 CSS pixels for a hub wizard, capped to the window, unless the host opts into the larger size (size-option). It MUST NOT grow or shrink between steps; a tall step scrolls inside the body.
- **size-option**: The dialog MUST take an optional `size`: `fixed` (the default, 960 by 736) or `large` (1280 by 864, capped to the window less a small margin), for a dialog with a step that lays out several columns. A dialog that passes no size, or `fixed`, MUST draw exactly the default size, and only the New site wizard opts into `large`; the size is still one size across every step. Pinned by `multiStepDialog.test.tsx` ("keeps the default size class exactly as it was", "draws a dialog that passes no size at the default size", "draws size=\"fixed\" the same as no size", "draws size=\"large\" at the larger size, and not the default one", "is opted into by the New site wizard alone: every other MultiStepDialog passes no size").
- **one-footer**: Every step MUST use one footer layout: Back at the left; Cancel then the step's action at the right. The action reads "Next" on every step but the last, and names the result on the last ("Create site"). Back MUST NOT show on the first step; the place it would take stays empty, so Cancel and the action do not move.
- **list-only-steps-that-apply**: The dialog MUST show its steps in order (a step list or step indicator), and a step that does not apply to the choices made so far MUST NOT be listed or visited. Example: choosing a template that fixes the layout removes the Arrange step.
- **back-keeps-choices**: Back MUST return to the previous listed step with every choice made so far intact. A choice that removes or restores a later step MUST update the list at once.
- **action-disabled-until-valid**: A step's action MUST be disabled until the step holds what it needs, and its fields MUST say what is missing.
- **create-error-above-footer**: A failed create MUST keep the dialog open on its last step with every choice intact, and MUST show the error in one place, above the footer. The action MUST read its in-progress form ("Creating…") while the create runs, the step's fields MUST be locked then, so what is created is what is on screen, and the dialog MUST NOT be dismissible then.
- **done-step**: A wizard MAY end with a Done step after the create succeeds. Its footer offers Close and an action that opens the new record ("Open site"), which selects it in the stack. Back and Cancel MUST NOT show on it, and closing it MUST NOT raise the guard.
- **guard-part-way**: Closing the dialog part-way (Cancel, Escape, the backdrop, Back in the browser) after the reader has typed or chosen anything MUST raise the shared alert with Discard and Stay, and Stay focused. Before any input it closes at once.
- **create-in-modal**: The stack MUST NOT move while the dialog is open; on success the owning list MUST select the new record, as create-in-modal requires.

## Layout

```
+------------------------------------------------------------------+
| New site                                                   [?]   |
| 1 Template  >  2 Arrange  >  3 Details                           |
+------------------------------------------------------------------+
|                                                                  |
|  <the step>                                                      |
|                                                                  |
+------------------------------------------------------------------+
| <create error, when there is one>                                |
| [Back]                                      [Cancel]  [Next]     |
+------------------------------------------------------------------+
```

- **Size**: one size for every step; 960 x 736 for a hub wizard, or 1280 x 864
  when the host passes `size="large"`, capped to the window.
- **Header**: the title, the help control, and the listed steps with the
  current one marked.
- **Footer**: the error line (when present) above the buttons; Back at the
  left; Cancel then the action at the right.

## Shared State

- **Choices**: one draft holding every step's input, kept across Back and
  Next and dropped when the dialog closes.
- **Steps**: the ordered list of steps that apply, derived from the choices.
- **Current step**: an index into that list.
- **Creating**: true while the create runs; disables the footer and dismissal.

## Integration Test Vectors

| ID | Requirements | Input | Expected |
|---|---|---|---|
| msd-001 | one-size-every-step | walk every step | the dialog's size never changes |
| msd-011 | size-option | draw the dialog with no size, with `fixed`, and with `large` | none and `fixed` draw the default 960 by 736 classes; `large` draws the 1280 by 864 classes and not the default ones; only the New site wizard passes `large` (multiStepDialog.test.tsx, "size (2.1.9, 2.1.10)") |
| msd-002 | one-footer | open the dialog; move to step 2; reach the last step | step 1 shows Cancel and Next at the right and nothing at the left; step 2 adds Back at the left; the last step's action reads "Create site"; Cancel and the action never move |
| msd-003 | list-only-steps-that-apply | choose a template that fixes the layout | the Arrange step disappears from the step list and Next skips it; choosing a template that leaves the layout open (in Sites, only Custom) restores it, and choosing another fixed one does not |
| msd-004 | back-keeps-choices | fill Details, go Back twice, then Next twice | every choice is still there |
| msd-005 | create-error-above-footer | the create fails | the dialog stays on the last step with its choices; the error shows above the footer |
| msd-006 | done-step, create-in-modal | the create succeeds; press Open site | the dialog closes and the new record is selected in the list |
| msd-007 | guard-part-way | type a name, press Cancel | "Discard unsaved changes?" opens with Stay focused |
| msd-008 | guard-part-way | open the dialog and press Cancel at once | it closes with no alert |
| msd-009 | create-error-above-footer | press Create site and try to type in the step while it runs | the action reads "Creating…", Back, Cancel and the action are disabled, and the fields take no input |
| msd-010 | one-footer, back-keeps-choices, done-step, guard-part-way | in a browser at 375, 768 and 1440 px: name, Next, Back, Next, Create site, then Open site; and separately type a name and press Escape | the dialog sits whole in the viewport with its action on top and in reach; Back keeps the name; while the create runs Back, Cancel and the action are disabled and Escape does nothing; Done has no Back or Cancel; Escape part-way raises the guard (ui e2e/dialog-blocks.spec.ts) |
## Edge Cases

- **A choice removes the current step's successor and the reader is past
  it**: Back from a later step goes to the nearest listed step before it.
- **A step's data loads**: the step shows its loading state in the body; the
  dialog size and footer stay as they are.
- **A small window**: capped to the window; the body scrolls.

## Platform Notes

- **React/Web**: `MultiStepDialog` in
  `packages/web/packages/ui/src/blocks/multi-step-dialog.tsx`, exported as
  `@adh-sdk/ui/blocks/multi-step-dialog`. Takes an optional `size` (`fixed`, the
  default, or `large`), chosen from `FIXED_DIALOG_SIZES` in `dialog-chrome.tsx`.
  Built on the shared `Dialog` with the
  size, header help control and footer error line from `dialog-chrome.tsx`
  and the shared `StepTrack`; the footer is one component shared by every step,
  and the Done step swaps Back and Cancel for Close. Escape, the close control
  and the backdrop route through the guard; nothing dismisses while `busy`.
  First host: `NewSiteWizard` in adh-sites.
- **SwiftUI**: A `.sheet` with a fixed frame and a single toolbar whose
  buttons change their titles, not their places.
- **Compose**: A `Dialog` holding one `Scaffold`-like column with a fixed
  footer row.
- **AppKit / UIKit**: A sheet with a fixed content size; the footer is one
  view reused across steps.
- **WinUI 3**: A `ContentDialog` with custom content; its built-in buttons
  serve as Cancel and the action, and Back is a button in the content's
  footer area at the left.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/blocks/multi-step-dialog.tsx` | confirmed (1.2.0) |

## Design Decisions

- **Decision**: A multi-step dialog is its own recipe beside
  CreateResourceDialog, not a mode of it.
  **Rationale**: CreateResourceDialog is one form with a guarded close; a
  wizard adds steps, step lists and Back. Keeping them apart keeps the single
  form simple and gives every wizard one rule to build to.
  **Approved**: pending
- **Decision**: One size and one footer for every step.
  **Rationale**: A dialog that resizes per step moved its buttons under the
  reader's pointer; one footer means Cancel and the action are always where
  they were.
  **Approved**: yes
- **Decision**: A step that does not apply is not listed.
  **Rationale**: A greyed or skipped step tells the reader about a choice
  they did not make; the list should be the path they will actually walk.
  **Approved**: yes

## Compliance
| Check | Status | Category |
|---|---|---|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

Measured against `MultiStepDialog` in `packages/web/packages/ui/src/blocks/multi-step-dialog.tsx`, with the shared header help, size and footer error from `dialog-chrome.tsx` and the step track from `step-track.tsx`. `should-separate-ui-logic-and-data` passes: the block owns the frame, the track, the one footer and the guard on closing part-way, while the steps, the choices and the create belong to the host. `must-unit-test-business-logic` is partial: the block has no test file of its own and is exercised through its first host's tests (`NewSiteWizard.test.tsx` and `AdhSitesFeature.new.test.tsx` in adh-sites, covering the track, Back, Next, the footer error, the busy create, Done's footer and the discard guard). `must-support-platform-theming` passes: every colour is an `apt-*` token class. `must-trap-focus-in-modals` passes: the dialog rides the shared `Dialog` primitive, the current step carries `aria-current="step"`, and the footer error is announced with `role="alert"`. `must-make-user-facing-strings-localizable` fails: "Back", "Cancel" and "Close" are English literals with no translation call.
## Change History

| Version | Date | Author | Summary |
|---|---|---|---|
| 1.2.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.2.0 | 2026-12-14 | Mike Fullerton | Optional size: fixed (default, unchanged) or large (1280 by 864), opted into by the New site wizard alone |
| 1.1.0 | 2026-12-03 | Mike Fullerton | First implementation: MultiStepDialog in @adh-sdk/ui/blocks; compliance measured against it |
| 1.0.0 | 2026-12-03 | Mike Fullerton | Initial recipe: the multi-step dialog rule beside CreateResourceDialog (one size, one footer, only the steps that apply). |
