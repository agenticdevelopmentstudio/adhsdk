import AppKit

/// The `terminal session` element, read and write, for every app with
/// terminals: the Kitchen's terminal windows and the terminal panes of every
/// project window (the Kitchen, ADTerminal, ADGit). One feature, one
/// fragment (`TerminalSessionsScripting.sdef-fragment`), so all three apps
/// answer one dictionary from one source.
///
/// A script can read a session's directory, branch, process, scrollback and
/// screen, rename it, show it, type into it (`send text`), open a new one
/// (`make new (terminal session)`, in a pane it names or the front terminal
/// window) and close one (`delete`). A private terminal pane's session is
/// listed, with `private` true, but its words are the privacy UI, which
/// scripting leaves out on purpose: its `contents`, `screen`, `title`,
/// `terminal summary`, `current directory`, `current branch` and
/// `foreground process` answer `NSOperationNotSupportedForKeyScriptError`,
/// and no command reveals the pane.
@MainActor
public final class TerminalSessionsScripting: AppFeature {

    public static let scriptingKey = "terminalSessions"

    private let windows: ProjectWindowManager
    private let terminalWindows: @MainActor () -> [TerminalSessionWindowController]

    /// - Parameters:
    ///   - windows: The project windows whose terminal panes scripts see.
    ///   - terminalWindows: The app's terminal windows, front first; none for
    ///     an app without them.
    public init(
        windows: ProjectWindowManager = .shared,
        terminalWindows: @escaping @MainActor () -> [TerminalSessionWindowController] = { [] }
    ) {
        self.windows = windows
        self.terminalWindows = terminalWindows
        super.init()
    }

    // MARK: - Enumeration

    /// Every scriptable session: the terminal windows' first, then each
    /// project window's panes', in order.
    public var scriptableSessions: [ScriptableTerminalSession] {
        let fromWindows = terminalWindows().flatMap { controller in
            Self.sessions(of: controller.sessionManager, paneID: "")
        }
        return fromWindows + windows.openWindowControllers.flatMap(Self.sessions(in:))
    }

    /// The terminals a script means when it names none, front first: each
    /// terminal window and the front project window, in the order the window
    /// server stacks them (a window it does not list, as during a test, after
    /// those it does, terminal windows first), each with its sessions.
    private var frontTerminals: [(sessions: [ScriptableTerminalSession], manager: () -> TerminalSessionManager?)] {
        let stack = NSApp.orderedWindows
        func depth(_ window: NSWindow?) -> Int { window.flatMap { stack.firstIndex(of: $0) } ?? Int.max }
        var ranked: [(depth: Int, sessions: [ScriptableTerminalSession], manager: () -> TerminalSessionManager?)] =
            terminalWindows().map { controller in
                (depth(controller.window), Self.sessions(of: controller.sessionManager, paneID: ""),
                 { controller.sessionManager })
            }
        if let front = windows.frontWindowController {
            ranked.append((depth(front.window), Self.sessions(in: front),
                           { front.allPanes().lazy.compactMap(Self.terminalManager(of:)).first }))
        }
        // A stable sort: equal depths keep terminal windows first.
        return ranked.enumerated()
            .sorted { ($0.element.depth, $0.offset) < ($1.element.depth, $1.offset) }
            .map { ($0.element.sessions, $0.element.manager) }
    }

    /// The session `send text` types into without `to`: the session the
    /// front terminal shows that is not private.
    public var frontSession: ScriptableTerminalSession? {
        frontTerminals.lazy
            .compactMap { $0.sessions.first { $0.sessionSelected && !$0.terminalSession.isPrivate } }
            .first
    }

    public func session(uniqueID: String) -> ScriptableTerminalSession? {
        let wanted = uniqueID.trimmingCharacters(in: .whitespacesAndNewlines)
        return scriptableSessions.first {
            $0.uniqueID.caseInsensitiveCompare(wanted) == .orderedSame
        }
    }

    /// The sessions of every terminal pane in `window`, in every tab.
    static func sessions(in window: ComposableTabsWindowController) -> [ScriptableTerminalSession] {
        window.allPanes().flatMap(sessions(in:))
    }

