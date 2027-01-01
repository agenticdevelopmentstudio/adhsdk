
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | reliability |

The extension owns only the jar table, its value types and the layout queries;
connection setup, migrations and the SQL helpers stay in the base database, and
the creation and deletion of the stores stays in the registry and reconciler,
so it meets should-separate-ui-logic-and-data. `BrowserJarTests.swift` covers the schema's
refusals, the round trip, the live-pane queries, the upgrade and its
idempotency, but no test exercises the malformed-row skip or the corrupt-index
reset, so test coverage is partial. Failures to prepare a statement throw a
typed error, but malformed rows vanish silently (the open question on
`malformed-row-skipped`), so error handling is partial. Unique indexes and a
`CHECK` guard the table, the upgrade merges rather than replaces, and
migration 5 runs it inside the migration chain's single transaction, so data
integrity is met.

