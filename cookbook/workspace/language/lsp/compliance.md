
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-retry-transient-failures ([adc.guideline.implementing.networking.retry-and-resilience](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/cef41f52-bfc6-4ff0-bb67-eb52521c7391)) | passed | Reliability |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | Reliability |
| must-use-platform-secure-storage ([adc.guideline.implementing.security.secure-storage](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/926dff1a-dc12-46a4-b8c1-bdedbc142afd)) | passed | Security |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |

`should-separate-ui-logic-and-data` **passed**: each of the eight files owns one
concern — process/transport (`LanguageServerChannel`), one server's
lifecycle (`LanguageServerSession`), fleet reconciliation
(`LanguageServerRegistry`), per-session document forwarding
(`DocumentSyncPipeline`), workspace-scope/replay coordination
(`LanguageServerDocumentSync`), diagnostics aggregation (`DiagnosticStore`),
and configuration/settings shape (`LanguageServerConfiguration`,
`LanguageServerSettings`) — with dependencies pointing one way, from session
up through registry and document sync. `must-unit-test-business-logic` **passed**:
every file has a dedicated test file (`DiagnosticStoreTests`,
`LanguageServerSessionTests`, `LanguageServerSessionRaceTests`,
`LanguageServerRegistryTests`, `LanguageServerDocumentSyncTests`,
`LanguageServerDocumentSyncScopeTests`,
`FakeLanguageServerSessionFidelityTests`) covering ordering, concurrency,
and failure paths, not just the happy path. `should-return-typed-errors`
**passed**: every failure path surfaces a typed `LanguageServerSessionError`/`LanguageServerFailure`
or is logged with an explicit level (debug for `.notRunning`, error
otherwise) — no path silently swallows a primary operation's failure.
`should-retry-transient-failures` **passed**: `start()`'s join-in-flight behavior, the
first-cause-wins failure diagnosis, and `reconcile`'s diff-and-replace
model all exist specifically to keep concurrent and transient failures from
corrupting session or registry state. `must-leave-consistent-state-on-timeout` **passed**: every
teardown step (abandoned-start, outstanding-request, graceful-shutdown,
exit-status) runs under an explicit wall-clock budget rather than waiting
indefinitely. `must-use-platform-secure-storage` **passed**: per-server secrets are declared
`isSecure: true` and routed to the Keychain, never the plain settings
provider. `should-validate-sanitize-escape-in-order` is **partial**: workspace-scope checks
(`isInWorkspaceScope`) validate document paths against the resolved
workspace root, but `LanguageServerConfiguration.command` itself is not
validated to be an absolute path before being handed to the process spawn
(see `command-path-not-validated` above) — an accepted gap in the source,
not a hidden one.

