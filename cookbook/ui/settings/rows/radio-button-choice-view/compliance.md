
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | platform-compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

`should-search-sdk-before-custom-control` and `platform-design-languages` pass because every
control is a stock AppKit `NSButton`/`NSTextField`; `must-support-keyboard-and-switch-control` is
`partial` because source sets no explicit key-view-loop or Full Keyboard
Access handling of its own (only AppKit's default `NSControl` tab behavior);
`should-follow-wai-aria-authoring-practices` stays `partial` because Accessibility documents that
source implements no accessibility group linkage between the heading label
and the radio buttons beneath it (see Label requirements);
`should-make-operations-safe-to-repeat` passes on `skips-redundant-commits`; and
`should-separate-ui-logic-and-data` passes because Behavioral Requirements now state
platform-neutral behavior, with the AppKit-specific mechanics confined to
Platform Notes.

No test in the repository's test targets constructs `RadioButtonChoiceView`, so `must-unit-test-business-logic` is `failed`: a search of `AgenticDeveloperHubSDKMacOSTests` and the other test targets for the type name finds nothing.

