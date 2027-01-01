
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | reliability |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | partial | reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | reliability |

The module passes should-separate-ui-logic-and-data: it is only an adapter and formatter, with matching delegated to the shared engine and rendering left to the components. `auto-configure.test.ts` covers the port projection, the opt-out fold, the match-only guarantee, result flattening and both detail blocks at, below and above the line limit, so must-unit-test-business-logic passes. should-return-typed-errors passes because the missing-client case throws a named error and port errors propagate unchanged. should-fail-gracefully-in-production-loudly-in-debug passes because one project's failure is recorded in `skipped` and the batch continues. must-leave-consistent-state-on-timeout is partial: no timeout or cancellation exists here, and a hung request is bounded only by the client transport. must-detect-corrupt-data is partial: a run plans against a snapshot taken at its start and does not coordinate with concurrent runs. The caller's `addingRef` guard serializes runs within one platform panel, and the backend is the final arbiter across panels and sessions.

