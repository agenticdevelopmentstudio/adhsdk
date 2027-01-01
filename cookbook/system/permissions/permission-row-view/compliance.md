
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | Platform Compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | partial | Platform Compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-search-sdk-before-custom-control` is `passed` because every element is a stock
`NSButton`/`NSTextField`/`NSImageView`/`NSStackView`; `platform-design-languages`
and `must-meet-wcag-aa-contrast` are `partial` because `buildLayout()` fills and borders
the card with fixed, non-semantic `NSColor.white.withAlphaComponent(...)`
values (see the dark-only Design Decision above and the open question on
contrast) rather than an appearance-adaptive token, so neither HIG
conformance nor a 4.5:1 contrast ratio can be confirmed for every host
background; `must-support-keyboard-and-switch-control` is `passed` because the action button is an
unmodified `NSButton`, which keeps AppKit's native keyboard focus and
activation (see **keyboard-activates-action**).

`should-separate-ui-logic-and-data` is `passed` because `PermissionRowView` only renders one card and reports the action; the status read goes through the injected `PermissionChecking` and the grant flow through the `onAction` callback, so neither is decided inside the view. `must-unit-test-business-logic` is `passed` because `Tests/AgenticDeveloperHubSDKPermissionsUITests/PermissionRowViewTests.swift` exercises the row with a stub checker: the Granted, Not Granted and Unknown labels, the action offered for granted and non-granted rows, the status the action reports, and a refresh cancelled mid-read.

