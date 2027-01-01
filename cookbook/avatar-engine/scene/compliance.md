
| Check | Status | Category |
|---|---|---|
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | Performance |
| must-hold-60-fps ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | partial | Performance |

Every failure path in Scene construction, `compose`, and `crop`/`cropList`
(an unknown variant, an unknown crop, an unresolved colour, a missing
late-bound channel, a self-referential ink cycle) raises a typed,
attributable error rather than swallowing it; the one documented exception
is channel-value-type-mismatch-falls-back, a deliberate default rather than
a swallowed error (should-return-typed-errors; see the silent-fallback decision in Design Decisions). Scene delegates path
construction to [adhsdk.ingredient.avatar-engine.path](cookbook:81f8c0bd-ce00-43b3-816e-b63e96baeacc) and matrix arithmetic to
[adhsdk.ingredient.avatar-animation-engine.math](cookbook:471eb7b8-6821-4fd3-ab89-022c56757421), keeping its own responsibility limited to tree
walking, transform composition, and paint/ink resolution
(should-separate-ui-logic-and-data). Both platforms carry a dedicated Scene test
suite (`SceneTests.swift`, `compose.test.ts`) with meaningful per-behavior
assertions covering composition, cropping, channel seeding, and most error
paths (must-unit-test-business-logic: passed). `compose.test.ts` also carries a `conformance vectors` block with one test per vector, 1 to 33, each titled `vector N`; the Apple-only vector 15 wording is exercised on the web through the `body.ink` channel set to `"@body"`, and the traced-to-source vectors (21 to 26 and 28 to 33) build their own scenes or channels to reach the branch. `compose` is a synchronous, O(node-count)-per-call
function with no I/O of any kind (must-not-block-main-thread). This is the hot
per-frame path a `CADisplayLink`/`requestAnimationFrame` loop calls at a
60fps target, but neither source file measures or enforces a time budget
for a single `compose` call, matching [adhsdk.ingredient.avatar-animation-engine.render.platform-shims](cookbook:39f26055-c002-40fe-81e2-74c0f9c9311d)'s own note on
the same subject (must-hold-60-fps: partial).

