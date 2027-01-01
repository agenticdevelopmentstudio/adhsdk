
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | platform-compliance |

Statuses rest on: every color coming from the theme palette, with the
help-visible/hidden distinction carried by both icon shape and tint, never
color alone (must-support-platform-theming); the help button being a stock button
control with no override that removes it from the key-view loop or blocks
its default activation (must-support-keyboard-and-switch-control); the fixed accessibility label
never reflecting the toggled visibility state, with no explicit
accessibility-change announcement anywhere in source
(must-fully-support-screen-readers — see Accessibility); the accent/secondary-text
colors carrying no enforced minimum-contrast floor evaluated in this file
(must-meet-wcag-aa-contrast — see Accessibility); and the four accessibility-label/tooltip
strings being set as plain platform string literals with no localization-catalog
reference anywhere in source (must-make-user-facing-strings-localizable,
should-store-in-platform-resource-files — see Localization).

should-separate-ui-logic-and-data is passed: `PanelHostView` only hosts installed content and a help button whose presentation is delegated through a help presenter, with colors from the theme palette and no settings logic. must-unit-test-business-logic is failed: no test in the repository's test targets references `PanelHostView`; the hosted-panel test in `SettingsCardViewsTests.swift` exercises `SettingsPanelViewController.hostingView`, a different type.

