
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

should-separate-ui-logic-and-data passes: the file holds only data shapes and delegates the session id format to `ActivitySpanSession`. must-unit-test-business-logic passes: `Tests/AgenticDeveloperHubSDKCoreTests/Billing/BillingAppSpansTests.swift` covers all seven vectors (session id, open `endedAt` and `idleUntil`, equality, no validation, empty path and root).

