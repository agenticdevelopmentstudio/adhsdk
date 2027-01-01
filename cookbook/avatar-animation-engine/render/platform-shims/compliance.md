
| Check | Status | Category |
|-------|--------|----------|
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | passed | Performance |
| must-hold-60-fps ([adc.guideline.implementing.ui.animation-motion](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/9f13dbec-cecb-482b-824b-f7d3e341878a)) | partial | Performance |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |

Neither file swallows an error: `CGColor.avatarInk` returns `nil` and
`CGPath.avatarItem` throws, both propagated to the caller rather than
absorbed (should-return-typed-errors). `PlatformShims.swift`'s entire structure
is one file isolating AppKit/UIKit specifics from the rest of the package,
and `svg.ts` isolates DOM/string paint decisions behind one `attrsOf`
function used by both render paths (should-separate-ui-logic-and-data). All operations
in both files are small, synchronous, and O(items) per frame, with no I/O or
network call in the render path (must-not-block-main-thread). This is the render
path for a per-frame, `CADisplayLink`/animation-loop-driven `DisplayList`,
but neither file measures or enforces a per-frame time budget — the
node-reuse design (one `<path>`/layer per id, rewritten rather than rebuilt)
supports a 60fps target without proving it from source alone
(must-hold-60-fps: partial). `must-unit-test-business-logic` is partial (`svg.test.ts` now passes vectors 005-012 and 014, one test each; the Swift-only vectors 001-004 and 013 are skipped on the web):
`RenderTests.swift` exercises the `CGAffineTransform`/`CGColor.avatarInk`/
`CGPath.avatarItem`/`StrokeStyle` bridges and `svg.test.ts` exercises
`svg.ts`'s `createSvgRenderer`/`renderToString` against real engine output,
but no vector covers the host-view lifecycle (`host-visibility-*`,
`main-actor-isolation`), `host-layer-access`, `display-link-creation`, the
recognizer-creation requirements, `pointer-location-*`, `focus-check-*`,
`occlusion-notification-name`, `on-screen-check-*`, `svg-data-id-write-once`,
or `svg-renderer-single-svg-element`. Those depend on a live window or an AppKit/UIKit runtime.
