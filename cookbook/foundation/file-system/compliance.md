
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Best Practices |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | failed | Security |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |
| should-make-operations-safe-to-repeat ([adc.principle.idempotency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/39c2d053-006f-42c9-9db4-d991c1688024)) | passed | Reliability |

`should-separate-ui-logic-and-data` passes because `FileSystemService` does exactly one
job — translate seven `FileManager` operations into an `async`, actor-
isolated, typed-error API — and delegates everything else: `FileSignature`
owns change detection, `FileSystemServicing` owns the substitution seam, and
neither path safety nor workspace-root policy is this component's concern at
all (`Overview`).

`must-unit-test-business-logic` passes on the strength of the 27 tests across
`FileSystemServiceTests.swift` and `FileSignatureTests.swift` traced into
`Conformance Test Vectors` above, covering every one of the seven operations'
success and failure paths, both `FileSignature` change-detection cases and
its documented blind spot, and a concurrency test exercising the shared
queue directly.

`should-return-typed-errors` is partial: every operation surfaces a typed,
path-carrying `FileSystemServiceError` rather than swallowing a failure
silently, but `readDirectory`'s per-child type resolution
(`read-directory-unreadable-child-is-unknown`) deliberately converts an
unreadable child's failure into `FileType.unknown` instead of surfacing it
to the caller at all — a defensible choice, but one that means not every
failure the underlying `FileManager` calls can produce is actually reported.

`should-validate-sanitize-escape-in-order` fails: no operation validates, normalizes, or bounds
the `path`, `fromPath`, or `toPath` strings it is given in any way — no
traversal check, no containment check against any root, no rejection of an
absolute path where a relative one might be expected. The source is explicit
that this is by design (`Overview`: "it knows nothing about URIs,
workspaces, or extensions"), but the check itself asks whether input is
sanitized, and here it plainly is not; that responsibility is placed
entirely on the caller.

`should-fail-gracefully-in-production-loudly-in-debug` is partial: most operations fail cleanly before writing
anything (`fileNotFound` before a write, `fileExists`/`directoryNotEmpty`
before a remove), but `writeFile` writes in place with no temporary-file
safety net (`write-file-not-atomic`), and `rename`'s overwrite sequence has
the accepted, documented data-loss window in `rename-overwrite-failure-
window` rather than a rollback.

`must-detect-corrupt-data` is partial for the same reason `should-fail-gracefully-in-production-loudly-in-debug` is: the
`rename-overwrite-failure-window` case is a real, named scenario in which
this component permanently loses `toPath`'s prior contents on a plain
in-process failure, with no recovery attempt of its own; everywhere else,
data at rest is left exactly as an operation found it whenever that
operation fails.

`should-make-operations-safe-to-repeat` passes: `createDirectory` against an
already-existing directory succeeds silently rather than erroring
(`create-directory-idempotent`), and a rename onto the same path, or onto a
mere case variant of the same name, succeeds and leaves the file exactly
where it already was (`rename-case-only-and-self-renames-succeed`).

