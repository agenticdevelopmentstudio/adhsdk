import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS
import AgenticDeveloperHubSDKDatabase
import Foundation
import OSLog

/// Launches and quits a suite's helpers from the host's own bundle.
///
/// A helper is launched by the URL of its copy inside the host
/// (`ApplicationSuiteHelperCatalog`), never looked up by name or bundle id,
/// and is matched to its running processes by that URL too, so a copy with
/// the same bundle id elsewhere on disk is never launched, reused or quit.
/// A helper already running from its URL is not launched again, and two
/// launches of one helper made back to back start one process. Quitting a
/// helper ends its processes and no other; nothing here quits the host, and
/// quitting the host quits no helper.
///
/// **The environment a helper gets.** A helper's environment is the user
/// session's standard environment (what launchd gives any app opened from
/// the Finder: `HOME`, `USER`, `LOGNAME`, `SHELL`, `PATH`, `TMPDIR`,
/// `SSH_AUTH_SOCK` and the like) and the host's `APP_TEST_HOME`, when it has
/// one (``launchEnvironment(from:)``). Nothing else of the host's environment
/// is passed: Launch Services would merge the opener's whole environment
/// over the session's, so the real process control opens a helper with an
/// `open` that holds none (`WorkspaceApplicationSuiteProcessControl`).
@MainActor
public final class ApplicationSuiteHelperLauncher {

    /// Where the helpers are.
    public let catalog: ApplicationSuiteHelperCatalog

    /// How long a quit waits for a helper to end.
    public let quitTimeout: TimeInterval

    private let processes: any ApplicationSuiteProcessControl
    private let environment: [String: String]
    private let arguments: [String]
    private var launching: [String: Task<pid_t, any Error>] = [:]

    /// Whether new launches are refused, while an update is being installed
    /// (``refuseLaunchesForUpdateInstall()``): a helper started then would
    /// run the build the update is about to replace.
    public private(set) var isRefusingLaunches = false

    /// - Parameters:
    ///   - catalog: the suite and the host's bundle.
    ///   - processes: opens, lists and terminates processes.
    ///   - environment: the host's environment; its `APP_TEST_HOME` is
    ///     passed to every helper launched, so a host under a scratch home
    ///     starts its helpers under the same one, and nothing else of it is.
    ///   - arguments: passed to every helper launched. Nil: the quiet
    ///     presentation switch when this process presents quietly (a Debug
    ///     host driven quietly, or a test host, launches its helpers
    ///     quietly), else none.
    ///   - quitTimeout: how long a quit waits.
    public init(
        catalog: ApplicationSuiteHelperCatalog,
        processes: any ApplicationSuiteProcessControl = WorkspaceApplicationSuiteProcessControl(),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        arguments: [String]? = nil,
        quitTimeout: TimeInterval = 5
    ) {
        self.catalog = catalog
        self.processes = processes
        self.environment = environment
        self.arguments = arguments ?? Self.defaultArguments
        self.quitTimeout = quitTimeout
    }

    /// The environment a helper is launched with: the scratch home, when the
    /// host has one.
    var launchEnvironment: [String: String] {
        Self.launchEnvironment(from: environment)
    }

    /// The environment a suite app opened by another is given on top of
    /// the session's, from the opener's `environment`: its scratch home,
    /// when it has one, so the opened app runs on the same data area, and
    /// nothing else.
    static func launchEnvironment(from environment: [String: String]) -> [String: String] {
        guard let home = environment[AppStorageLocation.testHomeVariable], !home.isEmpty else { return [:] }
        return [AppStorageLocation.testHomeVariable: home]
    }

    /// The arguments a suite app opened by another is given when none are
    /// named: the quiet presentation switch when this process presents
    /// quietly (`QuietWindowPresentation.isEnabled`: a Debug build launched
    /// with the switch, or a test host), so an app it opens stays quiet too.
    static var defaultArguments: [String] {
        quietArguments(isOn: QuietWindowPresentation.isEnabled)
    }

    /// `-QuietWindowPresentation YES` when `isOn`, else nothing.
    static func quietArguments(isOn: Bool) -> [String] {
        isOn ? ["-\(QuietWindowPresentation.defaultsKey)", "YES"] : []
    }

    /// The pids running from the helper's URL inside the host.
    public func runningProcesses(ofHelperNamed name: String) -> [pid_t] {
        processes.runningProcesses(at: catalog.url(forHelperNamed: name))
    }

    /// Whether any of the suite's helpers is running.
    public var isAnyHelperRunning: Bool {
        catalog.definition.helpers.contains { !runningProcesses(ofHelperNamed: $0.name).isEmpty }
    }

