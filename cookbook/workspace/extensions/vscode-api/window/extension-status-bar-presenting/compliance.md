
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-separate-ui-logic-and-data` passes because the file declares only an interface and two plain value types — no AppKit import, no rendering code, no persistence, and no networking of any kind (see Overview and the Behavioral Requirements' repeated "MUST NOT" bounds on what this type carries). `must-unit-test-business-logic` passes because, while a protocol has no test target of its own to instantiate directly, its full observable contract — put-or-refresh semantics, no-coalescing commits, never-called-for-hidden-or-disposed, remove-tolerates-unknown-id, fixed-identity-fields, and color-flat-string — is exercised end to end through `MainThreadWindowStatusBarTests.swift`'s `RecordingStatusBarPresenter` double, cited directly in Conformance Test Vectors 001–010.

