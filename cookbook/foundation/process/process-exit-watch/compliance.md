
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | reliability |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | reliability |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | best-practices |

`should-separate-ui-logic-and-data` passes: the type only watches an exit and ends a process; collecting output and deciding what a timeout means belong to `CommandRunner` and the callers. `must-unit-test-business-logic` is partial: `ProcessExitWatchConformanceTests.swift` covers vectors 002 to 008, 010 and 011; vectors 001 (a failed precondition ends the test process), 009 (no portable setup makes a process survive SIGKILL) and 012 (an inspection of the public interface) are skipped. `must-leave-consistent-state-on-timeout` passes: every wait takes a timeout and the stop sequence is bounded at two graces. `should-fail-gracefully-in-production-loudly-in-debug` is partial: it works around the lost wake-up and reports an unkillable process, but concurrent waiters are not handled (the open question on `concurrent-waiters`). `should-return-typed-errors` passes: an unkillable process is returned as false, and a caller error is a precondition.