    /// Launches the helper named `name` from its bundle inside the host and
    /// returns its pid. A helper already running from that bundle is not
    /// launched again: its pid is returned. Throws when the definition does
    /// not name the helper or its bundle is not in the host, and while an
    /// update is being installed (``isRefusingLaunches``).
    @discardableResult
    public func launch(_ name: String) async throws -> pid_t {
        guard catalog.definition.helpers.contains(where: { $0.name == name }) else {
            throw ApplicationSuiteLaunchError.unknownHelper(name)
        }
        guard !isRefusingLaunches else {
            Self.logger.info("not launching \(name, privacy: .public): an update is being installed")
            throw ApplicationSuiteLaunchError.updateInstalling(name)
        }
        if let task = launching[name] {
            return try await task.value
        }
        let url = catalog.url(forHelperNamed: name)
        guard catalog.installedHelper(named: name) != nil else {
            throw ApplicationSuiteLaunchError.helperNotInBundle(name: name, path: url.path)
        }
        if let running = processes.runningProcesses(at: url).first {
            return running
        }
        let processes = self.processes
        let environment = launchEnvironment
        let arguments = self.arguments
        let task = Task<pid_t, any Error> { @MainActor in
            try await processes.openApplication(at: url, environment: environment, arguments: arguments)
        }
        launching[name] = task
        defer { launching[name] = nil }
        do {
            let pid = try await task.value
            Self.logger.info("launched \(name, privacy: .public) pid \(pid)")
            return pid
        } catch {
            let reason = error.localizedDescription
            Self.logger.error("could not launch \(name, privacy: .public): \(reason, privacy: .public)")
            throw error
        }
    }

    /// Quits the helper named `name`: asks each process running from its
    /// bundle inside the host to quit and waits up to `quitTimeout` for them
    /// to end. A helper that is not running is left alone, with no error.
    @discardableResult
    public func quit(_ name: String) async -> ApplicationSuiteQuitResult {
        let pids = runningProcesses(ofHelperNamed: name)
        for pid in pids {
            processes.terminate(pid)
        }
        let stillRunning = await waitForExit(of: pids)
        for pid in stillRunning {
            Self.logger.error("\(name, privacy: .public) pid \(pid) did not quit")
        }
        return ApplicationSuiteQuitResult(name: name, pids: pids, stillRunning: stillRunning)
    }

    /// Quits every running helper of the suite, and never the host: the
    /// launches in flight are waited for first, so a helper being opened is
    /// quit too, then every running helper is asked to quit, by pid, and all
    /// of them are waited for together, up to `quitTimeout`. A helper that
    /// is not running is not asked. One result per helper, in the
    /// definition's order.
    @discardableResult
    public func quitAll() async -> [ApplicationSuiteQuitResult] {
        await waitForLaunchesInFlight()
        let running = catalog.definition.helpers.map { ($0.name, runningProcesses(ofHelperNamed: $0.name)) }
        for (_, pids) in running {
            for pid in pids {
                processes.terminate(pid)
            }
        }
        let stillRunning = Set(await waitForExit(of: running.flatMap(\.1)))
        return running.map { name, pids in
            let left = pids.filter(stillRunning.contains)
            for pid in left {
                Self.logger.error("\(name, privacy: .public) pid \(pid) did not quit")
            }
            return ApplicationSuiteQuitResult(name: name, pids: pids, stillRunning: left)
        }
    }

    /// Refuses every new launch until ``allowLaunches()``, then quits every
    /// helper, the launches already in flight included (``quitAll()``):
    /// what runs before an update replaces the host's bundle.
    @discardableResult
    public func refuseLaunchesForUpdateInstall() async -> [ApplicationSuiteQuitResult] {
        isRefusingLaunches = true
        return await quitAll()
    }

    /// Lets helpers be launched again: the update install ended without
    /// replacing the bundle, or its preparation was cancelled.
    public func allowLaunches() {
        isRefusingLaunches = false
    }

    /// Waits until no launch is in flight, including one started while an
    /// earlier one was waited for (possible only while launches are allowed).
    private func waitForLaunchesInFlight() async {
        var waited: [Task<pid_t, any Error>] = []
        while let task = launching.values.first(where: { !waited.contains($0) }) {
            waited.append(task)
            // A failed launch started nothing to quit; its error is the
            // launch's caller's.
            _ = try? await task.value
        }
    }

    private func waitForExit(of pids: [pid_t]) async -> [pid_t] {
        guard !pids.isEmpty else { return [] }
        let deadline = Date().addingTimeInterval(quitTimeout)
        var remaining = pids.filter { processes.isRunning($0) }
        while !remaining.isEmpty, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(50))
            remaining = remaining.filter { processes.isRunning($0) }
        }
        return remaining
    }
}

extension ApplicationSuiteHelperLauncher: Loggable {
    public static nonisolated let logger = makeLogger()
}
