
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | passed | reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | reliability |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | partial | reliability |
| must-stay-quiet-when-idle ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | performance |

**Unit Test Coverage**: Every conformance vector (use-live-snapshot-001 to 021) has a test in `use-live-snapshot.test.ts` and `use-live-snapshot.dom.test.tsx`: `isSameSnapshot`, stream open and snapshot ingestion, the schedule frame, the manual-check spinner and its long backstop, the not-ran re-read, `liveError`, `offline`, `disconnected` and `blind`, malformed frames, once-only ingestion, the ref-counted stream, the client estimate and the client-only marker. Overlapping checks and two-client isolation have no vector and no test.

**Separation of Concerns**: Transport sits behind `StatusApiClient`, caching behind React Query, and board derivation in `useBoard`. This module only moves snapshots and connection state.

**Explicit Error Handling**: Poll failures are recorded in `liveError` and surfaced. Malformed frames are dropped by declared design, and a failed manual check is folded into the not-started path with no signal to the caller.

**Graceful Degradation and Error Recovery**: A dead stream falls back to the poll with an immediate re-read, and a permanently closed stream is recreated every 3 s while referenced.

**Idempotent Operations**: `ingestOnce` folds re-delivered and duplicated frames exactly once across all mounted hooks and StrictMode double effects.

**Timeout Handling**: The check spinner is bounded by `CHECK_SAFETY_MS`, but neither request has a client timeout.

**Resource Efficiency**: One ref-counted connection per client, the poll gated off while streaming, and `reconnect` kept as a GET so retry loops never trigger a provider fan-out.

