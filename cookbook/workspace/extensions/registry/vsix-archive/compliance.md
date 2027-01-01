
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | Reliability |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Reliability |

`should-separate-ui-logic-and-data` passes: `VSIXArchive` delegates process execution,
draining, and deadline enforcement to `CommandRunner`, and delegates the
actual containment of hostile archive entries to `/usr/bin/ditto`, keeping
its own code to hashing, digest/signature comparison, status interpretation,
and cleanup (`stateless-namespace`, Overview). `must-unit-test-business-logic` passes:
23 test functions across `VSIXArchiveTests.swift` (17) and
`VSIXArchiveContainmentTests.swift` (6) exercise every `verify` outcome —
digest match, mismatch, absent, both signature halves, a real Ed25519
signature, an invalid one, a corrupted one, an unreadable key, an unreadable
signature archive, and ordering between the two checks — and every `expand`
outcome, including the timeout path, the byte-ceiling path, a non-zip
archive, an existing destination, a relative-traversal entry, an
absolute-path entry, and a symlink written through. `should-return-typed-errors`
passes: every failure mode this type detects raises a specific, `Equatable`
`VSIXVerificationError` or `VSIXArchiveError` case rather than returning
`nil` or continuing silently, with the one documented exception —
`try?`-based best-effort cleanup of a partially written `destination` on a
failure path — stated plainly as its own requirement
(`expand-cleanup-is-best-effort`) rather than hidden. `should-validate-sanitize-escape-in-order`
passes: `expand` refuses to let a hostile entry name or a symlink written
through place bytes outside `destination`, treating every archive it
extracts as untrusted input from the internet (`expand-path-traversal-
containment`, `expand-symlink-escape-failure`; `VSIXArchiveContainmentTests`).
`must-detect-corrupt-data` passes: `verify` checks the archive's digest and signature
against what the registry published before any caller treats the bytes as
authentic, and every case is `Equatable` so a mismatch is detected and
reported rather than assumed away. `must-leave-consistent-state-on-timeout` passes: both the
`timeout` and `byteCeiling` limits leave `destination` in a consistent
state — removed, never partially written — when either fires
(`expand-timeout-cleanup`, `expand-abort-cleanup`). `should-fail-gracefully-in-production-loudly-in-debug` is
partial: the type does handle a hostile or malformed archive without
crashing (a non-zip file, a zip bomb, a traversing or symlinked entry all
throw or fail cleanly), but concurrent calls to `expand` sharing the same
`destination` are not guarded against, which is recorded as a pending design
decision (`concurrent-access`).

