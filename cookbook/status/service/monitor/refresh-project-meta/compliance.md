
| Check | Status | Category |
|-------|--------|----------|
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | passed | Reliability |

`must-unit-test-business-logic` passes: `test/refresh-project-meta.int.test.ts` exercises
both `syncVercelProjectMeta` (five cases: full eviction, chunked upsert/prune,
partial-read no-eviction, unconfigured no-eviction, last-project-deleted
eviction) and `refreshVercelProjectMeta` (fetch-then-evict, and no-token
fail-closed) directly against a real storage instance, covering every branch
this recipe documents. `should-separate-ui-logic-and-data` passes: this file owns exactly
one concern — reconciling `deploy_project_meta`'s Vercel rows against a
snapshot — and delegates fetching to `fetchVercelProductionStates` and token
resolution to `providerConn`, reimplementing neither. `should-return-typed-errors`
passes on its narrow "MUST NOT silently swallow" bar: none of the three
functions contains a `try`/`catch`, so every storage or fetch rejection
propagates intact to the caller rather than being caught and discarded.
`should-make-operations-safe-to-repeat` passes: calling `syncVercelProjectMeta` repeatedly with
the same snapshot converges to, and stays at, the same stored row set — the
upsert's `onConflictDoUpdate` and the eviction's set-diff are both naturally
idempotent per the source's own chunking implementation in `deploy-store.ts`.
`must-detect-corrupt-data` is rated partial, not failed, because within a single,
non-overlapping call the three-step reconcile is internally consistent (the
integration tests confirm the intended upsert/evict outcome every time); the
open question on concurrent-invocation-not-guarded is what keeps it from a full
pass — nothing in this file wraps the upsert, the read-back, and the delete in
one transaction or lock, so two overlapping invocations (this codebase's actual
callers include a periodic monitor cycle and a request-path cache, coordinated
with each other in neither file) could interleave and produce an incorrect
prune list or a lost upsert. `must-degrade-gracefully` passes: a partial
(`ok: false`) or unconfigured read degrades to "upsert what came back (if any),
evict nothing" rather than either crashing or wiping the table on incomplete
information, which is exactly the behavior `no-eviction-attempt-when-not-ok-or-not-configured`
and the partial-read test vector pin.

