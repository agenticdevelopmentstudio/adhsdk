
| Check | Status | Category |
|-------|--------|----------|
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-trap-focus-in-modals ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | best-practices |

must-support-keyboard-and-switch-control passes because Cancel/OK carry the Escape/Return key
equivalents and every other control is a stock, natively keyboard-accessible
`NSPopUpButton`/`NSButton`. must-fully-support-screen-readers is partial: accessibility
identifiers back automation on every control and the SF Symbol images carry
descriptions, but neither popup is associated with its row caption via
`setAccessibilityTitleUIElement` (see **associates-popup-with-row-caption**).
must-trap-focus-in-modals passes on the strength of AppKit's native sheet
presentation and dismissal, which this file does not override.
must-meet-wcag-aa-contrast is partial because colors come entirely from
`ThemeRole` tokens resolved by the shared theme system, whose actual
contrast values are not stated in this file (see Accessibility Options'
Increase Contrast). should-store-in-platform-resource-files is failed because every label
in this file ("Add:",
"Where:", "Left", "Right", "Above", "Below", "Cancel", "OK") is a hardcoded
English literal with no localization key.

`should-separate-ui-logic-and-data` passes because `ComposableTabsAddPaneViewController` only presents the choice of view to add and reports the selection; creating the pane and placing it belong to the arranging controller. `must-unit-test-business-logic` is `partial`: `AddPaneViewControllerConformanceTests.swift` tests every vector except `composable-tabs-add-pane-026`, which is skipped because the `@MainActor` confinement is enforced at build time and has no runtime check to exercise.

