
| Check | Status | Category |
|-------|--------|----------|
| must-respect-reduced-motion ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | passed | Accessibility |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Reliability |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |

`must-respect-reduced-motion` is passed: `Reflexes`/`reflexes.ts` gate ambient loop
re-arming on the environment's predicate, tested on both platforms.
`should-return-typed-errors` is passed: `setMood` and `play` validate before
committing and raise a named, message-bearing error rather than failing
silently or corrupting state. `must-unit-test-business-logic` is passed:
`EngineTests.swift` and `engine.test.ts` cover construction,
determinism, frame-rate independence, every command, and the shared-PRNG and
reduced-motion contracts. `should-fail-gracefully-in-production-loudly-in-debug` is partial: the `Scheduler` this
engine ticks first every frame tolerates a non-monotonic `now` and bounds its
catch-up loop, but the saying-list-emptiness path is fatal and uncatchable on
Apple rather than degrading gracefully (see the corresponding Design
Decision). `should-validate-sanitize-escape-in-order` is passed: `setMood` and `play` both check
their string argument against the loader-approved mood/timeline sets before
any state mutation. `should-separate-ui-logic-and-data` is passed: `Engine.swift`/
`engine.ts` hold only the tick/state-machine orchestration and
`Environment.swift`/`env.ts` hold only the injected reduced-motion
predicate (the environment deliberately exposes no clock), with no rendering code in either file — the render path lives
entirely in the sibling render ingredients.

