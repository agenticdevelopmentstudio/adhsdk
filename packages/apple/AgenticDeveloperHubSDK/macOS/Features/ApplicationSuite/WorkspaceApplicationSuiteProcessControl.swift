import AgenticDeveloperHubSDKCore
import AppKit
import OSLog

/// The real process control: `/usr/bin/open` opens a helper by its URL with
/// only the environment it is handed (``openApplication(at:environment:arguments:)``),
/// and `NSRunningApplication` lists and terminates the processes running from it.
@MainActor
public final class WorkspaceApplicationSuiteProcessControl: ApplicationSuiteProcessControl {

    private let workspace: NSWorkspace

    /// How long ``openApplication(at:environment:arguments:)`` waits for the
    /// opened app to appear and finish launching.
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

    /// Opens the app at `url` with `/usr/bin/open`, run with an empty
    /// environment: Launch Services gives an app it opens the environment of
    /// whoever asked, merged over the user session's, so an app opened
    /// through `NSWorkspace` here would inherit every variable of this
    /// process. Asked by an `open` that holds none, the app gets the
    /// session's standard environment and exactly `environment`, passed as
    /// `--env` (``openInvocation(url:environment:arguments:)``).
    ///
    /// `open -g -n`: never activated, and always a new instance, so a copy
    /// with the same bundle id running elsewhere is never handed back in
    /// place of the one at `url` (the launcher has already found none
    /// running from it). The pid is the new process running from `url`,
    /// handed back once it has finished launching and can be asked to quit
    /// by it, so every later call by pid (`terminate`, `isRunning`, the
    /// launcher's quit) reaches it.
    public func openApplication(
        at url: URL, environment: [String: String], arguments: [String]
    ) async throws -> pid_t {
        let before = Set(runningProcesses(at: url))
        let invocation = Self.openInvocation(url: url, environment: environment, arguments: arguments)
        try await Self.run(invocation)
        var opened: pid_t?
        let settled = await Self.waitUntil(timeout: launchSettleTimeout) { [self] in
            guard let pid = runningProcesses(at: url).first(where: { !before.contains($0) }) else { return false }
            opened = pid
            guard let application = NSRunningApplication(processIdentifier: pid) else { return false }
            return application.isFinishedLaunching || application.isTerminated
        }
        guard let pid = opened else {
            throw OpenError.noProcess(path: url.path)
        }
        if !settled {
            let path = url.path
            Self.logger.error("\(path, privacy: .public) pid \(pid) did not finish launching in time")
        }
        return pid
    }

    /// The `open` command that opens `url`: its executable, its arguments
    /// and the environment it runs with, which is empty, so the opened app
    /// gets only the session's environment and `environment`.
    public nonisolated static func openInvocation(
        url: URL, environment: [String: String], arguments: [String]
    ) -> (executable: URL, arguments: [String], environment: [String: String]) {
        var words = ["-g", "-n"]
        for name in environment.keys.sorted() {
            words += ["--env", "\(name)=\(environment[name] ?? "")"]
        }
        words.append(url.path)
        if !arguments.isEmpty {
            words += ["--args"] + arguments
        }
        return (URL(fileURLWithPath: "/usr/bin/open"), words, [:])
    }

    /// Runs `invocation` and waits for it to exit; throws when it fails.
    static func run(
        _ invocation: (executable: URL, arguments: [String], environment: [String: String])
    ) async throws {
        let process = Process()
        process.executableURL = invocation.executable
        process.arguments = invocation.arguments
        process.environment = invocation.environment
        let errors = Pipe()
        process.standardError = errors
        process.standardOutput = FileHandle.nullDevice
        let status: Int32 = try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { finished in continuation.resume(returning: finished.terminationStatus) }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
        guard status == 0 else {
            let data = errors.fileHandleForReading.readDataToEndOfFile()
            let message = (String(bytes: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            throw OpenError.openFailed(status: status, message: message)
        }
    }

    /// Why an app could not be opened.
    public enum OpenError: Error, Equatable, LocalizedError {
        /// `open` exited with `status`, saying `message`.
        case openFailed(status: Int32, message: String)
        /// `open` succeeded, but no new process from the bundle at `path`
        /// appeared in time (it ended at once, or never started).
        case noProcess(path: String)

        public var errorDescription: String? {
            switch self {
            case .openFailed(let status, let message):
                "open exited with status \(status): \(message)"
            case .noProcess(let path):
                "no new process started from \(path)"
            }
        }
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
