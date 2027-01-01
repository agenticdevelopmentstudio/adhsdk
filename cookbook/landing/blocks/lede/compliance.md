
| Check | Status | Category |
|-------|--------|----------|
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-tolerate-text-expansion ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| must-support-rtl-languages ([adc.guideline.implementing.internationalization.rtl-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4cb7c242-3ade-4d59-9c74-67c1d5f9c107)) | partial | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

`should-follow-wai-aria-authoring-practices` and `must-tolerate-text-expansion` pass because the source renders a plain `<p>` with no fixed width or overflow rule that would truncate wrapped or RTL text; `should-use-dynamic-type-throughout`, `must-meet-wcag-aa-contrast`, and `must-support-rtl-languages` are partial because the `lp-lede` CSS uses relative `rem`/`ch` units and `--lp-ink-dim`/`--lp-accent-bright` custom properties whose resolved values and RTL behavior this source cannot fully confirm. `should-separate-ui-logic-and-data` passes because the component is a plain `<p>` wrapper over `children`/`className` with no logic of its own; `must-unit-test-business-logic` passes because `Lede.test.tsx` covers lede-001 to lede-011, with the CSS vectors (lede-008, lede-011) asserted against the stylesheet text.

