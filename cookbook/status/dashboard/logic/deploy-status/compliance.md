
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | reliability |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |

**Separation of concerns.** The module holds only vocabulary and mapping rules. Fetching, storage, demotion timing and display wording live in other modules.

**Unit test coverage.** `deploy-status.test.ts` covers both provider mappers and every `combinedStatus` branch, including the `unknown` precedence. `deploy-status-parity.test.ts` checks the full phase space against the server. `deployStatusInFlight` and `IN_FLIGHT_STATUSES` have no direct test in the given sources.

**Explicit error handling.** No function throws. Unrecognized provider strings map to `"building"` by design, with no log or signal at this layer. That is partial: the claim is bounded downstream by the confirmation window, not here.

**Data integrity.** The parity test keeps the browser and server from interpreting the same phases differently, and `unknown` can never be reported as in progress.

**Graceful degradation.** Unexpected provider values degrade to an in-flight reading that the dashboard later demotes, rather than to a crash or a false verdict.

