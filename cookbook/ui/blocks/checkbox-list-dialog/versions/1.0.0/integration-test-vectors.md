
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

