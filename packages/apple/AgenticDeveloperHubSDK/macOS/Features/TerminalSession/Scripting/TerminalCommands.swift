import AppKit

/// The terminal feature, or nil after setting the command's error: a host
/// that doesn't register `TerminalCoordinator` answers these commands with
/// an error, never a quiet success that opened nothing.
@MainActor
private func coordinator(for command: NSScriptCommand) -> TerminalCoordinator? {
    guard let coordinator = NSApp.scriptingHost?.feature(TerminalCoordinator.self) else {
        command.scriptErrorNumber = errOSACantAssign
        command.scriptErrorString = "Terminal sessions are not available."
        return nil
    }
    return coordinator
}

/// AppleScript command: `new terminal` — opens a new terminal window.
@objc(NewTerminalCommand)
public final class NewTerminalCommand: MainActorScriptCommand {
    public override func performMain() -> Any? {
        coordinator(for: self)?.openNewTerminalWindow()
        return nil
    }
}

@objc(NewTerminalSessionCommand)
public final class NewTerminalSessionCommand: MainActorScriptCommand {
    public override func performMain() -> Any? {
        coordinator(for: self)?.openNewTerminalSession()
        return nil
    }
}

@objc(ToggleTerminalSidebarCommand)
public final class ToggleTerminalSidebarCommand: MainActorScriptCommand {
    public override func performMain() -> Any? {
        coordinator(for: self)?.toggleSidebar()
        return nil
    }
}
