
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-separate-ui-logic-and-data` passes because the editor edits a value and reports it; validation is the plan's and running it is the session's. `must-unit-test-business-logic` passes: `GitRebaseEditorViewControllerTests` covers the rows, identifiers, the pop-up, the reword field, reordering and its pasteboard, Start's enablement and tooltip, Start and Cancel; `GitAlertPresenterTests` covers the sheet.
