
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| must-degrade-gracefully ([adc.guideline.implementing.networking.offline-and-connectivity](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/67c59594-a5dc-46f2-aa61-3436921294c7)) | partial | Reliability |
| must-require-tls-1-2-minimum ([adc.guideline.implementing.security.transport-security](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/5b026378-d418-406a-9aab-6e3f043901af)) | partial | Security |

`should-separate-ui-logic-and-data` passes: `APITransport` (the value type),
`DaemonContract` (the daemon's contract and constants), and
`TransportResolver` (the decision actor) each own exactly one responsibility,
and none reaches into another's internals. `should-return-typed-errors` is
partial: the production probe folds every failure mode (refused connection,
DNS failure, timeout, non-200) into the same `false`/`.direct` outcome with
no distinguishable error surfaced to the caller (see
probe-failure-collapses-to-false). `must-unit-test-business-logic` is partial: all three
files are covered directly by `TransportResolverTests.swift`,
`DaemonTransportTests.swift`, and `DirectTransportTests.swift`, including
both hermetic (injected probe) and semi-hermetic (`MockDaemonServer`,
`StubURLProtocol`) paths, but no test covers daemon-session-is-ephemeral,
the production probe's configuration, `default-probe-timeout` (a refused
connection never reaches the timeout), non-200 responses, the
port-validation open question or the concurrent-resolve open question. `should-fail-gracefully-in-production-loudly-in-debug` passes: Direct is a documented,
guaranteed fallback, and a daemon probe failure never blocks `ADHClient`
construction. `must-degrade-gracefully` is partial: the daemon-down path
degrades cleanly to Direct, but the concurrent-`resolve()` race and the
unvalidated `port` crash (both under Edge Cases) are unresolved, undegraded
failure modes. `must-require-tls-1-2-minimum` is partial: the Direct path is always
HTTPS, but the Daemon path is plain HTTP — acceptable only because it is
restricted to `127.0.0.1` loopback traffic that never leaves the device (see
Privacy), a distinction this check does not itself encode.

