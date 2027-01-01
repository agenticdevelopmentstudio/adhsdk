
| Check | Status | Category |
|-------|--------|----------|
| should-separate-ui-logic-and-data ([adc.principle.separation-of-concerns](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/1357be12-5a58-4143-a570-849c114770c5)) | passed | Best Practices |
| must-unit-test-business-logic ([adc.guideline.implementing.testing.testing](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/42220186-4305-45cd-8e7d-a8d1172b6fbd)) | partial | Best Practices |
| should-return-typed-errors ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | passed | Best Practices |
| must-not-block-main-thread ([adc.guideline.implementing.concurrency.concurrency](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/6302654b-8200-4e03-862d-4734d4960d19)) | partial | Performance |
| should-fail-gracefully-in-production-loudly-in-debug ([adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377)) | partial | Reliability |

`should-separate-ui-logic-and-data` **passed**: each of the three pieces has exactly one
job — `AppleScriptRunner` only compiles/executes AppleScript source and
structures the outcome, `MainActorScriptCommand` only bridges Cocoa
Scripting's dispatch onto the main actor, and `applicationElementSpecifier`
only builds one kind of `NSScriptObjectSpecifier` — with no UI, persistence,
or networking code mixed into any of them. `must-unit-test-business-logic` is
**partial**: `AppleScriptRunnerTests.swift`, `MainActorScriptCommandTests.swift`
and `ApplicationElementSpecifierTests.swift` (all under `Tests/.../Scripting/`)
cover every vector except these skipped ones: scripting-005 (the fallback
branch needs an error dictionary with no message or number, which NSAppleScript
never supplies), scripting-006 (`NSAppleScript(source:)` never returns nil),
scripting-009 (main-thread marshaling is the caller's job and unobservable)
and scripting-017 (NSApp's class description always resolves in a running
application). `should-return-typed-errors` **passed**: `AppleScriptRunner.run(_:)`
never drops a compile or runtime failure — every failure path returns a
distinct, inspectable `Result` case; nothing is caught and discarded.
`must-not-block-main-thread` is **partial**: `AppleScriptRunner.run(_:)` executes
synchronously and can block whichever thread calls it for the duration of
the AppleScript's execution, with no timeout and no async variant; the
component leaves avoiding a main-thread block entirely to the caller (see
`caller-main-thread-marshaling`). `should-fail-gracefully-in-production-loudly-in-debug` is **partial**:
`applicationElementSpecifier` degrades safely to `nil` when its AppKit
dependency is in an unexpected state, but it and
`MainActorScriptCommand.performDefaultImplementation()` both trap via
`MainActor.assumeIsolated` if ever invoked off the main thread — a
deliberate fail-fast choice (see Design Decisions) that satisfies
[adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377) but not this check's literal
"without crashing" bar.

