
| Check | Status | Category |
|-------|--------|----------|
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | partial | Accessibility |
| must-show-progress-past-200ms ([adc.guideline.implementing.ui.always-show-progress](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/8d52028b-d358-4965-93a1-030fc8405068)) | passed | Performance |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | failed | Best Practices |

Statuses rest on `table-skeleton.tsx`: the root is a `role="status"` region named by the required `label` (must-fully-support-screen-readers, should-follow-wai-aria-authoring-practices passed); the pulse comes from the Skeleton primitive's `animate-pulse` and the component adds no reduced-motion handling of its own (must-respect-reduced-motion partial); the component shows the table's shape while rows load (must-show-progress-past-200ms passed); it holds no strings, taking its only text from the caller (must-make-user-facing-strings-localizable passed); it is pure presentation over the Skeleton primitive with no data access (should-separate-ui-logic-and-data passed); and no test file beside it or in the UI package exercises it (must-unit-test-business-logic failed).

