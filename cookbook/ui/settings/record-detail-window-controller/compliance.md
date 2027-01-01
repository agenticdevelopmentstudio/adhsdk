
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

should-separate-ui-logic-and-data is passed: the window owns only list-to-pane mapping and selection, with chrome inherited from `SettingsWindow` and all model changes delegated to the owner through callbacks. must-unit-test-business-logic is partial: `RecordDetailWindowControllerTests.swift` has fifteen tests covering panes per record, selection, neighbour selection, the empty list, the footer, add and remove, the veto and single selection reports, but fixed panels, `onConfigurePanel` and the `confirm` and `reportFailure` defaults have no tests there.

