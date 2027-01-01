
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |

`should-search-sdk-before-custom-control` and `must-fully-support-screen-readers` pass because
`ConditionalView` is a plain `NSView` that relies entirely on AppKit's own
`isHidden` to remove `child` from both the view and accessibility trees;
`should-make-operations-safe-to-repeat` passes via the `hidden != self.isHidden` guard in
`applyVisibility`; `should-separate-ui-logic-and-data` passes because `ConditionalView`
manages only visibility, delegating all appearance and accessibility to
`child`.

`must-unit-test-business-logic` is partial: `EditableTableCardUpdateTests.swift` has one test (`explanationFollowsAConditionalSetting`) that builds a `ConditionalView` around a `UserSetting<Bool>` and asserts the child hides and reopens when the setting flips, but no dedicated `ConditionalViewTests.swift` exists, and the initial-visibility, predicate, constructor-trap and idempotent-visibility paths are untested.

