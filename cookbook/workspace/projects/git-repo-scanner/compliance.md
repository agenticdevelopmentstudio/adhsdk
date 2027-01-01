
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | failed | Best Practices |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| must-detect-corrupt-data ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Reliability |

Notes: should-separate-ui-logic-and-data passes because `GitRepoScanner.swift` does
exactly one thing — walk the filesystem and classify directories — and
delegates no UI or presentation concern to itself; policy above it
(reconciling scan results against known projects, presenting a settings
panel) lives in other files entirely. must-unit-test-business-logic passes because
`GitRepoScannerTests.swift` exercises repository detection, every skip rule
(hidden, pruned, root-level pattern, symlink), pattern case-folding,
multi-root and empty-tree scans, cancellation, progress reporting, result
ordering, and all three `originRemote` branches. should-return-typed-errors
fails because the `contentsOfDirectory` catch block
discards the thrown error completely — no log, no return value, no
`Progress` field — which is exactly the "silently swallowed" case the check
prohibits; this is the same gap recorded as
`unreadable-directory-error-visibility`. should-fail-gracefully-in-production-loudly-in-debug passes because
every other form of unpredictable filesystem state this file encounters —
missing `HEAD`, a `.git` file instead of a directory, an unparseable or
missing `config`, a symlink cycle — is handled without a crash, via `try?`
and explicit case checks rather than by assuming well-formed input.
must-detect-corrupt-data is partial because a `.git/config` that is present but
corrupt (invalid UTF-8, or malformed INI text past the point the manual
parser expects) is treated identically to a config with no origin
configured — both yield `nil` from `originRemote(inGitDirectory:)` — so
corrupt data is never detected as corrupt or reported as such, only ever
observed as "no remote."

