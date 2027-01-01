---
title: "SettingsDialog"
type: recipe
status: draft
summary: "One fixed-size modal that holds a record's settings: a section list on the left, the section on the right, Cancel then Save at the bottom right, Save disabled while nothing changed, and the unsaved-changes guard on every way out."
platforms:
  - typescript
  - web
tags:
  - modal
  - dialog
  - settings
ingredients:
  - 550f00f7-bfb2-415e-9b15-bd5dce015500
  - 9e36a0ef-67ef-485d-8ace-68886add841c
  - 96bc198e-c726-476a-bc4a-ddc1d5c0c2f8
depends-on: []
related:
  - 0bba1f5b-bc8d-4f76-b1c9-329b627f7ee8
  - 81db83fc-b30c-4ba3-b4d5-572dc8b4e335
references: []
approved-by: ""
approved-date: ""
id: 3dadb531-590c-421d-910b-7b1363b54a6d
version: 1.1.3
language: en
created: 2026-12-03
modified: 2027-01-01
author: Mike Fullerton
copyright: 2026 Mike Fullerton
license: MIT
---

# SettingsDialog

## Overview

Where a record's settings open as a dialog, they open in this one. It is a
modal over the record's detail: a section list on the left, the chosen
section on the right, and one footer with Cancel then Save at the bottom
right. Every section edits one draft, and Save writes the whole draft at
once. The dialog keeps one size whichever section is showing.

It is opened from the record's button bar, by a "Settings…" button at the
right end of the bar
([adhsdk.ingredient.ui.blocks.button-bar](cookbook:81db83fc-b30c-4ba3-b4d5-572dc8b4e335),
settings-at-the-right). Sites is the first feature built on it (the
adh-sites-ui redesign, 2026-12-03).

It is one of two settings patterns in the hub. Teams, Organizations and
Ecosystems keep their settings as panes: a "Settings" row ends their list
(`settingsLast`, under a divider) and opens a settings pane in the detail,
built from editor sections with a button bar. That pattern stays where a
record's settings are a place to browse, with sub-topics of their own. The
dialog is for a record whose settings are a short, bounded set that the
reader edits and leaves, so the record itself stays in view behind it.

## Ingredients

| Name | rdid | Role | Required | Configuration |
|---|---|---|---|---|
| AlertAndDialog | [adhsdk.recipe.alert-and-dialog](cookbook:550f00f7-bfb2-415e-9b15-bd5dce015500) | The modal `Dialog` shell | yes | modal semantics; fixed size (Layout) |
| UnsavedChangesAlert | [adhsdk.ingredient.ui.components.overlays.unsaved-changes-alert](cookbook:9e36a0ef-67ef-485d-8ace-68886add841c) | The "Discard unsaved changes?" confirm on a dirty exit | yes | Discard / Stay, Stay focused |
| DeleteEntitySection | [adhsdk.recipe.adh.hub.admin.delete-entity-section](cookbook:96bc198e-c726-476a-bc4a-ddc1d5c0c2f8) | The Delete control in the Danger zone section | no | the record's noun and name |

Composed shared primitives without their own recipes: `Button` (footer and
section controls) and the theme's section-list row style.

## Integration Requirements

