
| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | failed | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-follow-wai-aria-authoring-practices` is `partial` because the source (`editor-toolbar.tsx`) sets `role="toolbar"` and `aria-label` but does not guard an explicitly empty `ariaLabel`, and the `toolbar` role doesn't fully match the keyboard behavior it implies; `must-support-keyboard-and-switch-control` is `failed` because the source has no focus or keyboard handling at all; `must-make-user-facing-strings-localizable` is `failed` because the default `"Editor toolbar"` string is a literal in the source rather than a localization lookup. `should-separate-ui-logic-and-data` is `passed` because the source is pure layout over props with no business logic; `must-unit-test-business-logic` is `partial`: `editorToolbar.test.tsx` covers vectors 001-005 and 012, and skips 006-011 (006-008 read computed style, which jsdom cannot give without a Tailwind stylesheet; 009-011 need Playwright layout).

