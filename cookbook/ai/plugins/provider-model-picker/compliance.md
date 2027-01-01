
| Check | Status | Category |
|-------|--------|----------|
| should-search-sdk-before-custom-control ([adc.principle.native-controls](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/dec7cf4a-449b-47fa-9d6e-f7e9376383a7)) | passed | platform-compliance |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | accessibility |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | best-practices |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | internationalization |

`should-search-sdk-before-custom-control` rests on the platform pop-up button and the
model picker control; `must-fully-support-screen-readers` on the popup's label
(**configurable-labels**). `must-support-keyboard-and-switch-control` is `partial`: the popup and
the model row take Tab focus only while the platform's full keyboard
navigation is on. `must-detect-corrupt-data` passes because a provider change never
carries a model id to a provider that does not serve it
(**provider-change-resets-model**) and a stored selection is never rewritten
by the control (**stale-selection-kept**).
`should-separate-ui-logic-and-data` passes because registries sit behind the provider
source and settings are injected. The code exists; `must-unit-test-business-logic` is
`failed` because its tests cover only the popup order, the provider-change
reset and the stored-model display, and `must-make-user-facing-strings-localizable` fails because
the default labels are English literals. Both are recorded as accepted debt
in the Design Decisions.

