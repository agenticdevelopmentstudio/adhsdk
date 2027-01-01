
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | partial | reliability |

Separation of concerns passes: the client only translates the service interface to transport calls and wire coding; rules are the daemon's and the transport is injected. Unit coverage is partial: vectors 001 through 014, 016 and 017 are tested, by `WorkTrackingXPCClientTests` and `WorkTrackingXPCClientConformanceTests` (`WorkTracking/WorkTrackingXPCClientConformanceTests.swift`). Vector 015 is skipped: `WorkTrackingPreferences` holds only a Bool, a `[String]` and an Int, so no value of it can fail to encode. Timeout handling is partial: the two calls whose daemon answer is known to stall carry an explicit 15-second wait with the reason documented, but `status()` and `spans(since:limit:)` pass `.none` and leave the wait to the transport, which may be unbounded. Retry with backoff is not checked: the client never retries by design (`retries: 0`), see the no-retry design decision.

