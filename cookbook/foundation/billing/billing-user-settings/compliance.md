
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

should-separate-ui-logic-and-data passes: the holder only binds keys to defaults; the key set, defaults and storage are injected or shared. must-unit-test-business-logic is partial: `BillingUserSettingsConformanceTests` in `AgenticDeveloperHubSDKCoreTests` covers vectors 001 to 007 against an in-memory settings store. Vector 008 is skipped: the holder is `@MainActor`, so off-thread use is rejected by the compiler and cannot be exercised by a running test.

