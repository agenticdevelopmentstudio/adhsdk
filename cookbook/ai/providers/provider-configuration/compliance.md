
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |
| should-collect-only-what-is-needed ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-separate-ui-logic-and-data` passes because the type carries only identity, leaving field values, model, and secrets to `AIProviderConfigKeys`-addressed stores (see Design Decisions). `should-make-operations-safe-to-repeat` passes because `uniqueName(_:avoiding:)` and the synthesized `Equatable`/`Hashable` conformances are deterministic, side-effect-free functions of their inputs (see `unique-name-static-purity`). `must-detect-corrupt-data` passes because the type's value semantics (see `value-semantics`) prevent one copy's mutation from silently corrupting another. `should-collect-only-what-is-needed` passes because the type collects, stores, or transmits no secret material itself (see Privacy). `should-validate-sanitize-escape-in-order` is partial: `name`, `pluginIdentifier`, and `templateId` accept any string content with no format or non-empty check (see `no-content-validation`); this is not itself an injection risk within this file, since it parses none of those strings, but a caller that feeds an unvalidated value into a downstream format (e.g. a settings key or a ledger, as `AIProviderConfigKeys` does) inherits whatever risk that downstream format carries.

`must-unit-test-business-logic` is partial because `AIProviderConfigurationTests.swift` covers the Codable round-trip and the settings accessors that persist a configuration list, but there is no dedicated test of `uniqueName(_:avoiding:)` collision behavior within that file (the key-level name uniqueness is exercised in `AIProviderConfigKeysTests.swift`).

