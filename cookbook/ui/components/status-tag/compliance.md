
| Check | Status | Category |
|---|---|---|
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-follow-wai-aria-authoring-practices` passes because the tag is a plain `span` that exposes its status text and hides the decorative dot with `aria-hidden`. `must-meet-wcag-aa-contrast` is partial: the source chooses `apt-*` tokens but states no ratio, which is the open question on `contrast`. `should-separate-ui-logic-and-data` passes: `StatusTag` only maps a tone to classes through `cva` and renders a `span`, with class merging delegated to `cn()` and the tone type to `lib/tone`. `must-unit-test-business-logic` is partial: `site-elements-a.test.tsx` covers the dot, the default tone and the tone text colors, but no test asserts the border and tint classes, `data-tone`, `className` merging, the hidden dot or the `neutral` tone's tint-free styling.

