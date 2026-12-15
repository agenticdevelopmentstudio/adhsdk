import AppKit

/// What a suite's daemon is doing, as the toolkit reports it: always exactly
/// one of five states (criterion 4.1 c). The Daemon settings panel shows it
/// and the apps' recovery acts on it.
public enum ApplicationSuiteDaemonState: Sendable, Hashable {
    /// Registered and answering over XPC: its process id and version.
    case running(pid: Int32, version: String)
    /// Registered as a login item, but no daemon answers.
    case registeredNotRunning
    /// Registered, but held by macOS until the user allows it in System
    /// Settings › General › Login Items (or turned off there).
    case needsApproval
    /// Not registered as a login item.
    case notRegistered
    /// The host's bundle has no daemon in `Contents/Library/LoginItems/`.
    case notFoundInBundle
}

extension ApplicationSuiteDaemonState {

    /// The state as the panel's Status row says it.
    public var statusText: String {
        switch self {
        case let .running(pid, version): "Running — pid \(pid), version \(version)"
        case .registeredNotRunning: "Registered, not running"
        case .needsApproval: "Needs your approval in Login Items"
        case .notRegistered: "Not registered"
        case .notFoundInBundle: "Not found in the app bundle"
        }
    }

    /// The colour of the Status row's dot.
    @MainActor
    public var dotColor: NSColor {
        switch self {
        case .running: .systemGreen
        case .registeredNotRunning, .needsApproval: .systemOrange
        case .notRegistered: .systemGray
        case .notFoundInBundle: .systemRed
        }
    }

    /// Whether the daemon answers.
    public var isRunning: Bool {
        if case .running = self { return true }
        return false
    }

    /// The running daemon's process id, or nil.
    public var pid: Int32? {
        if case let .running(pid, _) = self { return pid }
        return nil
    }

    /// The panel's button title: `Restart` while running (and, disabled,
    /// when it cannot be started), `Start` when it can be started.
    public var actionTitle: String {
        switch self {
        case .registeredNotRunning, .notRegistered: "Start"
        case .running, .needsApproval, .notFoundInBundle: "Restart"
        }
    }

    /// Whether the panel's Restart/Start button can be pressed.
    public var allowsAction: Bool {
        switch self {
        case .running, .registeredNotRunning, .notRegistered: true
        case .needsApproval, .notFoundInBundle: false
        }
    }

    /// Whether the panel shows Open Login Items Settings….
    public var showsOpenLoginItems: Bool { self == .needsApproval }
}
