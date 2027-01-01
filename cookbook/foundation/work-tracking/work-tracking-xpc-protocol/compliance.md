
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |
| must-handle-documented-error-codes ([adc.guideline.implementing.networking.error-responses](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/631b7b61-985a-4f5d-9c44-2cfbfdb9091b)) | partial | access-patterns |

Separation of concerns passes: the file declares selectors and nothing else, with the value types and the sentinel in `WorkTrackingModels.swift` and the calling logic in the client. Unit coverage is partial: `WorkTrackingXPCClientTests` and `WorkTrackingXPCProtocolConformanceTests` (`WorkTracking/WorkTrackingXPCProtocolConformanceTests.swift`) cover every vector except 003, 004 and 010 (daemon-side replies; no daemon implementation of the protocol exists in this repo) and 015 (a static property of the declarations that no runtime check can see). Error response handling is partial: failure is signaled, but without a reason, so the caller cannot tell an unreachable daemon from a refusal or an unreadable reply.

