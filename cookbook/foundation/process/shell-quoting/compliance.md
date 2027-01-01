
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |

`should-separate-ui-logic-and-data` passes because the type only turns words into shell-safe strings; running a command and choosing the words are the caller's. `must-unit-test-business-logic` passes: `ShellQuotingTests` (`Tests/AgenticDeveloperHubSDKCoreTests/Process/ShellQuotingTests.swift`) covers all 13 vectors, including the empty word list, a lone single quote, a newline, a shell metacharacter and the round trip through `sh`. `should-validate-sanitize-escape-in-order` passes because every character outside the plain class is quoted and every embedded single quote is escaped. `must-support-full-unicode` passes because the replace is literal and the plain test is per scalar, both covered by tests.

