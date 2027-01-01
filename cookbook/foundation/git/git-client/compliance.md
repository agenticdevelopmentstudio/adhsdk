
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | passed | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-leave-consistent-state-on-timeout ([adc.guideline.implementing.networking.timeouts](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/c3883e6e-3bce-4bb9-a3be-61509a139288)) | passed | Reliability |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Reliability |
| must-not-log-pii ([adc.guideline.implementing.security.sensitive-data](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/22f1ca04-2d1d-4faf-8bf0-c6abcd60802c)) | passed | Security |
| should-validate-sanitize-escape-in-order ([adc.guideline.implementing.security.input-validation](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/4ca8a3d5-cdcc-4f74-a2ec-3a198608b419)) | partial | Security |
| must-not-log-pii ([adc.guideline.implementing.security.privacy](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/29057cf0-a38b-4c35-8b8b-52e12bf54784)) | passed | Privacy and Data |
| must-make-user-facing-strings-localizable ([adc.guideline.implementing.internationalization.localization](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/57cbdb9d-4cf7-4a39-bdd8-99d28be983ca)) | failed | Internationalization |

`should-separate-ui-logic-and-data` **passed**: process-spawning and accounting
(`GitClient.execute`) is separate from parsing (`GitStatus`, `GitBranch`,
`GitWorktree`, `GitConfigEntry`, each its own type), from configuration
(`GitClientConfiguration`), and from logging (`GitCommandLog`) — no layer
does another layer's job. `must-unit-test-business-logic` **passed**: seven test files
cover every parser, the redaction rule, the configuration clamp, and the
client's real-process error paths with meaningful assertions, not
placeholders. `should-return-typed-errors` **passed**: `execute`'s catch chain
is total by construction — every error becomes a `GitClientError` case
except the one documented, deliberate exception (`CancellationError`
rethrown unchanged); nothing is silently swallowed. `must-leave-consistent-state-on-timeout`
**passed**: a `WallClockBudgetExceeded` is mapped to `timedOut`, and the
child is terminated before the error is thrown, per `GitClientError`'s own
doc comment, leaving no orphaned process behind. `should-fail-gracefully-in-production-loudly-in-debug`
**passed**: `GitStatus.parse` and `GitWorktree.parse` are written to cost a
malformed record exactly one dropped entry rather than trapping the process
— demonstrated directly by `recordWithNoPathIsSkipped` and
`pathOfSeparatorsOnlyIsSkipped`. `must-not-log-pii` **passed**:
`GitCommandLog` never logs standard output or standard error to OSLog
(its in-memory ring keeps a failed call's standard error, cut and
URL-redacted), and
`redactedArguments` keeps a `config` value out of the `.public` log line
entirely. `should-validate-sanitize-escape-in-order` **partial**: `GitConfigEntry.isWellFormedKey`
classifies a key shape for *redaction* purposes, but neither
`setGlobalConfig` nor `unsetGlobalConfig` validates `key` or `value` before
handing them to git — an invalid key is left for git itself to reject with a
non-zero exit, which `execute` then surfaces as `commandFailed` rather than
as a pre-flight validation error. `must-not-log-pii` **passed**: the only
argument position capable of carrying personal data (a `config` value) is
redacted before it reaches the log, and `GitClientError.logDescription`
withholds `standardError`, the launch `reason`, and the configured
executable `path` from ever reaching `OSLog`. `must-make-user-facing-strings-localizable`
**failed**: all five `GitClientError.errorDescription` strings are hardcoded
English with no lookup table or locale parameter anywhere in this component
(see Localization) — an honestly-reported gap in the source, not a hidden
one.

