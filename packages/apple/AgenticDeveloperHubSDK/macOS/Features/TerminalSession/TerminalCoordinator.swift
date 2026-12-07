import AppKit
import OSLog
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreUI

/// Owns the terminal-window subsystem: the live array of
/// `TerminalSessionWindowController` instances, the lifecycle delegate that
/// removes them when they close, and the AppleScript `new terminal`
/// command target. Contributes the File-menu and status-item terminal
/// items + the `terminalSessions` element collection.
@MainActor
public final class TerminalCoordinator: AppFeature, TerminalSessionWindowLifecycleDelegate {

    /// The windows scripts name (`open window`, `close window`, `list windows`):
    /// every terminal window, as `terminal`.
    public override var scriptWindows: [ScriptWindow] {
        [.kind("terminal",
               windows: { [weak self] in self?.windowControllers.compactMap(\.window) ?? [] },
               open: { [weak self] in self?.openNewTerminalWindow() })]
    }

    public private(set) var windowControllers: [TerminalSessionWindowController] = []

    // MARK: - Public API

    /// The ids this feature's actions answer to. "New Terminal Window" appears
    /// twice in the menus (File and the status item) and is one command here.
    public enum CommandID {
        public static let newWindow = "terminal.action.newWindow"
        public static let newSession = "terminal.action.newSession"
        public static let toggleSidebar = "terminal.action.toggleSidebar"
    }

    /// - Parameter commandRegistry: See `ProjectsCoordinator.init` — required,
    ///   so a dropped registry is a compile error rather than a palette that
    ///   silently lost this feature.
    public init(commandRegistry registry: CommandRegistry) {
        super.init()

        registry.register(AppCommand(
            id: CommandID.newWindow,
            title: "New Terminal Window",
            category: "Terminal",
            run: { [weak self] in self?.openNewTerminalWindow() }
        ))
        registry.register(AppCommand(
            id: CommandID.newSession,
            title: "New Terminal Session",
            category: "Terminal",
            run: { [weak self] in self?.openNewTerminalSession() }
        ))
        registry.register(AppCommand(
            id: CommandID.toggleSidebar,
            title: "Toggle Sidebar",
            category: "Terminal",
            run: { [weak self] in self?.toggleSidebar() }
        ))

        self.menuContributions = [
            // ⌘T is File ▸ New Tab's, and a new session in the key terminal
            // window is that window's New (⌘N, through `newItemProviders`).
            MenuContribution(
                slot: .fileNew, title: "New Terminal",
                commandID: CommandID.newWindow, registry: registry,
                order: 30
            ),
            MenuContribution(
                slot: .view, title: "Toggle Sidebar",
                commandID: CommandID.toggleSidebar, registry: registry,
                order: 0, key: "s", modifiers: [.command, .option]
            ),
            MenuContribution(
                slot: .statusItem(section: 1), title: "New Terminal Window",
                commandID: CommandID.newWindow, registry: registry,
                order: 30
            )
        ]

        self.newItemProviders = [
            NewItemProvider(
                // Unlike Notes, there is no single instance to ask: each
                // window gets its own fresh `TerminalSessionWindowController`
                // (see `openNewTerminalWindow()`), so the claim has to be a
                // type check against the key window's controller rather than
                // an identity check against a captured controller.
                claimsKeyWindow: {
                    NSApp.keyWindow?.commandOwner.windowController is TerminalSessionWindowController
                },
                title: { "New Terminal Session" },
                action: { [weak self] in
                    self?.openNewTerminalSession()
                }
            )
        ]
    }

    public func openNewTerminalWindow() {
        let controller = TerminalSessionWindowController()
        controller.lifecycleDelegate = self
        windowControllers.append(controller)
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        Self.logger.info("Opened terminal window, total: \(self.windowControllers.count, privacy: .public)")
    }

    /// Adds a session to the frontmost terminal window — not only the main
    /// one, which is nil whenever the app is inactive (a script, a quietly
    /// launched copy) though its windows are open.
    public func openNewTerminalSession() {
        if let controller = frontmostWindowController {
            controller.sessionManager.addSession()
        } else {
            openNewTerminalWindow()
        }
    }

    public func toggleSidebar() {
        (NSApp.mainWindow?.windowController as? TerminalSessionWindowController)?.toggleSidebar()
    }

    /// The frontmost terminal-session window controller, or the first one,
    /// or nil if none are open.
    public var frontmostWindowController: TerminalSessionWindowController? {
        NSApp.mainWindow?.windowController as? TerminalSessionWindowController
            ?? windowControllers.first
    }

    // MARK: - TerminalSessionWindowLifecycleDelegate

    public func terminalWindowWillClose(_ controller: TerminalSessionWindowController) {
        windowControllers.removeAll { $0 === controller }
        // swiftlint:disable:next line_length
        Self.logger.info("Removed terminal window controller, remaining: \(self.windowControllers.count, privacy: .public)")
    }

    /// The application's `terminal session` elements: every session in every
    /// terminal window, found by id without wrapping the others.
    public override func registerScripting(with router: ScriptingRouter) {
        router.register(ScriptableElementCollection(
            key: Self.scriptingKey,
            className: "terminal session",
            elements: { [weak self] in self?.scriptableTerminalSessions ?? [] },
            lookup: { [weak self] in self?.terminalSession(uniqueID: $0) },
            properties: ["uniqueID", "name", "title", "workingDirectory", "termGitBranch",
                         "foregroundProcess", "termSummary"].map { ScriptableProperty.readOnly($0) }))
    }

    /// The application element key the `.sdef` declares for `terminal session`.
    public static let scriptingKey = "terminalSessions"

    public var scriptableTerminalSessions: [ScriptableTerminalSession] {
        windowControllers.flatMap { controller in
            controller.sessionManager.sessions.map(ScriptableTerminalSession.init(terminalSession:))
        }
    }

    /// One session by id: `terminal session id "X"`.
    public func terminalSession(uniqueID: String) -> ScriptableTerminalSession? {
        for controller in windowControllers {
            if let session = controller.sessionManager.sessions.first(where: { $0.id.uuidString == uniqueID }) {
                return ScriptableTerminalSession(terminalSession: session)
            }
        }
        return nil
    }
}

extension TerminalCoordinator: Loggable {
    public static nonisolated let logger = makeLogger()
}
