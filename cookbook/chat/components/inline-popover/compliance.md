
| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | failed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | failed | Security |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | partial | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

The toggle is a native `button` (must-support-keyboard-and-switch-control: passed), but `aria-hidden` on the root hides the button itself when closed and the fixed `aria-label="Toggle details"` never incorporates the visible title (should-follow-wai-aria-authoring-practices: failed; must-fully-support-screen-readers: partial); `href={link.url}` is passed to the anchor with no scheme check, so a `javascript:` URL would execute (should-validate-sanitize-escape-in-order: failed); and the hardcoded `aria-label="Toggle details"` string is not externalized even though `data.title`/`data.description`/`data.links` are caller-supplied and already externalizable (should-store-in-platform-resource-files: partial). `should-separate-ui-logic-and-data` passes because the component holds only its own open/closed toggle state and renders `data` as-is, with no data access or business rule of its own; `must-unit-test-business-logic` passes because `InlinePopover.test.tsx` covers all 18 conformance vectors.

