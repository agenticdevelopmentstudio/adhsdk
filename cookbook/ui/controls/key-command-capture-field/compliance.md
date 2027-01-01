
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | Platform Compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | Platform Compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | failed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-search-sdk-before-custom-control` is passed, not failed: the component
deliberately avoids the native `NSTextField` control for the reason recorded
in Design Decisions above (a field editor would eat the chords being
recorded), so the deviation is justified rather than an oversight.
`must-fully-support-screen-readers` is failed because the source implements no
accessibility role, label, or state announcement at all (see Accessibility
above). `must-meet-wcag-aa-contrast` is partial per the open question on
minimum-contrast-ratio in Accessibility above: the actual colors are
theme-resolved at runtime and cannot be checked against a ratio from this
source file alone. No catalog check covers the one-color-only transition
described under Differentiate Without Color in
Accessibility Options above; it is not represented in this table.
`must-make-user-facing-strings-localizable` is failed because of the two unlocalized literals
recorded under Localization above.

`should-separate-ui-logic-and-data` passes because the field only turns key events into `onCapture`, `onCancel` and `onCommit` callbacks and displays a shortcut value; what a captured chord means, and whether it conflicts with another, is decided by the owning panel. `must-unit-test-business-logic` is `partial`: `KeyCommands/KeyCommandCaptureFieldConformanceTests.swift` covers kccf-003 through kccf-034 except kccf-028 (AppKit cannot read back registered cursor rects), kccf-032 (`@MainActor` isolation is enforced at build time) and kccf-033 (the archived-construction refusal calls `fatalError` and cannot be caught), which are skipped.

