
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | reliability |
| must-stay-quiet-when-idle ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | performance |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |

`should-separate-ui-logic-and-data` passes: the type only reads the process table and a session file and answers questions; deciding what a missing process means is left to the caller. `must-unit-test-business-logic` passes: every vector has a test in `ProcessLivenessTests.swift` (vectors 008 to 017 are the conformance additions, with the identity vector run against real copies of `sleep`); the pid scan, the directory read and the terminal-device test beyond those vectors need a kernel record and are left to integration checks. `must-degrade-gracefully` passes: every kernel failure becomes nil or a skipped process and a bad scan is told apart from an empty one. `must-stay-quiet-when-idle` passes: the scan is user-only, the cheaper kernel path runs first and the real-path lookup is limited to `claude` processes. `should-return-typed-errors` is partial: failures are returned as nil or skipped, which callers must read correctly, and nothing is logged.

