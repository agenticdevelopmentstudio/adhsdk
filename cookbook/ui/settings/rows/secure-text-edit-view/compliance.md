
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| [adc.guideline.implementing.ui.platform-design-languages](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3741ed5e-0b67-48f2-b227-36ae152c0f4b) | passed | platform-compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | best-practices |

`should-search-sdk-before-custom-control` and `platform-design-languages` rest on
`textField` being an unmodified `NSSecureTextField` with AppKit's default
bezel styling (**masks-entry-with-secure-field**) and the accessory buttons
being standard borderless `NSButton`s with SF Symbols; `must-support-keyboard-and-switch-control`,
`should-make-operations-safe-to-repeat`, and `should-separate-ui-logic-and-data` rest on behavior that
is `TextEditView`'s concern and out of this ingredient's scope (the field's
inherited, unmodified `NSControl` tab order, **skips-redundant-commits**,
and the view holding no persistence or business logic of its own); `screen-
reader-support` is `passed` because both fields are titled by `label`
(**titles-fields-with-label**) and both image-only buttons carry
accessibility labels (**labels-accessory-buttons**) — see Accessibility
above; `must-meet-wcag-aa-contrast` is
`partial` because the inherited placeholder-text color clears only a 1.6:1
floor against WCAG's 4.5:1 threshold (see
design-decisions ([adhsdk.ingredient.ui.settings.rows.text-edit-view](cookbook:c1787e74-2485-4d7b-a219-feb4c07cf97c))).

`must-unit-test-business-logic` stays `failed` until a test run confirms it. Tests exist: `SecureTextEditViewTests.swift` in `AgenticDeveloperHubSDKMacOSTests` constructs `SecureTextEditView` over an in-memory setting and a private pasteboard and is written to assert vectors 008–020, 022 and 023: the dots, the eye and its labels, copy in either state, copy disabled while empty, the key-view order, each re-obscure rule, commits in either state (the row's own commit leaving it shown), and a new row starting obscured. Vectors 021 (layout) and 024 (field titles) are not asserted there; the inherited text-row paths are covered by `RecordFieldRefreshTests.swift` for `TextEditView`.

