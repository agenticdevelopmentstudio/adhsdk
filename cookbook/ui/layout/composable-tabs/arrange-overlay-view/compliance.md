
| Check | Status | Category |
|-------|--------|----------|
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

must-support-keyboard-and-switch-control passes because the Add, Remove, Move, and Done controls
are all standard `NSButton`/`NSPopUpButton` instances that source never
opts out of Tab focus or Space/Return activation for. must-fully-support-screen-readers
passes because every control carries either a visible title, an
`accessibilityDescription` on its image equal to that title, or both.
must-trap-focus-in-modals is partial because this file installs no explicit
first-responder or focus-trapping logic of its own (see **Announce state
changes** under Accessibility for the related gap in surfacing enablement
changes); whether focus is otherwise handled correctly rests on
`ComposableTabsPaneViewController`'s install/remove calls, which are outside
this file. must-meet-wcag-aa-contrast is partial because every color comes from
`SemanticPalette`, whose actual resolved values are not stated in this
source. should-store-in-platform-resource-files is failed because "Add", "Remove", "Move",
and "Done" are hardcoded English literals with no localization key.
Touch-target-size and differentiate-without-color are omitted: the former
does not apply to this pointer/keyboard-driven macOS toolbar (AppKit's
default `.rounded` bezel height is well under the touch-platform threshold
by design, not by defect — the threshold does apply to the touch-platform
translations in Platform Notes), and the latter is not a check defined in
the accessibility compliance catalog, though the same concern is addressed
directly under **Accessibility Options** below.

`should-separate-ui-logic-and-data` passes because `ComposableTabsArrangeOverlayView` only dims a pane and offers Add, Remove and related buttons that call back into the arranging controller, which performs the actions. `must-unit-test-business-logic` is `partial`: `ArrangeOverlayViewConformanceTests.swift` tests every vector except `composable-tabs-arrange-overlay-032`, skipped because selection runs off an app-level event monitor that needs real window-server events, and `composable-tabs-arrange-overlay-033`, skipped because the `@MainActor` confinement is enforced at build time and has no runtime check to exercise.

