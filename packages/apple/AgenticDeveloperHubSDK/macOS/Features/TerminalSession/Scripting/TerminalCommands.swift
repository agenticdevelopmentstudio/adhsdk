import AppKit

@MainActor
private var coordinator: TerminalCoordinator? {
    NSApp.scriptingHost?.feature(TerminalCoordinator.self)
}

// These commands subclass `NSScriptCommand` directly and declare no `Sendable`.
// As `MainActorScriptCommand` subclasses restating `@unchecked Sendable`, the
// Release (whole-module) build failed here with "inherits an unavailable
// 'Sendable' conformance", while Debug demanded the restatement: whether the
// compiler resolves the inherited conformance to AppKit's unavailable one
// depends on which files it has type-checked first. Nothing here needs the
// command to be `Sendable` — the main-actor hop captures only the
// `@MainActor` coordinator lookup, and each command returns nil — so no
// conformance is declared and none is looked up.

/// AppleScript command: `new terminal` — opens a new terminal window.
@objc(NewTerminalCommand)
public final class NewTerminalCommand: NSScriptCommand {
    public override func performDefaultImplementation() -> Any? {
        MainActor.assumeIsolated { coordinator?.openNewTerminalWindow() }
        return nil
    }
}

@objc(NewTerminalSessionCommand)
public final class NewTerminalSessionCommand: NSScriptCommand {
    public override func performDefaultImplementation() -> Any? {
        MainActor.assumeIsolated { coordinator?.openNewTerminalSession() }
        return nil
    }
}

@objc(ToggleTerminalSidebarCommand)
public final class ToggleTerminalSidebarCommand: NSScriptCommand {
    public override func performDefaultImplementation() -> Any? {
        MainActor.assumeIsolated { coordinator?.toggleSidebar() }
        return nil
    }
}
