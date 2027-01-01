
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | failed | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | failed | Accessibility |

Statuses rest on the source: identity (SVG/pose data) and behavior (this
engine) are cleanly split — no avatar's anatomy or mood names are baked into
`engine.ts`/`arbitration.ts`/`pose.ts` — so should-separate-ui-logic-and-data passes.
`engine.test.ts` is a smoke test of the exported surface; `avatar-behavior.test.tsx` covers all 63 conformance vectors (arbitration, blink, idle ladder, speech, gaze, idle fidget, pose application, speech bubble and morph pass-through) against a recording GSAP fake, so must-unit-test-business-logic is passed.
No file in this source contains a `try`/`catch`, a validation guard on
`Pose`/`Tuning` shape, or a check on MorphSVG point counts, so
should-return-typed-errors fails outright (see **morph-point-count-validation**
and **pose-shape-validation**). Every timer and tween is paired with a
teardown (cleared timeouts/intervals, killed GSAP animations, removed event
listeners) across `arbitration.ts`, `gaze.ts`, `idleLife.ts`, and
`engine.ts`'s own unmount effect, so should-fail-gracefully-in-production-loudly-in-debug passes. Every channel
on `AvatarRig` is optional and every dependent effect checks for its
presence before acting, so an avatar wiring only a subset of channels still
runs without error — must-degrade-gracefully passes. A grep of the whole
package for `matchMedia`/`reduce`/`prefers`/`contrast` finds nothing, while
several loops (breathing, sway, blink, wander) run unconditionally and
indefinitely, so must-respect-reduced-motion fails (see the Accessibility Options
section above). Accessibility categories beyond must-respect-reduced-motion,
internationalization, security, and privacy checks are not listed here
because this engine has no visible surface, no user-facing strings, no
authentication/credential handling, and no data collection for those
categories to apply to (see the Accessibility, Localization, and Privacy
sections above).

