
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | partial | reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |

**Unit Test Coverage**: `use-board.dom.test.tsx` covers verbatim pass-through, the absence of `localStorage` writes, server-side removal propagating, live-frame refetch, the `stale`, `frozen` and `no-data` verdicts, the fresh-board pass-through, and agreement between `usePortfolioIndicator` and `GlobalPanel` on a stale or wedged board. `board-staleness.test.ts` covers the threshold functions. The initial-load, HTTP-error and retry paths are not asserted by the hook's own tests.

**Separation of Concerns**: Transport sits behind `StatusApiClient`, caching and polling behind React Query, the staleness rules and thresholds in `lib/board-staleness.ts`, and the clock in `useNow`; the hook only composes them and applies the verdict in one place.

**Explicit Error Handling**: HTTP failures throw a descriptive `Error`, parse failures propagate, and both surface through `error` and `reason: "unavailable"`; nothing is swallowed.

**Graceful Degradation**: When the stream is down the poll keeps the board current; when the API or the monitor fails the hook degrades to `board: null` with a cause instead of showing a retained verdict as current.

**Timeout Handling**: The hook sets no request timeout. A hung read does not leave a stale verdict on screen because the verdict is clock-driven, but the request itself is bounded only by the transport or a later cancel.

**Data Integrity**: The three clock fields are checked and fail closed, but the rest of the response body is cast to `Board` without runtime validation; shape conformance relies on the server contract and the compile-time drift guard in `board-types-parity.test.ts`.

