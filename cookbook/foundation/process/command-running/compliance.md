
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | reliability |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | performance |

`should-separate-ui-logic-and-data` passes: the protocol is the seam, the struct only launches and collects, and what to run and what to do with a result belong to the calling jobs. `must-unit-test-business-logic` passes: `ProcessCommandRunnerTests.swift` covers all 16 vectors, including the empty command, undecodable output, the path lookup and the timed-out `capture` text. `should-return-typed-errors` is partial: every failure is reported rather than thrown or crashed, but launch failure and timeout share status -1 and an undecodable stream becomes an empty string with no signal. `must-leave-consistent-state-on-timeout` passes through the backstop. `must-not-block-main-thread` passes because the blocking work is moved off the cooperative pool.