- **open-over-the-record**: The dialog MUST open as a modal over the record's detail. The record MUST stay visible behind it, and the stack MUST NOT move: no level is selected or cleared, and the breadcrumb is unchanged while it is open and after it closes.
- **one-fixed-size**: The dialog MUST be one fixed size, 960 by 736 CSS pixels, capped to the window (each dimension at most the viewport's less a margin). It MUST NOT change size when the reader moves between sections; a section taller than the body scrolls up and down inside the body, and nothing in the dialog MUST scroll sideways at any window width. On a window too narrow for the section list beside the body (a phone), the dialog MUST be a sheet with the section list above the body.
- **section-list**: The dialog MUST show a section list on the left, one row per section. It MUST open on the section the host names (Sites' layout route opens it on Layout), and on the first section when the host names none. Choosing a row MUST show that section on the right without saving or discarding anything.
- **danger-zone-last**: A section whose actions destroy or retire the record (Archive, Delete) MUST be named "Danger zone", MUST come last, under a divider, and its actions MUST each confirm on their own and act at once. They MUST NOT be part of the draft and MUST NOT wait for Save.
- **one-draft**: Every section except the Danger zone MUST edit one shared draft of the record's settings. Moving between sections MUST keep every change made so far.
- **footer-cancel-then-save**: The footer MUST hold Cancel then Save, at the bottom right, in that order. The only other close control MUST be the dialog's own × at the right of the header (accessible name "Close"), which acts exactly as Cancel: no "Close settings", no per-section Close, no per-section Save or Discard.
- **save-disabled-when-pristine**: Save MUST be disabled while the draft equals the saved settings, and enabled once it differs.
- **save-writes-the-draft**: Save MUST write the whole draft in one operation. While it runs, the Save button MUST read "Saving…", both footer buttons MUST be disabled, the section's fields MUST be locked (no typing, choosing or arranging), so the draft written is the draft on screen, and the dialog MUST NOT be dismissible by any means. On success the dialog MUST close and the record's detail MUST show the saved values.
- **save-error-above-footer**: A failed save MUST keep the dialog open with the draft intact and MUST show the error in one place, above the footer. It MUST mark the section that holds the failing field (section-markers).
- **section-markers**: A section row MUST carry a dot while that section holds unsaved changes, and a red dot while it holds an error. Each dot MUST have an accessible name ("unsaved changes", "has an error"), not colour alone.
- **guard-every-exit**: Every way out of a dirty dialog (Cancel, ×, Escape, the backdrop, a route change or Back, closing the record) MUST raise the shared "Discard unsaved changes?" alert with Discard and Stay, and Stay focused. Discard closes the dialog and drops the draft; Stay returns to the dialog with the draft intact. A pristine dialog closes at once.
- **validate-before-save**: A field that cannot be saved as it stands MUST show its error beside it and mark its section red; Save MUST stay enabled so the reader can try, and a Save with field errors MUST NOT call the server and MUST move to the first section with an error.

## Layout

```
+------------------------------------------------------------------+
| <Record> settings                                   [?]  [×]     |
+-----------------+------------------------------------------------+
| General       • |                                                |
| Access          |  <the chosen section>                          |
| Lifespan        |                                                |
| Layout          |                                                |
| --------------- |                                                |
| Danger zone     |                                                |
+-----------------+------------------------------------------------+
| <save error, when there is one>                                  |
|                                            [Cancel]  [Save]      |
+------------------------------------------------------------------+
```

- **Size**: 960 x 736, capped to the window; the same for every section.
- **Header**: the title (`<Record> settings`, e.g. "Site settings") and the
  help control, then the dialog's × (accessible name "Close") at the right,
  which acts as Cancel.
- **Section list**: fixed width on the left, rows of the section's name; the
  Danger zone row under a divider. The chosen row uses the theme's selection
  style.
- **Body**: the chosen section, left-justified, scrolling inside the body when
  taller than it.
- **Footer**: the save error (when present) on its own line above the buttons;
  Cancel then Save at the right.

## Shared State

- **Draft**: one object holding every editable setting, seeded from the saved
  settings when the dialog opens and discarded when it closes.
- **Dirty**: the draft differs from the saved settings; drives Save's enabled
  state and the exit guard.
- **Per-section state**: which sections hold changes and which hold errors,
  for the section markers.
- **Saving**: true while the save runs; disables the footer and dismissal.

## Integration Test Vectors

| ID | Requirements | Input | Expected |
|---|---|---|---|
| sd-001 | one-fixed-size | open the dialog, move through every section | the dialog's size never changes; a tall section scrolls inside the body |
| sd-002 | footer-cancel-then-save, save-disabled-when-pristine | open the dialog | the footer shows Cancel then Save at the right; Save is disabled; the header's × ("Close") is the only other close control, and it closes the pristine dialog at once |
| sd-003 | one-draft, section-markers | change a field in General, move to Access, change a field | both changes are kept; General and Access each carry a dot; Save is enabled |
| sd-004 | save-writes-the-draft | press Save | Save reads "Saving…", both buttons are disabled, the section's fields take no input, Escape and the backdrop do nothing; on success the dialog closes and the detail shows the new values |
| sd-005 | save-error-above-footer | Save fails on a field in Access | the dialog stays open with the draft; the error shows above the footer; Access carries a red dot |
| sd-006 | guard-every-exit | with changes, press Cancel; then ×; then Escape; then the backdrop; then browser Back | each raises "Discard unsaved changes?" with Stay focused; Stay keeps the draft; Discard closes |
| sd-007 | guard-every-exit | with no changes, press Cancel | the dialog closes at once, no alert |
| sd-008 | danger-zone-last | open the Danger zone and choose Archive… | a confirmation opens; on confirm the record is archived at once, without Save |
| sd-009 | open-over-the-record | open and close the dialog | the record stays visible behind it; the breadcrumb and selection do not change |
| sd-010 | section-list | open the dialog naming Layout; then open it naming nothing | it opens on Layout; then on the first section |
| sd-011 | one-fixed-size | narrow the window to a phone's width | nothing scrolls sideways; the dialog is a sheet with the section list above the body |
| sd-012 | one-fixed-size, footer-cancel-then-save, save-writes-the-draft, guard-every-exit | in a browser at 375, 768 and 1440 px: open, edit, Save; then edit and Cancel, Stay, Escape, Discard | the dialog sits whole in the viewport with Save on top and in reach; while it saves, Save reads "Saving…", the field and Cancel are disabled and Escape does nothing; the dirty Cancel and Escape each raise the guard (ui e2e/dialog-blocks.spec.ts) |
| sd-013 | danger-zone-last, guard-every-exit | in a browser, with and without unsaved edits, open the Danger zone's delete confirm and press Escape | only the confirm closes; the settings dialog stays open with its draft, raises no guard and leaves nothing (adh-sites e2e/sites-flows.spec.ts) |

## Edge Cases

- **Closing during a save**: impossible by design (save-writes-the-draft); a
  route change while saving waits for the save to settle, then applies the
  exit guard to whatever remains.
- **The record changes underneath**: if the record is updated elsewhere while
  the dialog is open, the draft keeps the reader's edits; the save sends the
  draft, and a conflict comes back as a save error.
- **A Danger zone action succeeds**: archiving or deleting the record closes
  the dialog and drops any draft without the exit guard, because the record
  the draft belongs to is gone from view.
- **A small window**: the dialog is capped to the window; the section list
  keeps its width and the body narrows, its content wrapping rather than
  scrolling sideways; below that, the dialog is a sheet (one-fixed-size).

## Platform Notes

- **React/Web**: `RecordSettingsDialog` in
  `packages/web/packages/ui/src/blocks/record-settings-dialog.tsx`, exported as
  `@adh-sdk/ui/blocks/record-settings-dialog` (named so because shipr already
  exports a `SettingsDialog` of its own). Built on the shared `Dialog` with the
  fixed size, header help control and footer error line from `dialog-chrome.tsx`,
  which now also holds a larger size (`LARGE_DIALOG_SIZE`) that only MultiStepDialog's
  hosts can opt into; this dialog keeps `FIXED_DIALOG_SIZE`, unchanged (pinned by
  `multiStepDialog.test.tsx`, "keeps the default size class exactly as it was"),
  the shared `UnsavedChangesAlert` for the exit guard and `Button` for the
  footer. Pointer dismissal on the backdrop, Escape and the close control all
  route through the guard; nothing dismisses while `busy`. Below `sm` the dialog
  is a sheet and the section list wraps above the body. No host uses it
  today: adh-sites' `SiteSettingsDialog`, its first host, was removed.
- **SwiftUI**: A `.sheet` with a fixed `frame`, a `NavigationSplitView`-style
  list on the left, and `.interactiveDismissDisabled()` while dirty, with a
  confirmation dialog for the guard.
- **Compose**: A `Dialog` with fixed size, a `Row` of a section list and the
  section body, and `BackHandler` routing Back through the guard.
- **AppKit / UIKit**: A window-modal sheet with a source-list table on the
  left; on iOS a form sheet with a sidebar-style list.
- **WinUI 3**: A `ContentDialog` cannot host a second dialog, so the guard is
  an in-dialog overlay; the section list is a `ListView`.

## Reference Implementations

| Platform | Location | Conformance |
|----------|----------|-------------|
| web | `packages/web/packages/ui/src/blocks/record-settings-dialog.tsx` | confirmed (1.1.2) |
| web | `packages/web/packages/ui/src/blocks/dialog-chrome.tsx` | confirmed (1.1.2) |

## Design Decisions

- **Decision**: One fixed-size dialog with a section list, not a dialog per
  section and not a dialog that grows with its content.
  **Rationale**: A dialog that resizes between sections jumps under the
  reader's pointer and moves the footer; one size keeps Cancel and Save in one
  place (principle-of-least-astonishment).
  **Approved**: yes
- **Decision**: Cancel then Save, with Save disabled while nothing changed,
  and no separate Close button; the header's × is the dialog's standard
  dismiss and does what Cancel does (the approved mockup's header carries it).
  **Rationale**: Two ways to leave (Close and Cancel) asked the reader which
  one keeps their edits; one footer answers it.
  **Approved**: yes
- **Decision**: Teams, Organizations and Ecosystems keep their settings panes;
  the dialog is a second pattern, not a replacement.
  **Rationale**: Their settings are places with sub-topics, reached from a
  Settings row at the end of the list; a site's settings are a short bounded
  set edited beside the site. Moving those features is a separate decision
  for each.
  **Approved**: yes

## Compliance
| Check | Status | Category |
|---|---|---|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

Measured against `RecordSettingsDialog` in `packages/web/packages/ui/src/blocks/record-settings-dialog.tsx`, with the shared header help, size and footer error from `dialog-chrome.tsx`. `should-separate-ui-logic-and-data` passes: the block owns the frame, the section list, the footer and the exit guard, while the draft, each section's markers and the save belong to the host. `must-unit-test-business-logic` is partial: no adh-sites code hosts the block any more, so it is covered by its own tests only: `packages/web/packages/ui/src/__tests__/recordSettingsDialog.test.tsx` (the section's fields locked while it saves, unlocked after) and, in a browser, `packages/web/packages/ui/e2e/dialog-blocks.spec.ts` (opens, edits, saves with the fields locked and closes; a dirty Cancel's Stay and Discard; a clean Cancel closing at once). The title, sections and markers have no test of their own. `must-support-platform-theming` passes: every colour is an `apt-*` token class. `must-trap-focus-in-modals` passes: the dialog rides the shared `Dialog` primitive, the section list is a labelled `nav` whose rows carry `aria-current`, and each marker is an image with an accessible name, never colour alone. `must-make-user-facing-strings-localizable` fails: "Cancel", "Save", "Saving…", "Sections" and the marker names are English literals with no translation call.
## Change History

| Version | Date | Author | Summary |
|---|---|---|---|
| 1.1.3 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.1.2 | 2026-12-14 | Mike Fullerton | Coverage repointed at the block's own tests (recordSettingsDialog.test.tsx, e2e dialog-blocks.spec.ts): adh-sites no longer hosts it (adh-sites-ux-fixes phase 6 review) |
| 1.1.1 | 2026-12-14 | Mike Fullerton | dialog-chrome gains a larger size constant beside the unchanged fixed one; this dialog keeps the fixed size |
| 1.1.0 | 2026-12-03 | Mike Fullerton | First implementation: RecordSettingsDialog in @adh-sdk/ui/blocks (with dialog-chrome); compliance measured against it |
| 1.0.0 | 2026-12-03 | Mike Fullerton | Initial recipe: the settings-dialog pattern for a record whose settings open as a dialog (Sites first); records that Teams, Organizations and Ecosystems keep settings panes. |