    /// The sessions of `pane`, when it is a terminal pane whose view has
    /// loaded (a pane on a tab never shown has no shell yet). A private
    /// terminal pane has one session, which is listed but never read.
    static func sessions(in pane: ComposableTabsPaneViewController) -> [ScriptableTerminalSession] {
        if let manager = terminalManager(of: pane) {
            return sessions(of: manager, paneID: pane.nodeID.uuidString)
        }
        if let privatePane = pane.contentViewController as? PrivateTerminalViewController {
            return [ScriptableTerminalSession(terminalSession: privatePane.session, paneID: pane.nodeID.uuidString)]
        }
        return []
    }

    static func terminalManager(of pane: ComposableTabsPaneViewController) -> TerminalSessionManager? {
        (pane.contentViewController as? TerminalSessionContentViewController)?.sessionManager
    }

    static func sessions(of manager: TerminalSessionManager, paneID: String) -> [ScriptableTerminalSession] {
        manager.sessions
            .filter { !$0.isPrivate }
            .map { ScriptableTerminalSession(terminalSession: $0, manager: manager, paneID: paneID) }
    }

    // MARK: - Registration

    public override func registerScripting(with router: ScriptingRouter) {
        let className = "terminal session"
        router.register(ScriptableElementCollection(
            key: Self.scriptingKey, className: className,
            elements: { [weak self] in self?.scriptableSessions ?? [] },
            lookup: { [weak self] in self?.session(uniqueID: $0) },
            make: { [weak self] properties in
                guard let self else { throw ScriptingError.unsupported(class: className, operation: "make") }
                // Everything is checked before the shell starts, so a refused
                // make leaves no session behind.
                let name = (properties["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                if name?.isEmpty == true {
                    throw ScriptingError.failed(
                        class: className, operation: "made", reason: "a session needs a name.")
                }
                let manager = try self.managerForNewSession(
                    paneID: properties["sessionPane"] as? String,
                    container: properties[ScriptingRouter.makeContainerKey])
                let session = manager.addSession()
                if let name { session.name = name }
                guard let made = self.session(uniqueID: session.id.uuidString) else {
                    throw ScriptingError.failed(
                        class: className, operation: "made", reason: "the session did not open.")
                }
                return made
            },
            delete: { element in
                guard let session = element as? ScriptableTerminalSession, let manager = session.manager else {
                    // A private pane's one session: closing it is closing the pane.
                    throw ScriptingError.unsupported(class: className, operation: "delete of a private pane's session")
                }
                // Count what scripts and the session list show: a private
                // session left alone is no session to keep the pane open on.
                guard manager.sessions.filter({ !$0.isPrivate }).count > 1 else {
                    throw ScriptingError.failed(
                        class: className, operation: "deleted",
                        reason: "it is its window's or pane's last session; close the window or pane instead.")
                }
                manager.removeSession(id: session.terminalSession.id)
            },
            properties: ["uniqueID", "title", "workingDirectory", "termGitBranch", "foregroundProcess",
                         "termSummary", "sessionRunning", "sessionPrivate", "sessionScrollback", "sessionScreen"]
                .map { ScriptableProperty.readOnly($0) } + [
                .readWrite("name", as: String.self, apply: { element, value in
                    let name = (value as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else {
                        throw ScriptingError.failed(
                            class: className, operation: "renamed", reason: "a session needs a name.")
                    }
                    (element as? ScriptableTerminalSession)?.name = name
                }),
                .readWrite("sessionSelected", as: Bool.self, apply: { element, value in
                    guard value as? Bool == true else {
                        throw ScriptingError.failed(
                            class: className, operation: "changed",
                            reason: "a window or pane always shows one session; select another instead.")
                    }
                    (element as? ScriptableTerminalSession)?.select()
                }),
                // The pane is chosen when the session is made; a session never moves.
                .readWrite("sessionPane", as: String.self, apply: { _, _ in
                    throw ScriptingError.readOnlyProperty(class: className, key: "sessionPane")
                })
            ]))
    }

    /// Where `make new terminal session` opens its session: the terminal
    /// pane `paneID` names, else the pane or project window its `at`
    /// location names (`at end of terminal sessions of pane 2 of project
    /// window 1`), else the front terminal: the frontmost of the terminal
    /// windows and the front project window's first terminal pane.
    private func managerForNewSession(paneID: String?, container: Any?) throws -> TerminalSessionManager {
        let className = "terminal session"
        if let paneID = paneID?.trimmingCharacters(in: .whitespacesAndNewlines), !paneID.isEmpty {
            guard let pane = windows.scriptablePane(uniqueID: paneID.uppercased())?.pane
                    ?? windows.scriptablePane(uniqueID: paneID)?.pane else {
                throw ScriptingError.noSuchElement(class: "pane", id: paneID)
            }
            guard let manager = Self.terminalManager(of: pane) else {
                throw ScriptingError.failed(
                    class: className, operation: "made",
                    reason: "pane “\(paneID)” is not a terminal pane, or has not been shown yet.")
            }
            return manager
        }
        switch container {
        case let pane as ScriptablePane:
            guard let manager = Self.terminalManager(of: pane.pane) else {
                throw ScriptingError.failed(
                    class: className, operation: "made",
                    reason: "that pane is not a terminal pane, or has not been shown yet.")
            }
            return manager
        case let window as ScriptableProjectWindow:
            guard let manager = window.controller?.allPanes().lazy.compactMap(Self.terminalManager(of:)).first else {
                throw ScriptingError.failed(
                    class: className, operation: "made", reason: "that window has no terminal pane open.")
            }
            return manager
        case nil:
            break
        default:
            throw ScriptingError.failed(
                class: className, operation: "made",
                reason: "a terminal session is made in a pane or a project window.")
        }
        if let manager = frontTerminals.lazy.compactMap({ $0.manager() }).first {
            return manager
        }
        throw ScriptingError.failed(
            class: className, operation: "made",
            reason: "no terminal is open; name a terminal pane with “pane”, or make one with “make new pane”.")
    }
}

// MARK: - Nested elements

extension ScriptableProjectWindow {

    /// The window's terminal sessions, in every tab's terminal panes
    /// (`terminal sessions of project window 1`).
    @objc var terminalSessions: [ScriptableTerminalSession] {
        guard let controller else { return [] }
        return TerminalSessionsScripting.sessions(in: controller)
    }
}

extension ScriptablePane {

    /// The pane's terminal sessions; none for a pane that is not a terminal.
    @objc var terminalSessions: [ScriptableTerminalSession] {
        TerminalSessionsScripting.sessions(in: pane)
    }
}

// MARK: - Commands

/// `send text "ls" & return to "<session id>"`: types `text` into the session
/// exactly as if it had been typed. Without `to`, the session the front
/// terminal shows (`TerminalSessionsScripting.frontSession`). Never brings
/// the app forward.
@objc(SendTerminalTextCommand)
public final class SendTerminalTextCommand: MainActorScriptCommandBase {

    public override func performMain() -> Any? {
        guard let feature = requireFeature(
            TerminalSessionsScripting.self, unavailable: "This app has no terminal sessions.") else { return false }
        guard let text = directParameter as? String else {
            scriptErrorNumber = errOSACantAssign
            scriptErrorString = "Give the text to send."
            return false
        }
        let target: ScriptableTerminalSession?
        let id: String?
        // The parameter is `any`, so it arrives as an undecoded descriptor,
        // and a reference (`to session s`, `to session (id of s)`) as an
        // unevaluated specifier. Whatever it names, it names one session:
        // only a missing argument means the front one, so a reference that
        // names nothing is an error, never text typed into another session.
        var argument = ScriptDescriptorValue.decode(evaluatedArguments?["Target"])
        if let specifier = argument as? NSScriptObjectSpecifier {
            argument = specifier.objectsByEvaluatingSpecifier
                ?? (specifier as? NSUniqueIDSpecifier)?.uniqueID
                ?? NSNull()
        }
        switch argument {
        case let session as ScriptableTerminalSession:
            target = session
            id = session.uniqueID
        case let string as String:
            target = feature.session(uniqueID: string)
            id = string
        case nil:
            target = feature.frontSession
            id = nil
        default:
            target = nil
            id = nil
        }
        guard let target else {
            ScriptingError.noSuchElement(class: "terminal session", id: id ?? "").report(to: self)
            return false
        }
        guard !target.terminalSession.isPrivate else {
            scriptErrorNumber = NSOperationNotSupportedForKeyScriptError
            scriptErrorString = "A script never types into a private terminal session."
            return false
        }
        guard target.terminalSession.isRunning else {
            ScriptingError.failed(
                class: "terminal session", operation: "sent text",
                reason: "its shell is not running.").report(to: self)
            return false
        }
        target.terminalSession.sendInput(text)
        return true
    }
}
