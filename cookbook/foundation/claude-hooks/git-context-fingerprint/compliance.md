
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

should-separate-ui-logic-and-data passes: running commands lives in `ReadOnlyGit`, and this type decides what is sampled, hashes it and splices the result. must-unit-test-business-logic passes: `GitContextFingerprintTests` (`Tests/AgenticDeveloperHubSDKCoreTests/ClaudeHooks/GitContextFingerprintTests.swift`) has a test for every vector, 001 to 017 (013 to 017 are the `testV013` to `testV017` tests). The failing-status-or-log case is `NEEDS REVIEW` in the source and has no vector.
