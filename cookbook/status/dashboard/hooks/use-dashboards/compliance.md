
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | partial | reliability |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |

**Separation of Concerns**: The module holds no presentation and no data shaping. The base path and transport live in the API client, caching and the loading state machine in the shared cache, the message extraction in `errorMessage`, and the rendering in the analytics and errors views.

**Unit Test Coverage**: `use-dashboards.dom.test.tsx` beside the module exercises the poll-interval function, the error-state interval rule, the keep-previous behavior, the request paths, the error messages and focus refetch across all 20 conformance vectors.

**Explicit Error Handling**: A non-ok status, a network rejection and a JSON parse failure each reject the read function and surface through the read's `error`; none is swallowed, and the backend's message is carried when it has one.

**Timeout Handling**: The module sets no timeout and passes no abort signal, so a hung request leaves the read fetching until the browser ends it, though it leaves no inconsistent state behind.

**Graceful Degradation**: A failed refetch keeps the last good body on screen and drops the poll to the settled pace, so a failing backend is neither blanked nor hammered.

