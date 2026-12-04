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
version: 1.0.0
language: en
created: 2026-12-03
modified: 2026-12-03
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

- **one-size-every-step**: The dialog MUST keep one size across all its steps, 960 by 736 CSS pixels for a hub wizard, capped to the window. It MUST NOT grow or shrink between steps; a tall step scrolls inside the body.
- **one-footer**: Every step MUST use one footer layout: Back at the left; Cancel then the step's action at the right. The action reads "Next" on every step but the last, and names the result on the last ("Create site"). Back MUST NOT show on the first step; the place it would take stays empty, so Cancel and the action do not move.
- **list-only-steps-that-apply**: The dialog MUST show its steps in order (a step list or step indicator), and a step that does not apply to the choices made so far MUST NOT be listed or visited. Example: choosing a template that fixes the layout removes the Arrange step.
- **back-keeps-choices**: Back MUST return to the previous listed step with every choice made so far intact. A choice that removes or restores a later step MUST update the list at once.
- **action-disabled-until-valid**: A step's action MUST be disabled until the step holds what it needs, and its fields MUST say what is missing.
- **create-error-above-footer**: A failed create MUST keep the dialog open on its last step with every choice intact, and MUST show the error in one place, above the footer. The action MUST read its in-progress form ("Creating…") while the create runs, and the dialog MUST NOT be dismissible then.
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

- **Size**: one size for every step; 960 x 736 for a hub wizard, capped to
  the window.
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
| msd-002 | one-footer | open the dialog; move to step 2; reach the last step | step 1 shows Cancel and Next at the right and nothing at the left; step 2 adds Back at the left; the last step's action reads "Create site"; Cancel and the action never move |
| msd-003 | list-only-steps-that-apply | choose a template that fixes the layout | the Arrange step disappears from the step list and Next skips it; choosing a template that leaves the layout open (in Sites, only Custom) restores it, and choosing another fixed one does not |
| msd-004 | back-keeps-choices | fill Details, go Back twice, then Next twice | every choice is still there |
| msd-005 | create-error-above-footer | the create fails | the dialog stays on the last step with its choices; the error shows above the footer |
| msd-006 | done-step, create-in-modal | the create succeeds; press Open site | the dialog closes and the new record is selected in the list |
| msd-007 | guard-part-way | type a name, press Cancel | "Discard unsaved changes?" opens with Stay focused |
| msd-008 | guard-part-way | open the dialog and press Cancel at once | it closes with no alert |

## Edge Cases

- **A choice removes the current step's successor and the reader is past
  it**: Back from a later step goes to the nearest listed step before it.
- **A step's data loads**: the step shows its loading state in the body; the
  dialog size and footer stay as they are.
- **A small window**: capped to the window; the body scrolls.

## Platform Notes

- **React/Web**: Built on the shared `Dialog` with a fixed-size content box;
  the footer is one component shared by every step.
- **SwiftUI**: A `.sheet` with a fixed frame and a single toolbar whose
  buttons change their titles, not their places.
- **Compose**: A `Dialog` holding one `Scaffold`-like column with a fixed
  footer row.
- **AppKit / UIKit**: A sheet with a fixed content size; the footer is one
  view reused across steps.
- **WinUI 3**: A `ContentDialog` with custom content; its built-in buttons
  serve as Cancel and the action, and Back is a button in the content's
  footer area at the left.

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

No check is measured yet: no implementation follows this rule, and the adh-sites-ui redesign's New site wizard is the first. Keyboard navigation and focus management are measured against it when it lands.

## Change History

| Version | Date | Author | Summary |
|---|---|---|---|
| 1.0.0 | 2026-12-03 | Mike Fullerton | Initial recipe: the multi-step dialog rule beside CreateResourceDialog (one size, one footer, only the steps that apply). |
