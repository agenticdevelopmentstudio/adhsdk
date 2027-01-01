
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

