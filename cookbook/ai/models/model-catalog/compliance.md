
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

Notes: must-degrade-gracefully passes because `load(from:)`/`shared` always
resolve to a usable catalog (see `shared-catalog-never-fails-to-exist`).
should-return-typed-errors is partial because every decode/load failure is
swallowed via `try?` with no diagnostic signal, unlike the sibling
`AIPluginManager` warning log for an incompatible plugin. must-detect-corrupt-data is
partial because `id`/alias collisions across `Model` entries silently
overwrite in the index with no validation (see
`alias-collision-last-writer-wins`). must-make-user-facing-strings-localizable fails because
`Model.description` and curated `ModelDetail.goodFor` ship as English-only
prose with no localization mechanism (see Localization).

`should-separate-ui-logic-and-data` passes because `AIModelCatalog` is a decodable data model with lookup, offering and canonical-id resolution only; facet and capability derivation live in `ModelUseFacet` and `ModelCapability`, and loading of plugin bundles belongs to the plugin manager. `must-unit-test-business-logic` is partial: `AIModelCatalogTests.swift` covers canonical-id suffixes, resolution by id, alias and unseen spellings, per-gateway terms, curated details winning, absent fields decoding to empty, the shipped catalog loading and a missing resource yielding an empty catalog, but no test asserts the id and alias collision behavior (last writer wins) or a corrupt catalog being swallowed.

