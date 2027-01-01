
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | Platform Compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | Platform Compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | partial | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-search-sdk-before-custom-control` and `platform-design-languages` pass because the
component defers entirely to `PopupMenuChoiceView`'s and `ThemePreviewView`'s
own native-control choices rather than introducing new UI of its own.
`must-support-keyboard-and-switch-control` and `must-fully-support-screen-readers` are `partial`: this file
adds no keyboard or screen-reader behavior of its own, inheriting the
popup's own inherited `NSPopUpButton` navigation and its already-linked
accessible name from `PopupMenuChoiceView.swift` (see
[adhsdk.ingredient.ui.settings.rows.popup-menu-choice-view](cookbook:3a3e4da0-e900-4281-a19c-e29cbd34cbab)), but the popup's visible
title is the unlocalized `"Theme"` default this file cannot override (see
Localization) and the row itself offers no disable path (see States,
Disabled), so this file's own compliance can't be called a full pass.
`should-make-operations-safe-to-repeat` is `partial` for the same reason: it holds only
because `ThemeManager.reload()`'s `theme != currentTheme` guard
(`ThemeManager.swift`) makes repeated selections of the same theme a
no-op for the preview (see Edge Cases) — a property of `ThemeManager`, not
of anything `ThemePickerView.swift` itself guarantees. `should-separate-ui-logic-and-data`
passes because the preview refresh path is fully decoupled from the
selection commit path (see Design Decisions).

`must-unit-test-business-logic` is `partial` because `ThemeUITests.swift` (`picker`) constructs a `ThemePickerView` and asserts only that it has subviews; selection, preview coupling and persistence are not asserted.

