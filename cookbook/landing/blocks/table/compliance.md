
| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-store-in-platform-resource-files ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-support-keyboard-and-switch-control ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | failed | Accessibility |

- should-follow-wai-aria-authoring-practices passed: the source uses native `<table>`/`<th scope="col">`/`<caption>` markup.
- must-make-user-facing-strings-localizable and should-store-in-platform-resource-files passed: every string comes from the caller via props.
- should-use-dynamic-type-throughout and must-meet-wcag-aa-contrast partial: font size and color come from the `lp-table`/`lp-sr-only` CSS classes in `blocks.css`, so they cannot be confirmed from the component source alone.
- should-separate-ui-logic-and-data partial: the row-width validation (`rows.find`/`throw`) runs inline in the render function rather than as a separate helper.
- must-support-keyboard-and-switch-control failed: the `lp-table-scroll` wrapper scrolls horizontally (`overflow-x: auto`) but the source sets no `tabindex`, `role` or accessible name on it, so a keyboard user cannot scroll a wide table (WCAG 2.1.1, axe `scrollable-region-focusable`).
- must-unit-test-business-logic passed: `packages/web/packages/landing/src/__tests__/table.test.tsx` has one passing test for each of table-001 to table-015, including the exact error text, which bad row is reported, and the empty and ReactNode cases.
