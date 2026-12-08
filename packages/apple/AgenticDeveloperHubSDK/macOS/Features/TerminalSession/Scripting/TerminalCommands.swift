import AppKit

@MainActor
private var coordinator: TerminalCoordinator? {
    NSApp.scriptingHost?.feature(TerminalCoordinator.self)
}

// These commands inherit MainActorScriptCommand's `@unchecked Sendable` and do
// not restate it. Under Xcode 27.2's Release (whole-module) build, restating it
// in this file fails with UnavailableSendableConformance: the compiler resolves
// the inherited conformance to NSScriptCommand's unavailable one here, though
// the same restatement compiles in the module's other command files.

/// AppleScript command: `new terminal` — opens a new terminal window.
@objc(NewTerminalCommand)
public final class NewTerminalCommand: MainActorScriptCommand {
    public override func performMain() -> Any? {
        coordinator?.openNewTerminalWindow()
        return nil
    }
}

@objc(NewTerminalSessionCommand)
public final class NewTerminalSessionCommand: MainActorScriptCommand {
    public override func performMain() -> Any? {
        coordinator?.openNewTerminalSession()
        return nil
    }
}

@objc(ToggleTerminalSidebarCommand)
public final class ToggleTerminalSidebarCommand: MainActorScriptCommand {
    public override func performMain() -> Any? {
        coordinator?.toggleSidebar()
        return nil
    }
}
