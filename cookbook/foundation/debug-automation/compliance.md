
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Notes: should-separate-ui-logic-and-data passes because each of the four files owns
exactly one concern — the launch-argument/defaults primitive
(`DebugLaunchSwitch`), the app-activation gate
(`NSApplication+QuietActivation`), the window-level and test-host-detection
primitives (`NSWindow+TestHostVisibility`), and the single combined decision
(`QuietWindowPresentation`) — with `QuietWindowPresentation` composing the
other three rather than any one file duplicating another's logic.
must-unit-test-business-logic passes because `DebugLaunchSwitchTests.swift` and
`QuietWindowPresentationTests.swift` directly exercise both branches of
`isOn(defaults:)`, both branches of `resolve(isTestHost:defaults:)`, the
live `isEnabled` read, and the observable effect of
`makeKeyAndOrderFrontQuietly()` on a real `NSWindow`.

