
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | platform-compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | partial | reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`must-support-keyboard-and-switch-control` and `must-fully-support-screen-readers` rest on `toggle` being an
unmodified `NSSwitch`/`NSControl` with `setAccessibilityTitleUIElement` set
(no focus, key-handling, or accessibility-role override anywhere in
source — see **inherits-native-keyboard-focus** and
**links-toggle-accessibility-title**); `should-make-operations-safe-to-repeat` is `partial`
because repeated commits of the same toggle value are a no-op
(**skips-redundant-commits**), but constructing a second observer against
the same `viewModel` is not idempotent — it silently overwrites the prior
`onChange` handler (**claims-sole-onchange-observer**).

`must-unit-test-business-logic` is `partial` because there is no `CheckboxViewTests` file, but `SettingObservingTests.swift` (`testViewModelClosureInitDrivesACheckbox`) constructs a `CheckboxView` and checks its toggle state and write-through to the view model, and `EditableTableCardUpdateTests.swift` and `ConfigurationContributionPointTests.swift` build it inside groups and assert on the resulting hierarchy; the click-to-commit and external-change resync paths are not exercised directly.

