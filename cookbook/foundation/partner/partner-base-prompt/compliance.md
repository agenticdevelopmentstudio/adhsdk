
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |

`should-separate-ui-logic-and-data` passes because the file only assembles text from job data; running jobs, timers and the tools themselves live elsewhere in the partner feature. `must-unit-test-business-logic` passes: every vector, 001 to 020, has a test in `AgenticDeveloperHubSDKCoreTests/Partner/PartnerBasePromptTests.swift`, including the empty job list, whitespace-only conditions, job order, the base section order, the exact base text and the exact steps section. `should-validate-sanitize-escape-in-order` is partial because the job name is escaped for the skill description while the job id, step fields and guidelines are inserted unescaped.

