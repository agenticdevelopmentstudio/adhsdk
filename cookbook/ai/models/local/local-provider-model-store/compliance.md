
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | failed | Reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | partial | Reliability |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | failed | Best Practices |

Notes: must-degrade-gracefully passes because every failure path resolves to
`nil` (or, for `fetchModelInfo`, a `nil` field) rather than a thrown error or
a crash, and callers are documented to keep showing cached data.
should-fail-gracefully-in-production-loudly-in-debug fails because, unlike the sibling `LocalModelCatalog`'s
TTL-based backoff, this file applies no cadence at all — per its own doc
comment, "every rebuild re-fetches," so a persistently down or slow server
is hit on every single caller-triggered call with no throttling; this is a
deliberate freshness-over-load-shedding tradeoff, not an oversight, but it
does not meet the reliability bar as written. should-make-operations-safe-to-repeat is
partial for the same reason as `LocalModelCatalog`: repeated successful
calls converge on the same result, but concurrent calls for the same key are
not deduplicated (`no-request-coalescing`; see
concurrent-fetch-deduplication and its Design Decision). should-return-typed-errors fails because every fetch,
HTTP-status, and parse failure is discarded with zero diagnostic signal
(`fetch-error-is-fully-swallowed`).

`should-separate-ui-logic-and-data` passes because `LocalProviderModelStore` only fetches and caches model lists, sizes and metadata for a local provider through the shared settings store, leaving URL and size parsing to `LocalModelServer` and gating decisions to the inference guard. `must-unit-test-business-logic` fails because no test file or test mentions `LocalProviderModelStore` under the Apple test targets, so the fetch, cache and failure paths are untested.

