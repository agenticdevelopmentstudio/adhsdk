
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-choose-the-distribution-per-system ([adc.guideline.planning.testing.test-pyramid](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/a8f9c003-e970-4f28-bb7d-30a23b891b3f)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |

`should-separate-ui-logic-and-data` passes because the type carries only a description of a request and performs no networking or process work itself (`description-only-contract`). `should-choose-the-distribution-per-system` passes on unit-test coverage alone (`AIPluginKitTests.swift`) — appropriate for a pure value type with no integration surface of its own. `should-validate-sanitize-escape-in-order` is partial because, per `no-input-validation`, this type accepts an unconstrained `timeout` (including `NaN` and negative values) and an unconstrained `executableURL`/`environment` without any check at construction time; the open question of whether that should ever be validated here rather than downstream is recorded above under `no-input-validation` and in the first Design Decision.

`must-unit-test-business-logic` is partial: no test file targets `AIRequestSpec.swift` itself, but the type is built and inspected throughout `PluginRequestTests.swift` (each provider plugin's described request) and `PluginTransportTests.swift` (timeout and environment fields carried into the run), so its fields are exercised indirectly while its defaults are never asserted on their own.

