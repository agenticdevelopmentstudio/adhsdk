
| Check | Status | Category |
|-------|--------|----------|
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

Keyboard navigation is fully wired via `PickerKeyboardController` and the
search field's `doCommandBy:` delegation, hence passed. Screen-reader support
is partial: `accessibilityID` values are set on the search field and table
for automation, but no explicit `accessibilityLabel` override exists beyond
`NSTextField`'s own text content. Touch-target-size is omitted from this table because it does not
apply to this pointer/keyboard-driven macOS list — the 44×44pt/48×48dp
threshold applies only to the touch-platform translations in Platform
Notes, not to this source. must-meet-wcag-aa-contrast is partial because row and
search-field colors come entirely from AppKit's default system rendering,
whose actual contrast values are not stated in this source.
should-store-in-platform-resource-files is failed because the search field's `"Filter"`
placeholder is a hardcoded English literal with no localization key.

`should-separate-ui-logic-and-data` passes because `BreadcrumbPopoverViewController` only lists, filters and reports the choice of directory entries, delegating key handling to `PickerKeyboardController` and leaving presentation and the crumb strip to `BreadcrumbView`. `must-unit-test-business-logic` is partial: `BreadcrumbPopoverViewControllerTests.swift` has two tests, one on the size the controller asks for and one on the content view not collapsing to its subviews, while filtering, keyboard selection and the selection callback have no test.

