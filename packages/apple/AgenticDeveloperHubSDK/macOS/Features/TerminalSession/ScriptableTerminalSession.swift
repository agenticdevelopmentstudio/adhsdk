import AppKit
import SwiftTerm

/// KVC-compliant wrapper around a `TerminalSession` for Cocoa Scripting.
/// Each property maps to a key declared in `TerminalSessionsScripting.sdef-fragment`.
///
/// A session lives in one of two places: a terminal window (the Kitchen's
/// Terminal windows) or a terminal pane of a project window (every app with
/// project windows). `manager` is that place's list of sessions, which is
/// what selecting and closing one go through; `paneID` names the pane, and is
/// empty for a terminal window.
@MainActor
@objc(ScriptableTerminalSession)
public class ScriptableTerminalSession: NSObject {

    public let terminalSession: TerminalSession

    /// The list the session is in. Weak: a wrapper is made fresh for each
    /// reply and must never keep a closed window's sessions alive.
    public private(set) weak var manager: TerminalSessionManager?

    /// The id of the pane the session runs in; empty in a terminal window.
    public let paneID: String

    public init(terminalSession: TerminalSession, manager: TerminalSessionManager? = nil, paneID: String = "") {
        self.terminalSession = terminalSession
        self.manager = manager
        self.paneID = paneID
        super.init()
    }

    // MARK: - Scripting Properties

    @objc var uniqueID: String { terminalSession.id.uuidString }

    /// The session's name, as its sidebar shows it. Writable.
    @objc var name: String {
        get { terminalSession.name }
        set { terminalSession.name = newValue }
    }

    /// The terminal's title (OSC 2). Refused for a private session: a shell
    /// can put anything it prints into its title.
    @objc var title: String? {
        guard !terminalSession.isPrivate else { return Self.refusePrivate("title") }
        return terminalSession.title ?? ""
    }
    /// The directory, branch and process are refused for a private session
    /// too: each names what the privacy screen keeps covered.
    @objc var workingDirectory: String? {
        guard !terminalSession.isPrivate else { return Self.refusePrivate("current directory") }
        return terminalSession.presentable(terminalSession.currentDirectory ?? "")
    }
    @objc var termGitBranch: String? {
        guard !terminalSession.isPrivate else { return Self.refusePrivate("current branch") }
        return terminalSession.presentable(terminalSession.gitBranch ?? "")
    }
    @objc var foregroundProcess: String? {
        guard !terminalSession.isPrivate else { return Self.refusePrivate("foreground process") }
        return terminalSession.foregroundProcess ?? ""
    }
    /// The AI summary of the output. Refused for a private session.
    @objc var termSummary: String? {
        guard !terminalSession.isPrivate else { return Self.refusePrivate("terminal summary") }
        return terminalSession.summary ?? ""
    }

    /// Whether this is a private terminal's session, whose words scripts
    /// never read.
    @objc var sessionPrivate: Bool { terminalSession.isPrivate }

    /// Whether there is a shell to type into.
    @objc var sessionRunning: Bool { terminalSession.isRunning }

    /// Whether this is the session its window or pane shows. Setting it to
    /// true shows it; false is refused by the collection, since a place
    /// always shows one of its sessions. A private pane's one session is
    /// always the one it shows.
    @objc var sessionSelected: Bool {
        guard let manager else { return terminalSession.isPrivate }
        return manager.selectedSessionID == terminalSession.id
    }

    /// The pane the session runs in, by id; empty in a terminal window.
    @objc var sessionPane: String { paneID }

    /// The most recent lines of output, scrollback included. Refused for a
    /// private session: its words are never handed to a script.
    @objc var sessionScrollback: String? {
        guard !terminalSession.isPrivate else { return Self.refusePrivate("contents") }
        return terminalSession.recentScrollbackText()
    }

    /// The lines on the terminal's screen now, top to bottom. Refused for a
    /// private session.
    @objc var sessionScreen: String? {
        guard !terminalSession.isPrivate else { return Self.refusePrivate("screen") }
        let snapshot = terminalSession.screenSnapshot()
        let rows = terminalSession.terminalView.getTerminal().getDims().rows
        return snapshot.lines.suffix(rows).joined(separator: "\n")
    }

    /// Fails the script command reading `property` of a private session with
    /// `NSOperationNotSupportedForKeyScriptError`, and answers nothing.
    static func refusePrivate(_ property: String) -> String? {
        if let command = NSScriptCommand.current() {
            command.scriptErrorNumber = NSOperationNotSupportedForKeyScriptError
            command.scriptErrorString = "The \(property) of a private terminal session is never read by a script."
        }
        return nil
    }

    // MARK: - Actions

    /// Shows this session in its window or pane.
    public func select() {
        manager?.selectSession(id: terminalSession.id)
    }

    // MARK: - Object Specifier

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: "terminalSessions") { self.uniqueID }
    }
}
