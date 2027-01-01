
| Check | Status | Category |
|-------|--------|----------|
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The source shows no override of `Dialog`'s default focus-trap/dismissal
handling on either dialog (no custom keydown handling, no manual `.focus()`
calls), so `must-trap-focus-in-modals` passes on the strength of `Dialog`'s
own unmodified behavior.

`should-separate-ui-logic-and-data` passes: `admin-notes-modal.tsx` imports only shared UI primitives (`Dialog`, `Textarea`, `Button`, `ListWithDetailsPane`) and the `AdminNote` type, performs no fetching, and receives its notes and an `onSave` callback from the caller. `must-unit-test-business-logic` passes: `adminNotesModal.test.tsx` covers the staged working copy discarded on Cancel, the dirty-gated outer Save button, adoption of refetched notes after a save, and a refetch landing while the dialog is open (adopted when nothing is staged, never clobbering staged edits).

