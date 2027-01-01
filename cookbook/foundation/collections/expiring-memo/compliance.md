
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| [adc.guideline.implementing.networking.caching](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3416a359-e01c-40b2-8876-4a8634d4395e) | passed | Performance |

`should-separate-ui-logic-and-data` passes because the type only memoizes by key with expiry; what is computed and when to ask are the caller's. `must-unit-test-business-logic` passes because `AgenticDeveloperHubSDKCoreTests/Collections/ExpiringMemoTests.swift` covers freshness at and past the time-to-live, a backwards clock, a throwing compute, capacity eviction and removal.

