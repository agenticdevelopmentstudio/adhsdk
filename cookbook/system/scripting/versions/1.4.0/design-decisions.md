
### Advisory main-thread requirement is not enforced

**Decision**: `AppleScriptRunner.run(_:)` performs no thread check, assertion, or automatic dispatch to the main thread before calling `NSAppleScript(source:).executeAndReturnError`; the main-thread requirement is stated only in a doc comment as guidance to the caller.

**Rationale**: the doc comment itself states the requirement varies by macOS version, so a hard-coded thread assertion here would fail closed on versions where the restriction does not apply, and forcing an internal dispatch to main would turn every call into an implicitly asynchronous operation, breaking the synchronous, directly-returned `Result` contract every existing caller relies on.

**Approved**: pending

### `.compileFailed` is kept as a defensive case despite being unreachable today

**Decision**: `AppleScriptRunner.Result` keeps a `.compileFailed` case even though `AppleScriptRunnerTests`' own comment states `NSAppleScript(source:)` never returns `nil` in practice — parse/tokenizer errors surface later, through `.runtimeFailed`.

**Rationale**: `NSAppleScript(source:)` is declared as a failable initializer (`NSAppleScript?`), so the type system requires a `nil` case regardless of today's observed behavior; naming that case explicitly is cheaper and clearer than force-unwrapping and asserting an invariant that a future Foundation change could silently invalidate.

**Approved**: pending

### Fail-fast main-actor trapping instead of a runtime-checked precondition

**Decision**: both `MainActorScriptCommand.performDefaultImplementation()` and `applicationElementSpecifier(key:uniqueID:)` bridge onto the main actor with `MainActor.assumeIsolated`, which traps if invoked off the main thread, rather than a runtime check that returns an error or `nil`.

**Rationale**: Cocoa Scripting's own contract guarantees `performDefaultImplementation()` is always invoked on the main thread when the script suite is registered in the app's `Info.plist`; trapping converts a violation of that guarantee into an immediate, loud failure at the call site instead of letting undefined AppKit/main-actor state propagate silently, consistent with [adc.principle.fail-fast](cookbook:00bf1936-4bb6-4ba2-ba0a-6fc9a3697cd0/425271ea-92b6-4df6-9a83-94795f1be377).

**Approved**: pending

### Box-based Sendable bridging instead of an `@unchecked Sendable` closure

**Decision**: both main-actor bridging call sites wrap their captured state and result in a private, file-local `final class Box: @unchecked Sendable` rather than marking the capturing closure itself `@unchecked Sendable`.

**Rationale**: per `MainActorScriptCommand.swift`'s own comment, `assumeIsolated`'s `sending` closure parameter rejects captures of a non-final `@unchecked Sendable` `self` under Swift 6 region analysis, but a `final class @unchecked Sendable` Box holding `self` (and, for `applicationElementSpecifier`, the `key`, `uniqueID`, and result) satisfies the region checker; this is the codebase's one standing pattern for this bridge, applied twice, rather than two independent workarounds.

**Approved**: pending

### Hardcoded, never-localized "unknown error" fallback

**Decision**: `AppleScriptRunner.run(_:)` substitutes the literal English string "unknown error" for a missing `NSAppleScript.errorMessage` value rather than a localized string, a nil message, or a different fallback.

**Rationale**: `runtimeFailed(message:number:)`'s `message` is typed as a non-optional `String`, so some literal value is required when the dictionary entry is absent; no localization layer exists anywhere in this component's three files for this or any other string (see Localization), so the fallback is plain, hardcoded English by default rather than by a deliberate localization decision.

**Approved**: pending

### The dictionary is composed from per-feature fragments, not written per app

**Decision**: each feature ships one `<Feature>.sdef-fragment` beside its code; `tools/apple/compose_sdef.py` merges the base fragments with the fragments of the features an app constructs, found by `tools/apple/scripting_features.py`, and the XcodeGen template `ComposedScriptingDictionary` runs it as a post-build phase that writes `Contents/Resources/Scripting.sdef` before signing.

