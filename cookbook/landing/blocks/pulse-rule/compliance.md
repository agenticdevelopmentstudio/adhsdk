
| Check | Status | Category |
|-------|--------|----------|
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | passed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| must-hold-60-fps ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | passed | Performance |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | passed | Internationalization |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |

Reduced motion passes because `blocks.css` removes the animation and sets opacity 1 under `prefers-reduced-motion: reduce`. Semantic markup is partial: the component renders a native `<hr>`, but it does not mark the decorative line as presentation, which `separator-exposure` records as the source's behavior. Animation frame rate passes because the keyframes change only opacity, which the stylesheet comment identifies as compositor-only. must-make-user-facing-strings-localizable passes because the component renders no text. Separation of concerns passes because `PulseRule.tsx` only emits the element and class while all appearance lives in `blocks.css`. Unit-test coverage passes: `hero-nav.test.tsx` has a passing test for every vector, pulse-rule-001 to pulse-rule-010. The render vectors check the DOM; the stylesheet vectors (pulse-rule-006 to pulse-rule-010) assert the rule text in `blocks.css`, including the `6s` and `0.35` defaults and the `#9a9a9a` fallback, because jsdom computes no animation or gradient.

