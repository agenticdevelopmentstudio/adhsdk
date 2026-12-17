import AppKit

/// The real process control: `NSWorkspace` opens a helper by its URL, and
/// `NSRunningApplication` lists and terminates the processes running from it.
@MainActor
public final class WorkspaceApplicationSuiteProcessControl: ApplicationSuiteProcessControl {

    private let workspace: NSWorkspace

    public init(workspace: NSWorkspace = .shared) {
        self.workspace = workspace
    }

    public func runningProcesses(at url: URL) -> [pid_t] {
        let target = Self.canonical(url)
        return workspace.runningApplications
            .filter { !$0.isTerminated && $0.bundleURL.map(Self.canonical) == target }
            .map(\.processIdentifier)
    }

    public func openApplication(
        at url: URL, environment: [String: String], arguments: [String]
    ) async throws -> pid_t {
        let configuration = NSWorkspace.OpenConfiguration()
        // The suite's helper is never brought forward by being launched: a
        // menu choice that launches it is followed by the user's own switch.
        configuration.activates = false
        configuration.addsToRecentItems = false
        // A copy with the same bundle id running elsewhere must not be
        // handed back in place of the one inside the host; the launcher has
        // already found none running from `url`.
        configuration.createsNewApplicationInstance = true
        configuration.environment = environment
        configuration.arguments = arguments
        let application = try await workspace.openApplication(at: url, configuration: configuration)
        return application.processIdentifier
    }

    @discardableResult
    public func terminate(_ pid: pid_t) -> Bool {
        guard let application = NSRunningApplication(processIdentifier: pid) else { return false }
        return application.terminate()
    }

    public func isRunning(_ pid: pid_t) -> Bool {
        guard let application = NSRunningApplication(processIdentifier: pid) else { return false }
        return !application.isTerminated
    }

    /// A bundle URL with symlinks resolved and no trailing slash, so two
    /// spellings of one bundle compare equal.
    nonisolated static func canonical(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }
}
