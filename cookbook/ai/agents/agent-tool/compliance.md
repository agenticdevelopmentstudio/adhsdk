
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | best-practices |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | failed | reliability |

The contract types, the error type and the remote client are separate, and the transport and the host are injected or out of scope, so separation of concerns passes. Unit tests (the `RemoteAgentTools` suite) cover load, run, failure replies and a malformed list, but not a missing name, defaults for omitted fields, the event-stream reply, or the `AgentToolError` and `ToolPermission` types directly, so coverage is partial. Errors are thrown with typed cases and the host's message, and invalid argument JSON is refused with `invalidArguments` rather than sent (`remote-arguments-fallback`), but a missing or unknown `permission` is silently mapped to `auto` instead of being surfaced, so error handling is partial. The client sets no timeout and leaves it entirely to the transport, so timeout handling is failed.

