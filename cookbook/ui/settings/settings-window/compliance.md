
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

`must-fully-support-screen-readers` and `must-support-keyboard-and-switch-control` rest on the Accessibility
section's Label requirements and Keyboard/focus bullets (explicit
accessibility labels/descriptions on the navigation control and help button;
ordinary keyboard-focusable AppKit controls). `should-use-dynamic-type-throughout` and
`must-meet-wcag-aa-contrast` are `partial` because the source reads fonts and colors
from the shared theme palette but this file neither asserts nor decides
scaling or contrast itself (see the open question on
minimum-contrast-ratio).
`must-make-user-facing-strings-localizable` and `should-store-in-platform-resource-files` are `failed` because
every user-facing string this file passes to AppKit is a literal, not a
localization key (see Localization).

`should-separate-ui-logic-and-data` passes because `SettingsWindow` owns only window chrome (the toolbar with its back/forward control, panel-title item and help button, and activation) and hands every content concern to `SplitViewController`, the panel list and the panels, with navigation history held in `SettingsNavigationHistory` rather than in the window. `must-unit-test-business-logic` is failed because no test file exercises `SettingsWindow`: the only test that mentions it, `ThemedSplitViewOrientationTests.swift`, builds a `SplitViewController` and never the window controller, and the toolbar, navigation-change callback and activation behavior are untested.

