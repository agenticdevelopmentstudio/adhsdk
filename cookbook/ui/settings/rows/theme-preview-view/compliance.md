
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | Platform Compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | Platform Compliance |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`keyboard-navigable` and `reduced-motion` are omitted: `ThemePreviewView.swift`
has no `NSControl`, target-action, or interactive element of any kind (see
States/Pressed) and no `NSAnimationContext`/animator proxy or transition of
any kind (see Accessibility Options/Reduce Motion), so neither check applies.
The remaining statuses rest on `ThemePreviewView.swift` itself: every color
and role-styled font is read through `SemanticPalette`/`TerminalAppearance`
role lookups, never a raw literal (the passed checks above); no
`setAccessibilityRole`/`setAccessibilityElement`/label override is set on any
container view, leaving VoiceOver labeling only partially met by AppKit's
default static-text role on each label (`must-fully-support-screen-readers`, partial);
and every visible string is a
literal passed to `NSTextField(labelWithString:)`, never routed through
`NSLocalizedString` (`must-make-user-facing-strings-localizable`, failed).

`must-unit-test-business-logic` is `partial` because `ThemeUITests.swift` (`preview`) constructs a `ThemePreviewView` for a built-in theme, calls `show` with another and asserts only that it has subviews; the rendered sample content is not asserted.

