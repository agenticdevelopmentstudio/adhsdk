
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | reliability |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | partial | performance |

`should-separate-ui-logic-and-data` passes: the type only builds the command, its environment and its limit; running, draining and stopping the process belong to `CommandRunner`. `must-unit-test-business-logic` is partial: `ReadOnlyGitConformanceTests.swift` covers every vector except 005 (the five-second timeout needs real time to pass, so it is skipped); `GitContextFingerprintTests` also covers the trimmed and untrimmed forms through its caller. `must-leave-consistent-state-on-timeout` passes with a fixed 5-second limit and a stopped child. `should-return-typed-errors` is partial: failures are surfaced as the empty string by contract, which is lossy by design and cannot tell a failure from empty output. `must-not-block-main-thread` is partial: the call blocks its calling thread for up to 5 seconds and relies on callers to keep it off the main thread.

