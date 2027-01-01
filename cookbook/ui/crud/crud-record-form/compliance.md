
| Check | Status | Category |
|---|---|---|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-platform-theming ([adc.guideline.implementing.ui.theming](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5cc9773e-78de-493e-891c-2a819baf9b60)) | passed | Platform Compliance |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`must-fully-support-screen-readers` and `must-support-keyboard-and-switch-control` rest on `Field`'s label
wrapping and the native `<label>`/`<input>`/`<button>` elements in
`CrudRecordForm.tsx`. `must-support-platform-theming` rests on `fieldCaptionClass` and the
shared classes drawing every color from `apt-*` tokens (no raw hex).
`must-make-user-facing-strings-localizable` fails because the `Cancel`/`Save`/`Saving…`/`Close`
labels and the required/number/JSON error messages in `CrudRecordForm.tsx` are
literal English strings with no localization call.

`should-separate-ui-logic-and-data` passes because `CrudRecordForm` generates fields from `CrudTableMeta` and hands the validated payload to its `onSubmit`-style callback, while fetching and persistence live in `useCrudResource` and the surrounding page. `must-unit-test-business-logic` passes because `packages/web/packages/crud/src/__tests__/CrudRecordForm.test.tsx` exercises the form's field generation, validation and submit behavior.

