import AgenticDeveloperHubSDKCore
import Foundation
import OSLog

/// The daemon's side of an update: a suite's daemon keeps running while an
/// update replaces the host's bundle (Claude Code's `/mcp` stays up, an
/// at-login daemon stays running), and restarts itself from the new bundle
/// once it sees the bundle change.
///
/// It reads its own bundle's `Contents/Info.plist` every ``pollInterval``.
/// When the on-disk `CFBundleShortVersionString` or `CFBundleVersion` differs
/// from the running one, and has read the same for ``settleDelay`` (so a
/// bundle still being written is not taken), it has launchd restart its own
/// job (`launchctl kickstart -k gui/<uid>/<label>`), the label read from the
/// job's environment (`XPC_SERVICE_NAME`), never spelled. launchd starts the
/// new bundle's executable, which reads the stored run mode again. An attempt
/// is not repeated within ``retryDelay``.
///
/// ``ApplicationSuiteDaemonListener`` starts one when it resumes, so every
/// suite daemon has it; ``forThisDaemon(bundle:environment:)`` makes none
/// under a test home or outside the daemon's own launchd job.
public final class ApplicationSuiteDaemonBundleWatcher: @unchecked Sendable {

    /// The daemon bundle watched.
    public let bundleURL: URL
    /// The version the daemon runs, read when it started.
    public let running: Version
    /// The daemon's launchd job label.
    public let jobLabel: String
    /// The wait between reads of the bundle.
    public let pollInterval: TimeInterval
    /// How long a changed version must read the same before the restart.
    public let settleDelay: TimeInterval
    /// The wait before a restart is attempted again.
    public let retryDelay: TimeInterval

    private let now: @Sendable () -> Date
    private let readVersion: @Sendable (URL) -> Version?
    private let restartJob: @Sendable (String) throws -> Void
    private let queue = DispatchQueue(label: "ApplicationSuiteDaemonBundleWatcher")
    private var timer: DispatchSourceTimer?
    private var pending: (version: Version, since: Date)?
    private var notBefore: Date?

    /// - Parameters:
    ///   - bundleURL: the daemon's bundle.
    ///   - running: the version running now.
    ///   - jobLabel: the daemon's launchd job label.
    ///   - pollInterval: the wait between reads.
    ///   - settleDelay: how long a changed version must hold.
    ///   - retryDelay: the wait before another restart attempt.
    ///   - now: the clock.
    ///   - readVersion: reads a bundle's version from disk.
    ///   - restartJob: restarts the job with this label
    ///     (``kickstart(jobLabel:)``).
    public init(
        bundleURL: URL,
        running: Version,
        jobLabel: String,
        pollInterval: TimeInterval = 15,
        settleDelay: TimeInterval = 5,
        retryDelay: TimeInterval = 60,
        now: @escaping @Sendable () -> Date = { Date() },
        readVersion: @escaping @Sendable (URL) -> Version? = { Version.read(bundleAt: $0) },
        restartJob: @escaping @Sendable (String) throws -> Void = { try kickstart(jobLabel: $0) }
    ) {
        self.bundleURL = bundleURL
        self.running = running
        self.jobLabel = jobLabel
        self.pollInterval = pollInterval
        self.settleDelay = settleDelay
        self.retryDelay = retryDelay
        self.now = now
        self.readVersion = readVersion
        self.restartJob = restartJob
    }