**Rationale**: a hand-written dictionary per app is five copies of the same terms that drift; one fragment per feature keeps a feature's terms beside its code, and deriving the list from the composition sources means nothing lists an app's features twice. Deterministic output and refused clashes make a composed dictionary reviewable and keep one script working against every app that composes the feature.

**Approved**: pending

### One application delegate base routes every scripting key

**Decision**: `ScriptingAppDelegate` is the base class of every AppDelegate and owns the app's `ScriptingRouter`; `value(forUndefinedKey:)`, `setValue(_:forUndefinedKey:)`, `forwardingTarget(for:)`, `application(_:delegateHandlesKey:)` and the scripting KVC entry points (`value(withUniqueID:inPropertyWithKey:)`, `value(withName:inPropertyWithKey:)`, `insertValue(_:inPropertyWithKey:)`, `insertValue(_:at:inPropertyWithKey:)`, `removeValue(at:fromPropertyWithKey:)`) route to the router.

**Rationale**: Cocoa Scripting resolves a key on `application` by asking `NSApp`, which hands any key its delegate claims to the delegate; putting the routing in one base class means no app writes a scripting accessor and no collection needs a `valueIn<Key>WithUniqueID:` method, and an unknown key still reaches `NSObject`'s default, an unknown-key error rather than a crash.

**Approved**: pending

### A generic element registry instead of per-collection accessors

**Decision**: a feature registers a `ScriptableElementCollection` (key, class name, elements, optional make/delete/duplicate/move, declared properties) in `AppFeature.registerScripting(with:)`; the router answers lookups and the Standard Suite commands `ScriptMakeCommand`, `ScriptDeleteCommand`, `ScriptDuplicateCommand`, `ScriptMoveCommand` and `ScriptSetCommand` call it, falling back to `NSCreateCommand`, `NSDeleteCommand`, `NSCloneCommand`, `NSMoveCommand` and `NSSetCommand` for anything no collection claims. `set` on a property of a registered collection's element goes through the router, so the collection's declared read-only and type rules apply to it as they do to a key-value write.

**Rationale**: the lookup, validation and refusal logic is the same for every collection, so writing it once removes a class of per-feature bugs; refusing with `NSOperationNotSupportedForKeyScriptError` naming the class tells the script author what the model does not support instead of silently doing nothing.

**Approved**: pending

### `quit` names its own command class, and stops a modal first

**Decision**: the Standard Suite's `quit` names `ScriptQuitCommand`, an `NSQuitCommand` subclass whose implementation calls `NSApp.terminate(nil)`, so the delegate's `applicationShouldTerminate` runs as for the Quit menu item; the `application` class has no `responds-to quit`. When a modal session is running, the command stops it with `.abort` and terminates from the default run-loop mode, which runs only after every modal session has ended; a modal that reads `.abort` treats it as not completed.

**Rationale**: `NSQuitCommand` has no implementation of its own, so once a script command had loaded the dictionary a later `quit` reached `NSScriptCommand`'s do-nothing default and was dropped; a `responds-to` would hand the command to `NSApplication`'s undeclared handler instead. AppKit refuses to terminate inside `runModal` ("User canceled", -128), so a launch-time alert would otherwise make every scripted quit fail.

**Approved**: pending

### Coverage and accessibility are checked by scripts, not by review

**Decision**: `tools/apple/scripting_coverage.py` reports per app the features missing a fragment or a registration and the app-target files carrying scripting code, and exits 1 while anything is missing; `tools/apple/ax_audit.py --pid N` audits a running app's accessibility by pid and prints JSON findings, never reading a secure field's value.

**Rationale**: both properties are mechanical and easy to lose in review; a deterministic script that emits structured output can gate each phase and shrink to empty when the work is done. The audit goes by pid because several identically named copies of an app can run and because resolving by name brings the app forward.

**Approved**: pending

