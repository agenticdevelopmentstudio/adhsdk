
| Check | Status | Category |
|-------|--------|----------|
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | partial | Reliability |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Reliability |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

`should-return-typed-errors` is partial: an unmixable color pair degrades
explicitly to a snap (handled), but an unknown ease name and a malformed
same-kind path both crash/throw uncaught rather than surfacing a catchable,
documented error (see **tween-ease-resolution-fails-closed** and the
malformed-path edge case). `must-degrade-gracefully` is partial for the same
reason, mirrored: recognized-but-unmixable color/path pairs degrade to a snap,
but an unrecognized ease name or malformed path grammar does not degrade —
it fails hard. `should-fail-gracefully-in-production-loudly-in-debug` is partial because the Scheduler's
1000-iteration catch-up guard protects both platforms equally, but the
one-shot stale-time clamp that bounds a long-stopped reflex chain's replay
exists only on Apple (see the corresponding Design Decision). `must-unit-test-business-logic`
is partial: the web suite (`conformance.test.ts`, one test per vector, covering
`Channels` too) passes 31 of 32 vectors; aer-032 (`ChannelValue` JSON codec) is
Apple-only and skipped on the web.

