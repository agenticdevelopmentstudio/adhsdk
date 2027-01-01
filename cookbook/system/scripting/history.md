
| Version | Date | Author | Summary |
|---------|------|--------|---------|
| 1.4.1 | 2027-01-01 | Mike Fullerton | Compliance cites guideline rules in place of the retired compliance checks |
| 1.4.0 | 2026-12-08 | Mike Fullerton | Window visibility: a registered window that names a visible key gets a read-write <window> visible application property served by the router, and show/hide commands share one base over the window's own present and close; showing never activates the app; containedElementSpecifier for elements held by another scriptable object (applescript-read-write phase 5); quit names ScriptQuitCommand, which terminates as the Quit menu item does and stops a running modal session with .abort first (phase 10) |
| 1.3.1 | 2026-12-08 | Mike Fullerton | The macOS framework's commands moved to MainActorScriptCommandBase, which declares no Sendable; MainActorScriptCommand and its subclasses are unchanged, and the two share one main-actor bridge (a restated @unchecked Sendable had failed Release builds depending on file order). A command whose feature the host has not registered reports an error |
| 1.3.0 | 2026-12-06 | Mike Fullerton | Composed dictionary from per-feature fragments (compose_sdef.py, scripting_features.py, ComposedScriptingDictionary), ScriptingAppDelegate routing, the element registry and Standard Suite commands, the coverage check and the AX audit with the identifier and menu-identifier rules; vectors scripting-018..042 and new edge cases |
| 1.2.0 | 2026-11-18 | Mike Fullerton | screenshot window refuses a window excluded from screen capture |
| 1.1.1 | 2026-11-15 | Mike Fullerton | Conformance tests added (AppleScriptRunnerTests.swift extended, ApplicationElementSpecifierTests.swift, 12 of 16 vectors); unit-test-coverage now partial. |
| 1.1.0 | 2026-09-27 | Mike Fullerton | Platform-neutral description; platform specifics in Platform Notes; moved to system/. |
| 1.0.1 | 2026-09-25 | Mike Fullerton | Moved into the library cookbook; added Reference Implementations. |
