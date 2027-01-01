
| Check | Status | Category |
|-------|--------|----------|
| should-use-dynamic-type-throughout ([adc.guideline.implementing.accessibility.dynamic-type](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9dae85c5-85ff-4dd1-9bc4-5e923452dba8)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | passed | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

The first two rest on the `.lp-wrap` rule in `base.css`: the cap and gutter are expressed in `rem`, so they scale with root font-size / type-size settings on web (the native notes express the gutter as a scaled metric for the same reason), and Wrap renders a plain `div` with no ARIA roles or attributes of its own to misuse. `should-separate-ui-logic-and-data` passes because `Wrap.tsx` itself holds no width/gutter logic at all — it only joins class names — and that logic lives entirely in the `.lp-wrap` CSS rule. `must-unit-test-business-logic` is partial: `deck.test.tsx` covers wrap-001 to 005 and wrap-008, and skips wrap-006 and wrap-007 because the `min()` cap-vs-gutter width and the symmetric auto margins are computed layout, which jsdom does not do; they can only be verified by reading the stylesheet or in a real browser.

