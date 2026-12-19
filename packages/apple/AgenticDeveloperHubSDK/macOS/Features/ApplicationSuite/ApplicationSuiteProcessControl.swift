import Foundation

/// What the helper launcher needs from the system: the processes running
/// from a bundle URL, opening a bundle by URL, and asking a process to quit.
/// `WorkspaceApplicationSuiteProcessControl` is the real one; tests pass a
/// fake.
@MainActor
public protocol ApplicationSuiteProcessControl: AnyObject {

    /// The pids of the processes whose bundle is the one at `url` (matched by
    /// bundle URL, never by name or bundle id).
    func runningProcesses(at url: URL) -> [pid_t]

    /// Opens a new instance of the app at `url`, without activating it, with
    /// `arguments` passed to it. Its environment is the user session's
    /// standard one (what launchd gives any app opened from the Finder) plus
    /// exactly `environment`: nothing of the opener's own environment.
    /// Returns its pid.
    func openApplication(at url: URL, environment: [String: String], arguments: [String]) async throws -> pid_t

    /// Asks the process to quit politely. False when it is gone already or
    /// refused the request.
    @discardableResult
    func terminate(_ pid: pid_t) -> Bool

    /// Whether the process is still running.
    func isRunning(_ pid: pid_t) -> Bool
}
