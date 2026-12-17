import AgenticDeveloperHubSDKCore
import AppKit
import OSLog

/// The real process control: `NSWorkspace` opens a helper by its URL, and
/// `NSRunningApplication` lists and terminates the processes running from it.
@MainActor
public final class WorkspaceApplicationSuiteProcessControl: ApplicationSuiteProcessControl {

    private let workspace: NSWorkspace

    /// How long ``openApplication(at:environment:arguments:)`` waits for the
    /// opened app to finish launching before it hands back the pid anyway.
    public let launchSettleTimeout: TimeInterval

    public init(workspace: NSWorkspace = .shared, launchSettleTimeout: TimeInterval = 10) {
        self.workspace = workspace
        self.launchSettleTimeout = launchSettleTimeout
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
        let pid = application.processIdentifier
        // `openApplication` can answer before the app has checked in: for a
        // moment `NSRunningApplication(processIdentifier:)` finds no app
        // with the pid, and a quit sent then never arrives. The pid is handed
        // back once the app can be found and asked to quit by it, or has
        // ended (a second host standing down), so every later call by pid
        // (`terminate`, `isRunning`, the launcher's quit) reaches it.
        let settled = await Self.waitUntil(timeout: launchSettleTimeout) {
            application.isTerminated
                || (application.isFinishedLaunching && NSRunningApplication(processIdentifier: pid) != nil)
        }
        if !settled {
            let path = url.path
            Self.logger.error("\(path, privacy: .public) pid \(pid) did not finish launching in time")
        }
        return pid
    }

    /// Polls `condition` on the main actor every `interval` until it holds
    /// or `timeout` has passed; true when it held.
    static func waitUntil(
        timeout: TimeInterval,
        interval: TimeInterval = 0.05,
        _ condition: @MainActor () -> Bool
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            guard Date() < deadline else { return false }
            try? await Task.sleep(for: .seconds(interval))
        }
        return true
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

extension WorkspaceApplicationSuiteProcessControl: Loggable {
    public static nonisolated let logger = makeLogger()
}
