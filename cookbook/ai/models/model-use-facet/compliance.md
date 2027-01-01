
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| should-choose-the-distribution-per-system ([adc.guideline.planning.testing.test-pyramid](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/a8f9c003-e970-4f28-bb7d-30a23b891b3f)) | passed | Best Practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

Notes: should-separate-ui-logic-and-data passes because the source itself distinguishes
"the pure core" (`facets(text:capabilities:)`) from the `AIModelCatalog`-aware
convenience wrapper (`facets(for:extraText:)`), and keeps filtering
(`matches`) as a third, independent function. must-degrade-gracefully passes
because an evidence-free model always passes `matches(...)` rather than being
hidden (see `filter-unknown-model-passes`). should-choose-the-distribution-per-system passes because
`ModelUseFacetTests.swift` exercises the pure derivation and filter logic
directly, with no UI, network, or file-system dependency in the test suite.
must-make-user-facing-strings-localizable fails because `title` and `detail` return English-only
`String` literals with no localization mechanism (see Localization).

`must-unit-test-business-logic` passes because `ModelUseFacetTests.swift` covers facet derivation from description prose, word-prefix anchoring, phrase evidence, capabilities implying facets, the any-of filter semantics, an empty selection filtering nothing, an evidence-free model always passing, and every facet having a title and tooltip.

