
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | failed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |

`should-separate-ui-logic-and-data` passes: `ApplicationsDataSource` isolates every network call behind a
protocol `ApplicationsTopic` depends on but never implements, and the wire/domain model split
(`ApplicationsModels.swift`'s `Codable` types vs. the non-`Codable` `CrudPermissions`/
`TableGrant`/`SchemaGrant`) keeps the API's exact shape out of the domain layer. `must-unit-test-business-logic`
passes: `ApplicationsTopicTests.swift` exercises every operation with a fake data source, including
the rename/re-home sequence, the reveal-once/expiry mechanic, and multiple failure paths.
`should-return-typed-errors` passes: every throwing path in `ApplicationsTopic` routes through
`HubError.wrap(_:)` or a specific `catch HubError.conflict`/`.notFound` mapping — nothing is
silently discarded. `must-use-platform-secure-storage` passes: no plaintext token secret is ever written to disk,
`UserDefaults`, or the Keychain — `revealedSecrets` is transient, in-memory, and actively
self-expiring. `must-make-user-facing-strings-localizable` fails outright — see Localization; there is no localization
mechanism anywhere in these three files. `should-retry-transient-failures` fails: none of the three files retries,
backs off, or queues a failed call — every `ApplicationsDataSource`/`BucketsDataSource` invocation
is a single `try await` that throws straight through to the caller on any failure, transient or
not. `must-detect-corrupt-data` is `partial`: individual writes are internally consistent (each
`setSchemaGrants` call replaces the array atomically from the caller's point of view, and
`table-grant-ceiling-enforcement` validates cross-field consistency before a save), but see the
grants-write-last-writer-wins requirement — the whole-list read-modify-write pattern has no
protection against two overlapping writers silently discarding one another's changes.

