
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| must-paginate-collection-endpoints ([adc.guideline.implementing.networking.pagination](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/49acdf9f-e4cb-4492-a620-809438eefb37)) | passed | Access Patterns |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |

`should-separate-ui-logic-and-data` passes: `facts.ts` is documented as "the only file
in `src/board/` that orchestrates the reads," and every other file
(`derive.ts`, `derive-problems.ts`, `derive-activity.ts`, `ownership.ts`,
`target-key.ts`) is a pure function of already-read facts with no IO of
its own; `reconcile.ts` composes the read, the fold, and the write as
three distinct calls rather than interleaving them. `must-unit-test-business-logic`
passes: the eight source files are covered by at least fifteen dedicated
test files (`board-target-key.test.ts`, `board-ownership.test.ts`,
`board-deploy.test.ts`, `board-endpoint.test.ts`, `board-errors.test.ts`,
`board-monitoring.test.ts`, `board-regressions.test.ts`,
`board-activity.test.ts`, `board-activity-page.test.ts`,
`board-facts.test.ts`, among others), including a dedicated purity/deep-equal
assertion and dozens of numbered regression cases each pinned to a specific
prior defect. `should-make-operations-safe-to-repeat` passes: `reconcileBoardLedger`'s own
doc comment states plainly that it is "safe to call on every mutation: it
is idempotent and derives from the DB, so calling it twice resolves nothing
the second time" — the exact property this check requires of a retriable
write operation. `must-paginate-collection-endpoints` passes: `pageActivity` implements
cursor-based pagination over the Activity feed with an explicit
`(atMs, id)` cursor, a `nextCursor` that narrows monotonically, and a
documented exhaustion signal (`sourcesExhausted`) distinct from "this page
happened to be empty" — the collection-returning surface this module
contributes (`readActivityPage`/`GET /activity`) does not return an
unbounded list. `must-detect-corrupt-data` passes for the read/write surface these
files own: `boardTargetKey`/`parseBoardTarget` guarantee a total mint-parse
round trip (escaping rather than silently dropping a separator character,
per `target-key.ts`'s own comment), `parseErrorsTarget`/
`parsePlatformHealthTarget` return `null` rather than a wrong answer for a
target that is not theirs, and `deriveBoard`'s purity contract is itself
verified by a deep-equal regression test — corrupt or malformed input
(a legacy four-segment target, an unparseable target) is detected by
returning `null`/being excluded rather than being silently misinterpreted.

