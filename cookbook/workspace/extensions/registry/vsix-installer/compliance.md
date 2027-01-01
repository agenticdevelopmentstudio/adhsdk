
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Security |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | passed | Reliability |

`should-separate-ui-logic-and-data` passes because `VSIXInstaller` delegates every
concern it does not own: byte verification and archive expansion to
`VSIXArchive`, identity-component safety to `ExtensionIdentityComponent`,
destination containment to `ExtensionResourcePath`, engine-range parsing to
`VSCodeEngineRange`, manifest decoding and localization to `ExtensionManifest`
and `ExtensionManifestLocalization`, and the blocking-thread hop to
`BlockingWork` — keeping its own code to ordering those calls and to the
move-and-rollback sequence that is genuinely its own (`registry-install-order`,
Overview). `must-unit-test-business-logic` passes: roughly 40 test functions across
`VSIXInstallerTests.swift`, `VSIXInstallerFileSystemFailureTests.swift`, and
`VSIXRegistryInstallTests.swift` exercise the happy path, every
`VSIXInstallError` case, every hostile-identity shape, both halves of a
move-and-rollback failure, the crash-recovery sweep in both directions, and
every registry signature-completeness combination. `should-return-typed-errors`
is partial: every checked failure raises a specific `VSIXInstallError` case
rather than returning `nil` or failing silently — with the documented
exceptions that `otherInstallDirectories` silently skips (via `try?`) any
candidate directory whose manifest cannot be read or decoded, treating it as
simply not a match rather than as a reportable problem, and that a superseded
directory's removal failure and a crash-recovery aside's restore failure are
communicated only through a log line, never through the returned or thrown
value (`supersede-by-manifest-identity`, `supersede-non-fatal-removal`,
`recovery-failure-logged`). `should-validate-sanitize-escape-in-order` passes: `identity-fields-
validated` and `destination-containment-double-checked` refuse a manifest's
`identifier` or `version` before either becomes a path component, on every
install path, using two independently-failing checks. `should-fail-gracefully-in-production-loudly-in-debug`
passes: a failed move restores the previous version whenever one existed, a
failed rollback is reported as its own distinct outcome rather than masked, a
crash between the two renames of a replace is recoverable on the next call,
and an unremovable superseded copy does not turn a successful install into a
reported failure (`move-into-place-rollback`, `recovery-sweep-scope`,
`supersede-non-fatal-removal`). `should-make-operations-safe-to-repeat` passes: reinstalling
the same identifier and version succeeds and leaves exactly one directory
rather than erroring or duplicating, and `recoverInterruptedInstalls()` is
safe to call whether or not a crash actually happened (`reinstall-idempotent`,
`recovery-idempotent`). `must-detect-corrupt-data` passes: on the registry path, the
archive's digest and signature are checked against what the registry itself
published before any byte is written, the archive's own `engines.vscode` is
checked against the host even when the registry's separate metadata already
implied compatibility, and a registry's identity claim is checked against the
archive's own manifest rather than trusted (`signature-pair-completeness`,
`engine-range-checked`, `identity-claim-checked`).

