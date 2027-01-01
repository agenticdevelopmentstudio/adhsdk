
| Check | Status | Category |
|-------|--------|----------|
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | failed | Accessibility |
| should-follow-wai-aria-authoring-practices ([adc.guideline.implementing.accessibility.accessibility](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/3d970d6a-2d71-48f3-9f84-69c1d823d6e8)) | partial | Accessibility |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

The source applies Tailwind's `animate-pulse` unconditionally with no `prefers-reduced-motion` handling (must-respect-reduced-motion: failed), and assigns no ARIA role or `aria-hidden` of its own, relying on the consumer for the aria-hidden/aria-busy contract described in **aria-hidden-while-loading** (should-follow-wai-aria-authoring-practices: partial). `should-separate-ui-logic-and-data` passes because `skeleton.tsx` is a pure presentational div with no business logic, and `must-unit-test-business-logic` is partial: `skeleton.test.tsx` covers 7 of 9 vectors; skeleton-006 (keyframe contents) and skeleton-007 (reduced-motion computed animation) are skipped because jsdom does not resolve Tailwind keyframes or media queries.

