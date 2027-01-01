
| Check | Status | Category |
|-------|--------|----------|
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-fully-support-screen-readers ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-support-full-unicode ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best-practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best-practices |

`should-validate-sanitize-escape-in-order`, `should-follow-wai-aria-authoring-practices`, `should-use-dynamic-type-throughout`, and `must-support-full-unicode` rest on `process-markdown.ts` (a custom rehype-sanitize allowlist run after shiki, remark-rehype's semantic element output, `rem`-based prose CSS, and native JS string handling throughout); `must-fully-support-screen-readers` and `must-meet-wcag-aa-contrast` are `partial` because accessible names for links/images and the full prose color palette depend on the markdown author and on `themes/palettes.ts`, neither of which this component controls. `should-separate-ui-logic-and-data` passes: `MarkdownContent.tsx` is a thin async wrapper that only marshals `content`/`className` into a root `<div>`; parsing, sanitizing, and highlighting all live in the independently testable `process-markdown.ts` pipeline it calls. `must-unit-test-business-logic` passes: `markdownContent.test.tsx` covers all 16 vectors at component level, including markdown-005 and markdown-010, which assert the highlighted block is a `pre.shiki` with token spans.

