
| Check | Status | Category |
|-------|--------|----------|
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

Statuses rest on `topic-select-hint.tsx`: headline/description sizes use relative Tailwind units but are not verified against OS-level type scaling (should-use-dynamic-type-throughout); the `apt-*` tokens are referenced by name only with no resolved color values in source, so contrast cannot be confirmed (must-meet-wcag-aa-contrast); the headline renders as a plain `<div>` rather than a semantic heading or paragraph element (should-follow-wai-aria-authoring-practices); and the computed headline's English words are literal string fragments in source, not externalized resources (must-make-user-facing-strings-localizable); `TopicSelectHint` is presentation assembled over the `Card` primitive, with only simple string-building (`article`, the headline fallback) and no business logic or data access (should-separate-ui-logic-and-data passed), and `topicSelectHint.test.tsx` covers every vector except topic-select-hint-014, skipped because jsdom loads no Tailwind CSS so computed layout is unavailable (must-unit-test-business-logic partial).

