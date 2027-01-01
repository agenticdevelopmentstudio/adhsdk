
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | platform-compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

`should-search-sdk-before-custom-control` and `platform-design-languages` pass because the
component defers to `FontChooserButton`'s own use of the system font panel
rather than building a second font browser. `must-support-keyboard-and-switch-control` passes on
`NSButton`'s inherited Tab/Space/Return handling. `must-fully-support-screen-readers` is
`partial`: `button`'s own accessible name (its `title`) is meaningful, but
`FontPickerView.swift` sets no `accessibilityLabel`/`setAccessibilityTitleUIElement`
linking `button` to the row's descriptive `label`, unlike the sibling
`CheckboxView`/`NumberFieldView`/`PopupMenuChoiceView` rows (see Label
requirements under Accessibility). `must-meet-wcag-aa-contrast` is `partial`: the
resolved contrast of the 40%-alpha disabled label cannot be determined
from this file alone (see the open question on minimum-contrast-ratio
under Accessibility).
`should-make-operations-safe-to-repeat` passes because repeated `sync()` calls always
converge to the same observable state (see Edge Cases).
`should-separate-ui-logic-and-data` passes because the component stores no font of its
own beyond its reference to `viewModel`, and delegates all font-resolution
fallback to `FontViewModel.font` (see **delegates-font-resolution-fallback**).
`should-store-in-platform-resource-files` fails because `describe(_:installed:)`
builds its output from hardcoded, unlocalized string fragments (see
Localization).

No test in the repository's test targets constructs `FontPickerView`, so `must-unit-test-business-logic` is `failed`: a search of `AgenticDeveloperHubSDKMacOSTests` and the other test targets for the type name finds nothing. `FontChooserButtonTests.swift` covers only the button this row composes, not the row's binding, resync or dimming.

