
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | platform-compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-search-sdk-before-custom-control`, `platform-design-languages`, `must-support-keyboard-and-switch-control`,
`should-make-operations-safe-to-repeat`, and `should-separate-ui-logic-and-data` rest on the source's use
of a stock `NSTextField`'s own keyboard-and-focus behavior, its
skips-redundant-commits guard, and its single-responsibility split between the
generic view and the `SettingsNumberValue` parsing contract; `must-fully-support-screen-readers`
is `partial` because `setAccessibilityTitleUIElement` gives the field a
spoken name, but an unparseable-text revert (**reverts-on-unparseable-text**)
changes `textField.stringValue` with no explicit `NSAccessibility` announcement
in source, so whether VoiceOver notices the reverted value while the field is
focused is left to AppKit's own, unverified-in-source, default behavior.

`must-unit-test-business-logic` is `partial` because `ConfigurationContributionPointTests.swift` constructs `NumberFieldView` for both `Int` and `Double`, commits typed text, asserts a `maximum` clamp with the field text rewritten to the clamped value, and asserts that non-numeric text reverts the field; there is no dedicated test file and layout, theming and external-change resync are not asserted.

