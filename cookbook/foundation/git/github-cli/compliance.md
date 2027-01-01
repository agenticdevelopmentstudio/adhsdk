
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |

`should-separate-ui-logic-and-data` passes because the client only runs `gh` and decodes its answers; finding the executable is `ExecutableLocator`'s and recording is the command log's. `must-unit-test-business-logic` passes: `GitHubCLITests` (`Tests/AgenticDeveloperHubSDKCoreTests/Git/GitHubCLITests.swift`) covers all 21 vectors with a stub runner. `should-validate-sanitize-escape-in-order` passes because a dash-led or empty branch and a non-positive number are refused before anything runs, and arguments are passed as an argument vector, never through a shell.

