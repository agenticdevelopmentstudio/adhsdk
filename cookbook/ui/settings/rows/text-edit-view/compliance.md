
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | Platform Compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | Platform Compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-search-sdk-before-custom-control` and `platform-design-languages` rest on the
text field being the platform's unmodified native text field with its
default bezel styling; `must-support-keyboard-and-switch-control` rests on the field's inherited,
unmodified native tab order (no custom key handling in source); `screen-
reader-support` rests on every editable field taking the label as its
accessible title (see Accessibility's Label requirements above);
`should-make-operations-safe-to-repeat` rests on skips-redundant-commits's equality check
before writing to the view model's committed value; `should-separate-ui-logic-and-data`
rests on the view holding no persistence or business logic of its own —
commits pass straight through to the caller-supplied view model's committed
value.

`must-unit-test-business-logic` is `partial` because `RecordFieldRefreshTests.swift` constructs `TextEditView` rows and asserts that a refresh shows a changed stored value, that a refresh leaves an in-progress edit alone and that a revert discards it, and `ConfigurationContributionPointTests.swift` counts it in the hierarchy; there is no dedicated test file and theming, placeholder restyling and the commit path are not asserted directly.

