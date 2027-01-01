
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-use-consistent-rest ([adc.guideline.implementing.networking.api-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49399746-a81f-4163-8b07-0cfa11d87c2e)) | passed | access-patterns |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | internationalization |

Separation of concerns passes: both files hold only data shapes, with computation in `DaemonDatabase`'s insights, rollup and graph queries and transport in `UsageRoutes`. Unit-test coverage is partial: `InsightsQueriesTests` asserts the field values the producers put into the insights types, but no test encodes or decodes any of the types themselves, so the snake_case wire names, the omitted `most_used_tool` and `status` keys and the verbatim `by_type` keys are untested, and no test exercises `graphSnapshot` at all. API design conventions pass: one key-naming rule applies to every field, the cache-miss report documents its sentinels, its floor-not-estimate cost and its truncation rule, and graph node ids are namespaced so link endpoints are unambiguous. Data integrity is partial: the doc comments state each count's meaning precisely, but the `DailyMetricDTO` comment that `valueSum` is always 0 is contradicted by the `project` metric, and graph link-to-node integrity rests on the producer alone, with nothing in the types to enforce it. No user-facing strings exist; every literal is an identifier.

