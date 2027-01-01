
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-separate-ui-logic-and-data` passes because the type owns the wire format and day keys while delegating other shapes to the shared timestamp parser and keeping locale display in the local-time spec. `must-unit-test-business-logic` passes because `AgenticDeveloperHubSDKCoreTests/Time/UTCTimestampTests.swift` covers writing, fraction truncation, days-ago, day keys, every stored shape, fast-path refusal, canonicalization, non-negative seconds, adding and date round-trips.

