
| Check | Status | Category |
|-------|--------|----------|
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | passed | Accessibility |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | partial | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`must-respect-reduced-motion` is grounded in the `prefers-reduced-motion` media query in `flow.css`, which returns the armed state to opacity 1 and no transform (see **must-respect-reduced-motion**); `must-degrade-gracefully` is partial because `Reveal.tsx` always renders the resting state when JavaScript never runs, but constructs a new `IntersectionObserver` unconditionally once armed, with no guard for an environment where the API is undefined (see the **No guard for a missing IntersectionObserver** design decision). should-separate-ui-logic-and-data passes because `Reveal.tsx` owns only observation and armed/revealed class-toggling, leaving the fade-and-lift animation and the reduced-motion override to `flow.css` and rendering children as-is. must-unit-test-business-logic is partial: `flow-conformance.test.tsx` covers reveal-001 to reveal-010 with a stubbed `IntersectionObserver`; reveal-011 (must-respect-reduced-motion) is skipped because it needs a real browser to compute the media query.

