
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | passed | Accessibility |
| must-hold-60-fps ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | passed | Performance |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | partial | Performance |

`should-separate-ui-logic-and-data` is passed: colour parsing/resolution (`color.ts`),
the DOM/animation engine (`lens.ts`), and the React binding
(`useTextLens.ts`) are three separate modules with a one-directional import
graph (`useTextLens.ts` → `lens.ts` → `color.ts`) and no circular
dependency. `must-unit-test-business-logic` is passed: every conformance vector (text-lens-001 to
026) has a passing test across `color.test.ts`, `lens.test.ts` and
`useTextLens.test.tsx`. `should-return-typed-errors` is
passed: `resolveColor` and `resolveRamp` both throw descriptive, traceable
`Error` messages naming the offending value rather than silently falling
back or swallowing bad input. `must-respect-reduced-motion` is passed:
`respectReducedMotion` defaults to `true` and gates every scheduled frame
behind the `prefers-reduced-motion` media query. `must-hold-60-fps` is
passed: the sweep is driven entirely by `requestAnimationFrame`, one frame
scheduled per callback, so it tracks the display's own refresh rate rather
than a fixed-interval timer. `must-not-block-main-thread` is partial: `apply()`
iterates and writes three inline styles to every measured character span,
on the main thread, once per animation frame, with no windowing or upper
bound on character count — a very long line of split text costs
proportionally more per-frame main-thread work, and the source has no
mechanism to limit or virtualize it.

