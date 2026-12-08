import AppKit

extension MainActorScriptCommandBase {
    @MainActor
    fileprivate var terminal: TerminalCoordinator? {
        requireFeature(TerminalCoordinator.self, unavailable: "Terminal sessions are not available.")
    }
}

/// AppleScript command: `new terminal` — opens a new terminal window.
@objc(NewTerminalCommand)
public final class NewTerminalCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        terminal?.openNewTerminalWindow()
        return nil
    }
}

@objc(NewTerminalSessionCommand)
public final class NewTerminalSessionCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        terminal?.openNewTerminalSession()
        return nil
    }
}

@objc(ToggleTerminalSidebarCommand)
public final class ToggleTerminalSidebarCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        terminal?.toggleSidebar()
        return nil
    }
}
