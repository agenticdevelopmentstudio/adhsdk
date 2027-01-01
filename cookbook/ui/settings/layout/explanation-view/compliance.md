
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | failed | Accessibility |

Both statuses rest on `ExplanationView.swift`'s reliance on the theme's
`.secondaryText`/`.caption` roles: contrast is partial because
`SemanticPalette` enforces only a 3.0 minimum ratio (see Accessibility
above), and should-use-dynamic-type-throughout fails because
`ThemeTypography+NSFont.swift`'s `nsFont(scaledSize:)` builds fonts through
fixed-point-size calls (`NSFont.systemFont(ofSize:weight:)` or a named-family
lookup at an explicit size) rather than `NSFont.preferredFont(forTextStyle:)`
or any observation of the system's content-size-category setting.

should-separate-ui-logic-and-data is passed: `ExplanationView` only wraps a themed label and exposes `text`, `isHidden` and the visibility callback, leaving colors to the theme and row layout to its container. must-unit-test-business-logic is partial: `EditableTableCardUpdateTests.swift` has a test (`an ExplanationView hidden before it is placed reopens its row when shown`) and `ExtensionsSettingsPanelTests.swift` reads the text of explanations, but no dedicated `ExplanationViewTests.swift` exists and wrapping, sizing and constructor-trap behavior are untested.

