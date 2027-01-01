
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | reliability |

**Separation of concerns.** The module does storage cleanup only. It has no React, rendering or network code, and the board decides when to call it.

**Unit test coverage.** `retired-storage.test.ts` covers removing the retired key, leaving live keys alone, the empty-storage no-op, a throwing `removeItem`, and the SSR guard.

**Explicit error handling.** Partial. The storage exception is caught by an empty `catch` and not surfaced, which the check forbids in general. The module's doc comment declares it deliberate: a failure leaves a harmless blob and must not break the mount. So the error is handled on purpose rather than lost by accident.

**Graceful degradation.** Missing `window` and denied storage both become silent no-ops instead of crashes.

**Idempotent operations.** Repeated calls, and calls from several tabs at once, converge on the same end state because deleting a missing key does nothing.

