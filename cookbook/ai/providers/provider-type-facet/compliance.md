
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| should-choose-the-distribution-per-system ([adc.guideline.planning.testing.test-pyramid](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/a8f9c003-e970-4f28-bb7d-30a23b891b3f)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-separate-ui-logic-and-data` passes because `ProviderTypeFacet.swift` performs no file I/O, network access, or persistence of its own — it is a pure enum plus two pure functions over already-resolved data. `must-make-user-facing-strings-localizable` fails: `title` and `detail` return literal, non-localized English strings (see Localization) that the picker's Type filter displays directly. `should-make-operations-safe-to-repeat` passes: `init(configType:)` and `matches(type:selected:)` are pure and deterministic — calling either repeatedly with the same input always returns the same result with no side effect. `should-choose-the-distribution-per-system` passes: every behavior in this file (bucketing, precedence, matching, labels) is covered by `ProviderTypeFacetTests.swift`'s unit-level `@Test` cases, and no integration or end-to-end layer is applicable since the file has no I/O to integrate.

`must-unit-test-business-logic` passes because `ProviderTypeFacetTests.swift` exercises bucketing of shipped config-type strings, loose case-insensitive matching, account-versus-key precedence, the empty-selection and exact-match filter, and that every facet has a title and tooltip.

