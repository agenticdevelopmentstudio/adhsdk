
**Decision**: The starting types are app delegates (`ApplicationSuiteHelperAppDelegate`, `ApplicationSuiteHostAppDelegate`, over `ApplicationSuiteAppDelegate`) that the app's `main.swift` builds and runs.
**Rationale**: An AppKit app starts from its delegate; one type per kind of member gives each app its parts with one line of composition.
**Approved**: pending
