
| Check | Status | Category |
|-------|--------|----------|
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |

`must-trap-focus-in-modals` rests on `show()` calling `showWindow(nil)` then
`window.makeKeyAndOrderFront(nil)` before `takeInitialFocus()` runs
(`FloatingChooserPanelController.swift`), guaranteeing the window is
already key when a subclass assigns first responder, and on
`windowDidResignKey`/`close()` tearing the panel
down in a single guarded path on focus loss. No other catalog category
applies: the file renders no text, collects or transmits no data, performs
no moderation-relevant function, and has no user-facing string for
internationalization to check.

`should-separate-ui-logic-and-data` passes because the base class owns only the shared window chrome, the single dismissal path and the pointer-screen positioning, and leaves size, focus-loss policy, initial focus and teardown to subclasses through `contentRect`, `dismissesOnFocusLoss`, `takeInitialFocus()` and `panelWillClose()`. `must-unit-test-business-logic` is `partial`: no test file targets `FloatingChooserPanelController` by name, but its subclasses are tested. `CommandPalette/CommandPaletteCoordinatorTests.swift` (`CommandPaletteWindowDismissalTests`) pins the single dismissal path and the re-entrancy guard (a resign-key mid-close closes once; a later dismissal still closes), and `Extensions/ExtensionPickerWindowControllerTests.swift` pins the content-rect sizing; nothing tests pointer-screen positioning, the window chrome, or the focus-loss policy.

