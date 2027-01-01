
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| must-restore-state-after-interruption ([adc.guideline.implementing.ui.state-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0935bc69-88a9-483e-a3c9-38447d880f45)) | passed | Reliability |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| must-not-log-pii ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |

`should-separate-ui-logic-and-data` passes: each of the 13 store files owns exactly one
port's implementation against the driver, `owned-deploys.ts` owns exactly
one shared predicate, and none of the 14 files contains a route handler,
an HTTP concern, or a monitor-cycle scheduling decision — those live in
sibling modules that import this layer rather than being imported by it.
`must-unit-test-business-logic` passes: the sibling `test/` suite exercises the
last-admin guard (`last-admin-guard.int.test.ts`), the upsert ordering and
minimum/COALESCE rules (`upsert-deployments.test.ts`,
`deploy-upsert-guard.test.ts`), the errors-reconciliation sweep
(`telemetry-errors-store.int.test.ts`), the device-authorization flow
(`device-flow.int.test.ts`), and the group/site/endpoint delete cascade
(`site-delete-purge.int.test.ts`) — each targeting exactly the atomic-guard
or reconciliation behavior that would be easiest to silently regress.
`should-return-typed-errors` passes: every tolerated failure path in this
layer (the not-yet-migrated-table checks, the fail-soft checkpoint and
snapshot, the orphan-reconcile catch) matches a specific, narrow error
signature or is logged before being swallowed — none of the 14 files
contains a bare catch that discards an error with no signal at all.
`must-detect-corrupt-data` passes: every atomic guard in this recipe (last-admin,
device-grant single-use, TOCTOU-safe conditional deletes, webhook-vs-poll
ordering) is expressed as a single SQL statement rather than a
read-then-write pair, so the invariant it protects cannot be violated by
an interleaving of two concurrent calls. `should-make-operations-safe-to-repeat` passes:
`upsertDeployments`, `errorsStore.save`, `recordVercelProdStates`, and
every peer-snapshot/project-meta upsert are all safe to call repeatedly
with the same or updated input, converging on the latest state rather
than accumulating duplicates. `must-restore-state-after-interruption` passes: `peer-store.ts`'s
snapshot table and `observation-store.ts`'s platform-health state exist
specifically so a restarted process recovers the fleet's last-known state
from disk rather than starting blank, mirroring the same pattern the
`status-server-libsql` recipe documents for the schema those tables
belong to. `must-use-platform-secure-storage` passes: `auth-store.ts`, `token-store.ts`, and
`device-store.ts` persist a hash, never a raw secret, with exactly one
documented, time-boxed, single-use exception (`tokenRaw` in
`device-store.ts`, cleared atomically by `consumeApproved`).
`must-not-log-pii` passes: every logged message identified in this recipe's
Logging section names a deployment id, a step name, a file path, or a
row count — never an email, a password hash, a session/API/device-code
hash, or a `tokenRaw` value.

