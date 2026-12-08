import AppKit

@MainActor
private var coordinator: TerminalCoordinator? {
    NSApp.scriptingHost?.feature(TerminalCoordinator.self)
}

// These commands subclass NSScriptCommand directly and declare no `Sendable`
// conformance. As MainActorScriptCommand subclasses, Xcode 27.2 could not
// compile them in both build modes: the incremental (Debug) build requires the
// inherited `@unchecked Sendable` to be restated, and the whole-module
// (Release) build rejects that restatement here as UnavailableSendableConformance
// (it accepts the same code in other files of this module, so the fault is the
// compiler's). Nothing needs these commands to be Sendable: each body captures
// nothing, so `MainActor.assumeIsolated` (Cocoa Scripting calls on the main
// thread) runs it without a Box.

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
