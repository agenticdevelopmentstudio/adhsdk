
| Check | Status | Category |
|-------|--------|----------|
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

Statuses rest on `Transcript.tsx`: `tabIndex={0}` plus `role="region"`/`aria-label={label}` give the container keyboard access and a named landmark (must-support-keyboard-and-switch-control, should-follow-wai-aria-authoring-practices passed); the `label = 'Conversation transcript'` default parameter is an English literal hardcoded in source rather than sourced from a localization resource (must-make-user-facing-strings-localizable failed), while the `label` prop itself does accept a host-supplied localized string (should-store-in-platform-resource-files partial). `should-separate-ui-logic-and-data` passes because the component renders over props and delegates scroll behavior to `useScrollToBottom`, and `must-unit-test-business-logic` is partial: `Transcript.test.tsx` covers 29 of 31 vectors; transcript-027 (fade anchors to the viewport) and transcript-028 (fade restores on scroll) are skipped because they depend on CSS mask compositing that jsdom cannot render.

