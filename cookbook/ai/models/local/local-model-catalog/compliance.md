
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | partial | Reliability |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | failed | Best Practices |

Notes: must-degrade-gracefully passes because a fetch failure never surfaces as
a thrown error or a crash — it resolves to `nil` (never known) or to stale,
previously-known sizes (`stale-while-error`), and `LocalInferenceGuard` fails
open on `nil` rather than blocking a request it cannot evaluate.
should-fail-gracefully-in-production-loudly-in-debug passes because a persistently down or non-ollama server is
retried on the slower `failureTTL` cadence instead of being hit on every
lookup. should-make-operations-safe-to-repeat is partial because concurrent calls for the
same uncached or expired `baseURL` are not deduplicated — see the
concurrent-fetch-deduplication in Behavioral
Requirements — so repeated concurrent invocations can each trigger their own
network side effect instead of converging on one. should-return-typed-errors
fails because every fetch, HTTP-status, and parse failure is discarded via
`try?` with zero diagnostic signal (`fetch-error-is-fully-swallowed`) — there
is no log, no thrown error, and no way for a caller or maintainer to
distinguish the failure modes from one another.

`should-separate-ui-logic-and-data` passes because `LocalModelCatalog` only caches and refreshes per-server model sizes, delegating URL derivation and size parsing to the model server helper and consuming decisions to `LocalInferenceGuard`. `must-unit-test-business-logic` is partial: `LocalModelCatalogTests.swift` covers a single fetch served from cache, a failed fetch not retried within the failure TTL, an unlisted model having no size, and a failed refetch keeping the last known-good sizes, but nothing covers concurrent lookups, a non-loopback base URL or the swallowed error.

