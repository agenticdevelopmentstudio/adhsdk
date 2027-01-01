
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-choose-the-distribution-per-system ([adc.guideline.planning.testing.test-pyramid](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/a8f9c003-e970-4f28-bb7d-30a23b891b3f)) | passed | Best Practices |

Notes: should-separate-ui-logic-and-data passes because the protocol's own requirements forbid a conforming type from owning transport, UI, secret storage, or presentation metadata (`transport-non-ownership`, `ui-non-ownership`, `secret-non-ownership`, `metadata-non-ownership`), so a plugin only describes and decodes while the host performs every other concern. must-unit-test-business-logic passes because `AIPluginKitTests.swift` exercises `EchoPlugin` and `OpenAIPlugin` conformances directly — initialization, request description, decoder freshness, and the missing-API-key throw path. should-return-typed-errors passes because `buildRequest(_:)` MUST throw an `Error` rather than return an invalid spec when the given context is insufficient, per `insufficient-context-error`. should-choose-the-distribution-per-system passes because `AIPluginKitTests.swift` exercises the protocol's contract entirely at the unit level, with no integration or UI test needed for a Foundation-only protocol.

