
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | passed | reliability |

should-separate-ui-logic-and-data passes: the file holds three shapes; quarantine, retry and persistence are the daemon's. must-unit-test-business-logic is partial: `IngestionErrorLogTests` covers the log row's status lifecycle through the database, and `IngestionErrorDTOConformanceTests` (`Tests/AgenticDeveloperHubSDKCoreTests/Stenographer/IngestionErrorDTOConformanceTests.swift`) covers vectors 001 to 009; vector 010 is skipped because it is a compile-time check with no runtime behavior. should-retry-transient-failures passes: the shapes expose the retry budget (`retryCount`, `exhausted`), resolved states and batch progress that a recovery UI needs.

