
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |

should-separate-ui-logic-and-data passes: the file declares shapes and their wire spelling only; evaluation, rendering, validation, storage and the LLM call live in the daemon. must-unit-test-business-logic passes: `OversightScriptDTOConformanceTests` has one test for each of vectors 001 to 016, including the unknown-type errors, the `op` key spelling, the fixed-key independence from the key strategy and `OversightProviderSelection`. must-detect-corrupt-data passes because decoding is strict: an unknown discriminator or enum raw value fails loudly instead of producing a partial script.

