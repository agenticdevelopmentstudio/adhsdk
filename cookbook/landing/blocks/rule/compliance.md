
| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

- should-follow-wai-aria-authoring-practices passed: the source renders `<dl>`/`<dt>`/`<dd>` directly (`packages/web/packages/landing/src/blocks/Rule.tsx`).
- should-use-dynamic-type-throughout partial: the web CSS (`packages/web/packages/landing/src/css/blocks.css`) sizes `dt`/`dd` in `rem` units, which scale with the root font size. The Platform Notes now give native text-scaling guidance, but no native port exists to verify it.
- must-make-user-facing-strings-localizable passed: `term` and `detail` are supplied entirely by the caller, with no string literals in `Rule.tsx`.
- should-separate-ui-logic-and-data passed: `Rule.tsx` is a trivial pure-presentation mapping of `steps` to `dt`/`dd` pairs with no logic of its own.
- must-unit-test-business-logic partial: `packages/web/packages/landing/src/__tests__/blocks-argument.test.tsx` covers rule-001 to rule-009 with passing tests. rule-010 is skipped because it describes a missing `steps` value, which the typed web source cannot receive.
