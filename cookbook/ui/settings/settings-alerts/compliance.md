
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

should-separate-ui-logic-and-data is passed: the enum only builds and shows sheets and logs, taking every string and window from the caller, and holds no settings or layout state. must-unit-test-business-logic is partial: `SettingsAlertsTests.swift` has two tests, one for declining with no window and one for Escape still cancelling with Return on Cancel; the folder panel, error report and async paths have no test.

