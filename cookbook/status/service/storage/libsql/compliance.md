
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| must-restore-state-after-interruption ([adc.guideline.implementing.ui.state-design](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/0935bc69-88a9-483e-a3c9-38447d880f45)) | passed | Reliability |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | partial | Reliability |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |

`should-separate-ui-logic-and-data` passes: `client.ts` owns the connection lifecycle
(open, tune, checkpoint, migrate) and `schema.ts` owns only the table
shapes; neither file contains a query, a route, or a probe — those live in
sibling modules (`db/config.ts`, `monitor/`, the Hono routes) that import
these two files rather than being imported by them. `must-unit-test-business-logic`
passes: the sibling `test/` suite exercises `migrateDb`'s idempotency
(`migrate-idempotent.int.test.ts`) and pins every shipped migration's hash
(`migrations-immutable.test.ts`); the schema's own constraints
(unique indexes, foreign keys) are exercised indirectly by the integration
tests of the modules that write through them. `should-return-typed-errors`
passes: `openLibsql`'s one validated input throws synchronously with a
specific message, and every unique-index/foreign-key violation propagates
as a rejected promise from the underlying driver — neither file wraps or
swallows a failure anywhere. `must-detect-corrupt-data` passes: seven unique indexes
(`uniq_metrics_service_hour`, `uniq_open_issue_per_target`,
`uniq_site_group_slug`, `uniq_site_group_site_slug`, `uniq_peer_base_url`,
`uniq_error_issue`, `uniq_user_email`/`uniq_user_github`,
`uniq_session_token`, `uniq_api_token_hash`, `uniq_device_code`/`uniq_user_code`)
and six foreign keys enforce the schema's own invariants at the database
layer rather than trusting callers to. `should-make-operations-safe-to-repeat` passes:
`migrateDb` is explicitly designed and tested to be safe to call
repeatedly (migrate-idempotent), and `tuneDbForConcurrency`'s pragmas are
documented as safe to re-apply. `must-restore-state-after-interruption` passes: `peerSnapshots`
and `platformHealthState` exist specifically so a restarted, stateless
serverless process recovers its last-known fleet/platform state from disk
rather than starting blank, per their table comments. `must-leave-consistent-state-on-timeout`
is `partial`: `busy_timeout=5000` bounds how long a second writer waits on
`SQLITE_BUSY` for an embedded file, but neither file applies any
timeout to a remote libsql/Turso connection's network calls — that is left
entirely to the `@libsql/client` driver `drizzle()` wraps, external to
these two files. `must-use-platform-secure-storage` passes: every credential-shaped column
in `sessions`/`apiTokens`/`deviceAuthorizations` stores a sha256 hash, with
`tokenRaw` as the one explicitly time-boxed, single-use, never-listed
exception documented in its own column comment.

