
| Check | Status | Category |
|-------|--------|----------|
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-restore-state-after-interruption ([adc.guideline.implementing.ui.state-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0935bc69-88a9-483e-a3c9-38447d880f45)) | passed | Reliability |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-support-keyboard-and-switch-control` and `must-trap-focus-in-modals` rest on the `windowBecameKey`/`focusInput()` first-responder handling that puts the composer in the key chain without requiring a pointer; `must-restore-state-after-interruption` rests on `setFrameUsingName(_:)` restoring the saved frame and centering as a fallback; `should-store-in-platform-resource-files` is `partial` because `ChatWindowConfiguration.backdropToggleTitle` defaults to the hardcoded English literal `"Background animation"` (see Localization) even though every other user-facing string is host-supplied. should-separate-ui-logic-and-data passes because `ChatWindowController` delegates appearance state to `ChatWindowAppearanceController` and layout to `ChatContentViewController`/`ChatContainerView`, keeping only window-lifecycle plumbing (frame autosave, first-responder focus) in the controller itself, and must-unit-test-business-logic passes because `ChatWindowTests.swift` exercises frame namespacing, theme-scope propagation, and the backdrop switch's conditional presence with meaningful assertions.

