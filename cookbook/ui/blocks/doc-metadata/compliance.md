
| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | failed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

should-follow-wai-aria-authoring-practices passes because the source renders proper `<dl>`/`<dt>`/`<dd>` elements; must-meet-wcag-aa-contrast is partial because the label and value colors are unresolved theme CSS variables (`--color-text-dim`, `--color-text-secondary`) whose computed ratio the source cannot tell you; should-use-dynamic-type-throughout fails because the source hardcodes a fixed 11px font size (`text-[11px]`) that does not scale with system text-size settings. `should-separate-ui-logic-and-data` passes because `DocMetadata` renders the caller-supplied `fields` with no formatting logic of its own; `must-unit-test-business-logic` passes because `docMetadata.test.tsx` imports `DocMetadata` directly and exercises its behavior with meaningful assertions.

