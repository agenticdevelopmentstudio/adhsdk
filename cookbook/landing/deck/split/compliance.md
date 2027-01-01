
| Check | Status | Category |
|-------|--------|----------|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-support-rtl-languages ([adc.guideline.implementing.internationalization.rtl-support](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4cb7c242-3ade-4d59-9c74-67c1d5f9c107)) | partial | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

Statuses rest on `Split.tsx` rendering a bare `<div>` with no ARIA role or attributes (should-follow-wai-aria-authoring-practices), and on `css/base.css` defining the two-column grid with no explicit `direction` override, which gives native RTL mirroring but is covered by vector split-006, which is defined but not yet implemented (must-support-rtl-languages). `should-separate-ui-logic-and-data` passes because `Split.tsx` is pure presentation, with all layout values living in CSS rather than the component. `must-unit-test-business-logic` is partial because `split.test.tsx` in the landing package covers split-001 to split-011 except split-006 (RTL column mirroring), which is skipped because it needs real layout that jsdom does not compute.

