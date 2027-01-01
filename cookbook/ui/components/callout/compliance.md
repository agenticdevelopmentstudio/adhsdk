
| Check | Status | Category |
|---|---|---|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-meet-wcag-aa-contrast ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |

`should-separate-ui-logic-and-data` passes: `Callout` only maps a tone to classes through `cva` and to an icon through a lookup table, and delegates class merging to `cn()` from `../lib/utils`. `must-unit-test-business-logic` is partial: the `Callout` block in `site-elements-a.test.tsx` covers title and body, the default tone, all three tones and `className` merging, but not the empty title and body cases, the icon glyphs, `data-tone` or `calloutVariants`. `should-follow-wai-aria-authoring-practices` is partial: the root is a plain `div` with no role, which adds no misleading semantics, but the tone is not exposed to assistive technology (see the open question on `tone-announcement`). `must-meet-wcag-aa-contrast` is partial: the tokens are not measured in the source (see the open question on `contrast`).

