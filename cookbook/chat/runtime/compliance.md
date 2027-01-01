
| Check | Status | Category |
|-------|--------|----------|
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Reliability |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | partial | Reliability |

`should-return-typed-errors` is partial: `submitMessage` and `respondToWidget`
surface backend failures as an `error` update and a re-thrown rejection, but
an `inboundEvents` iterator rejection is surfaced once and then the event
loop halts permanently with no further signal (see the event-loop recovery Design Decision).
`should-separate-ui-logic-and-data` is partial: `DefaultOrchestrator` (view-model state),
`InMemoryPermissionStore` (permission memory), and `ScriptedBackend` (test
transport) each own exactly one responsibility behind the `Backend`/
`PermissionStore` interfaces, and `DefaultOrchestrator` never reaches into
either implementation's internals. The gap is that `ChatConfig` accepts hooks and a permission store whose enforcement no component owns (see the open question on hook-and-permission-enforcement). `must-unit-test-business-logic` passes: `scenarios.test.ts` covers ccr-001 through ccr-022 and
`runtimeVectors.test.ts` covers ccr-023 through ccr-039, including the direct
`ScriptedBackend` behaviors (id minting, queue draining, iterator return) and
the `DefaultOrchestrator` lifecycle, failure and rollback paths.
`should-fail-gracefully-in-production-loudly-in-debug` is partial for the same reason as `should-return-typed-errors`:
the scheduler-equivalent here (the event-loop task) has no catch-up or retry
mechanism once its source throws. `must-degrade-gracefully` is partial: known,
recognized failures (a rejected `send`, a rejected `submitWidgetResponse`, an
unrecognized permission/widget id) degrade cleanly to a documented no-op or
error signal, but an unrecovered inbound-stream failure and the
gating/observing hook surface (see the open question on hook-and-permission-enforcement) leave no
degraded-but-functioning path — they leave the runtime either fully working
or silently missing a whole mechanism.

