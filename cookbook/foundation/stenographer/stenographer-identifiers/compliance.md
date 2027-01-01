
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-separate-ui-logic-and-data` passes because the types only name things and resolve which directory exists; creating directories, registering with launchd and opening the keychain stay with callers. `must-unit-test-business-logic` passes because every vector has a test in `StenographerIdentifiersConformanceTests` (`Tests/AgenticDeveloperHubSDKCoreTests/Stenographer/StenographerIdentifiersConformanceTests.swift`), covering directory resolution, `writeSupportFile` and the legacy paths.