    /// The watcher for the daemon running in `bundle`, or nil: under a test
    /// home (`APP_TEST_HOME`), when the process is not its own launchd job
    /// (no `XPC_SERVICE_NAME`, or one that is not the bundle's identifier,
    /// as a process started from a shell or an app has), or when the running
    /// version cannot be read.
    public static func forThisDaemon(
        bundle: Bundle = .main,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> ApplicationSuiteDaemonBundleWatcher? {
        guard let label = jobLabel(environment: environment, bundleIdentifier: bundle.bundleIdentifier),
              let running = Version(info: bundle.infoDictionary ?? [:])
        else { return nil }
        return ApplicationSuiteDaemonBundleWatcher(bundleURL: bundle.bundleURL, running: running, jobLabel: label)
    }

    /// The launchd job label this process runs under, or nil: under a test
    /// home, with no `XPC_SERVICE_NAME` (or launchd's `0` for none), or when
    /// it is not `bundleIdentifier`, so only a login item's own job (labelled
    /// with its bundle id) is ever restarted.
    public static func jobLabel(environment: [String: String], bundleIdentifier: String?) -> String? {
        if let home = environment[AppStorageLocation.testHomeVariable], !home.isEmpty { return nil }
        guard let label = environment["XPC_SERVICE_NAME"], !label.isEmpty, label != "0",
              label == bundleIdentifier
        else { return nil }
        return label
    }

    /// Starts reading the bundle every ``pollInterval``.
    public func start() {
        queue.sync {
            guard timer == nil else { return }
            let source = DispatchSource.makeTimerSource(queue: queue)
            source.schedule(deadline: .now() + pollInterval, repeating: pollInterval, leeway: .seconds(1))
            source.setEventHandler { [weak self] in self?.evaluate() }
            timer = source
            source.resume()
        }
        Self.logger.info("""
            watching \(self.bundleURL.path, privacy: .public) for a version other than \
            \(self.running.description, privacy: .public)
            """)
    }

    /// Stops reading the bundle.
    public func stop() {
        queue.sync {
            timer?.cancel()
            timer = nil
        }
    }

    /// Reads the bundle once, as each tick does, and restarts the job when
    /// it is due.
    public func check() {
        queue.sync { evaluate() }
    }

    /// One tick; on `queue`.
    private func evaluate() {
        guard let onDisk = readVersion(bundleURL) else { return }
        guard onDisk != running else {
            pending = nil
            return
        }
        let time = now()
        guard let seen = pending, seen.version == onDisk else {
            pending = (onDisk, time)
            return
        }
        guard time.timeIntervalSince(seen.since) >= settleDelay else { return }
        if let notBefore, time < notBefore { return }
        notBefore = time.addingTimeInterval(retryDelay)
        Self.logger.info("""
            the bundle holds \(onDisk.description, privacy: .public), this daemon runs \
            \(self.running.description, privacy: .public): restarting \(self.jobLabel, privacy: .public)
            """)
        do {
            try restartJob(jobLabel)
        } catch {
            Self.logger.error("""
                could not restart \(self.jobLabel, privacy: .public): \
                \(error.localizedDescription, privacy: .public)
                """)
        }
    }

    /// Has launchd restart the job `label` in this user's GUI domain,
    /// killing this instance: `launchctl kickstart -k gui/<uid>/<label>`.
    /// - Throws: ``RestartError`` when launchctl cannot run or fails.
    public static func kickstart(jobLabel label: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["kickstart", "-k", "gui/\(getuid())/\(label)"]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw RestartError.launchctlFailed(status: process.terminationStatus)
        }
    }
}

extension ApplicationSuiteDaemonBundleWatcher {

    /// A bundle's version: its `CFBundleShortVersionString` and
    /// `CFBundleVersion`.
    public struct Version: Sendable, Equatable, CustomStringConvertible {
        public let shortVersion: String?
        public let build: String?

        public init(shortVersion: String?, build: String?) {
            self.shortVersion = shortVersion
            self.build = build
        }

        /// The version an Info.plist dictionary names, or nil when it names
        /// neither key.
        public init?(info: [String: Any]) {
            let short = info["CFBundleShortVersionString"] as? String
            let build = info["CFBundleVersion"] as? String
            guard short != nil || build != nil else { return nil }
            self.init(shortVersion: short, build: build)
        }

        /// The version of the bundle at `url`, read from its
        /// `Contents/Info.plist` each time (never a cached `Bundle`), or nil
        /// when it cannot be read.
        public static func read(bundleAt url: URL) -> Version? {
            let plist = url.appendingPathComponent("Contents/Info.plist")
            guard let data = try? Data(contentsOf: plist),
                  let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            else { return nil }
            return Version(info: info)
        }

        public var description: String { "\(shortVersion ?? "?") (\(build ?? "?"))" }
    }

    /// Why the job could not be restarted.
    public enum RestartError: Error, Sendable, Equatable, LocalizedError {
        /// launchctl exited with `status`.
        case launchctlFailed(status: Int32)

        public var errorDescription: String? {
            switch self {
            case let .launchctlFailed(status): "launchctl kickstart exited with status \(status)"
            }
        }
    }
}

extension ApplicationSuiteDaemonBundleWatcher: Loggable {
    public static nonisolated let logger = makeLogger()
}
