
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |

`should-separate-ui-logic-and-data` passes because the type only substitutes and quotes text; deciding what values to supply and running the command belong to the callers. `must-unit-test-business-logic` passes: `PartnerModelsTests` covers vectors 001-006 and `PartnerStepTemplateConformanceTests` (`Tests/AgenticDeveloperHubSDKCoreTests/Partner/PartnerStepTemplateConformanceTests.swift`) covers 007-014. `should-validate-sanitize-escape-in-order` is partial: values reach a terminal step as one quoted word, but a Claude-step prompt receives them as written by design, and the type is not a general sanitizer.

