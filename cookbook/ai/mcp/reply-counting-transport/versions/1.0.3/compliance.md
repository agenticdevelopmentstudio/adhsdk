
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-set-connection-and-read-timeouts ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | Access Patterns |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | Reliability |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |

`should-separate-ui-logic-and-data` passes: one small actor does one job, counting owed replies, and leaves serving, transport and the deadline policy to others. `must-set-connection-and-read-timeouts` and `must-leave-consistent-state-on-timeout` pass because the drain takes its deadline from the caller and always returns at it. `must-unit-test-business-logic` passes: `HostMCPServerDrainTests` exercises the end-of-input drain, cancellation and the deadline, and `ReplyCountingTransportConformanceTests` drives a batch, a notification, string and number ids, a throwing wrapped `send`, an unknown cancelled id, `disconnect` with a waiter, and two waiters. `should-return-typed-errors` is partial because unparseable messages are ignored silently and a throwing `send` pays the debt, both deliberate and recorded under Design Decisions.

