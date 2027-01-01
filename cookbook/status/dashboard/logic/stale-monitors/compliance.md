
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | reliability |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |

**Separation of concerns.** The module owns only the selection rule; rendering, confirmation and deletion live in `StaleMonitorsBanner` and the API client.

**Unit test coverage.** `stale-monitors.test.ts` covers inclusion, the inclusive 7-day boundary, status and missing-onset exclusion, malformed timestamps, DNS neutrality, the status-code detail and sort order.

**Explicit error handling.** A malformed timestamp is handled by an explicit `Number.isFinite` guard rather than an exception or a silent pass-through.

**Data integrity.** A row is offered only on a parseable server-truth `downSince`, so no live monitor can be surfaced for deletion on data the function cannot judge.

**Graceful degradation.** Missing onset, unknown status or empty input yields fewer or no rows, never an error; the banner then renders nothing.

