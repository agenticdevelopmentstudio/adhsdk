import AgenticDeveloperHubSDKCore
import Foundation
import OSLog

/// The daemon's side of a suite: listens on its Mach service, admits only
/// callers signed by the suite's team, counts the apps attached, and in the
/// while-apps-run mode exits ``idleExitDelay`` after the last one goes.
///
/// **A start with no app** (launchd starts every registered login item at
/// login, whatever the mode) is told apart from an app's start on demand by
/// whether a connection arrives within ``startAttachWindow`` of ``resume()``:
/// an app's start is that app's own XPC message, queued on the Mach service
/// before the process exists and delivered as soon as the listener resumes,
/// so it arrives within milliseconds. In the while-apps-run mode, with no
/// connection by the end of the window, the daemon exits then, not
/// ``idleExitDelay`` later. At login it starts for that moment only.
///
/// A daemon's `main.swift` makes one and calls ``run()``. launchd started it
/// as a login item, so its Mach service is its bundle id
/// (`ApplicationSuiteDefinition.daemonMachServiceName`). It exits with status
/// 0, which launchd's keep-alive for a login item does not restart, so the
/// next app's call starts it again on demand.
public final class ApplicationSuiteDaemonListener: NSObject, @unchecked Sendable {

    /// The version the daemon reports.
    public let version: String

    /// How long the daemon waits, in the while-apps-run mode with no app
    /// attached, before it exits (under the 30 seconds of 4.3 b).
    public let idleExitDelay: TimeInterval

    /// How long after ``resume()`` the daemon waits for its first connection
    /// before it takes the start for one with no app (a login start) and, in
    /// the while-apps-run mode, exits: 2 seconds, well over the milliseconds
    /// an app's queued message takes to arrive, and far under the idle delay.
    public let startAttachWindow: TimeInterval

    /// The code-signing requirement callers must meet, or nil for none (an
    /// in-process test listener only).
    public let codeSigningRequirement: String?

    /// Restarts the daemon's launchd job once an update has replaced its
    /// bundle; started by ``resume()``. Nil under a test home, outside the
    /// daemon's own job, and for a test's in-process listener.
    public let bundleWatcher: ApplicationSuiteDaemonBundleWatcher?

    private let listener: NSXPCListener
    private let exitProcess: @Sendable () -> Void
    private let queue = DispatchQueue(label: "ApplicationSuiteDaemonListener")
    private var attached: Set<ObjectIdentifier> = []
    private var connections: [ObjectIdentifier: NSXPCConnection] = [:]
    private var mode: ApplicationSuiteDaemonRunMode
    private var idleExit: DispatchWorkItem?
    private var services: [String: NSXPCListenerEndpoint] = [:]
    private var sawConnection = false

    /// - Parameters:
    ///   - listener: `NSXPCListener(machServiceName:)` in the daemon; an
    ///     anonymous listener in a test.
    ///   - version: the version reported.
    ///   - runMode: the mode at start, from the suite's shared preferences.
    ///   - codeSigningRequirement: what a caller must be signed by
    ///     (``teamRequirement(teamIdentifier:)``).
    ///   - idleExitDelay: the wait before exiting with no app attached.
    ///   - startAttachWindow: the wait for a first connection after
    ///     ``resume()`` before a while-apps-run daemon exits at once.
    ///   - exitProcess: ends the process; `exit(0)` in the daemon.
    ///   - bundleWatcher: restarts the daemon from its bundle after an
    ///     update; by default the one for the running daemon
    ///     (``ApplicationSuiteDaemonBundleWatcher/forThisDaemon(bundle:environment:)``),
    ///     which is nil outside the daemon's own launchd job.
    public init(
        listener: NSXPCListener,
        version: String,
        runMode: ApplicationSuiteDaemonRunMode,
        codeSigningRequirement: String?,
        idleExitDelay: TimeInterval = 10,
        startAttachWindow: TimeInterval = 2,
        exitProcess: @escaping @Sendable () -> Void = { exit(0) },
        bundleWatcher: ApplicationSuiteDaemonBundleWatcher? = .forThisDaemon()
    ) {
        self.listener = listener
        self.version = version
        self.mode = runMode
        self.codeSigningRequirement = codeSigningRequirement
        self.idleExitDelay = idleExitDelay
        self.startAttachWindow = startAttachWindow
        self.exitProcess = exitProcess
        self.bundleWatcher = bundleWatcher
        super.init()
    }

    /// The listener for a suite's daemon: its Mach service, the suite's team
    /// requirement, the version from its bundle and the run mode stored in
    /// the suite's shared preferences (the definition's default when none is).
    /// - Parameters:
    ///   - allowsAnyCaller: admit every process in the session when the App
    ///     Group id has no team prefix; false by default, and then such a
    ///     definition throws instead
    ///     (``codeSigningRequirement(for:allowsAnyCaller:)``).
    ///   - exitProcess: ends the process when the daemon is done; `exit(0)`
    ///     by default, `{ raise(SIGTERM) }` for a daemon whose SIGTERM
    ///     handler shuts it down in order.
    /// - Throws: ``SetupError/noTeamIdentifier(appGroupID:)`` when the App
    ///   Group id names no team and `allowsAnyCaller` is false.
    public convenience init(
        definition: ApplicationSuiteDefinition,
        bundle: Bundle = .main,
        allowsAnyCaller: Bool = false,
        exitProcess: @escaping @Sendable () -> Void = { exit(0) }
    ) throws {
        let requirement = try Self.codeSigningRequirement(for: definition, allowsAnyCaller: allowsAnyCaller)
        let name = definition.daemonMachServiceName ?? bundle.bundleIdentifier ?? ""
        self.init(
            listener: NSXPCListener(machServiceName: name),
            version: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown",
            runMode: Self.storedRunMode(appGroupID: definition.appGroupID, default: definition.daemonDefaultRunMode),
            codeSigningRequirement: requirement,
            exitProcess: exitProcess,
            bundleWatcher: .forThisDaemon(bundle: bundle))
    }

    /// The requirement a suite's daemon admits callers by: its team's
    /// (``teamRequirement(teamIdentifier:)``), the team read from the App
    /// Group id's prefix. With no team there, nil (every caller) only when
    /// `allowsAnyCaller` says so; otherwise it throws, so a daemon never
    /// serves the whole session by accident.
    public static func codeSigningRequirement(
        for definition: ApplicationSuiteDefinition,
        allowsAnyCaller: Bool = false
    ) throws -> String? {
        if let team = definition.teamIdentifier { return teamRequirement(teamIdentifier: team) }
        guard allowsAnyCaller else { throw SetupError.noTeamIdentifier(appGroupID: definition.appGroupID) }
        return nil
    }

    /// The requirement that admits only code signed by Apple-issued
    /// certificates of `teamIdentifier`.
    public static func teamRequirement(teamIdentifier: String) -> String {
        "anchor apple generic and certificate leaf[subject.OU] = \"\(teamIdentifier)\""
    }

    /// The run mode in the suite's real shared preferences (the daemon runs
    /// under launchd, never a scratch home); `fallback`, the suite's default,
    /// when none is stored.
    public static func storedRunMode(
        appGroupID: String,
        default fallback: ApplicationSuiteDaemonRunMode = .defaultMode
    ) -> ApplicationSuiteDaemonRunMode {
        ApplicationSuiteDaemonRunMode(
            stored: UserDefaults(suiteName: appGroupID)?.string(forKey: ApplicationSuiteDaemonRunMode.key),
            default: fallback)
    }

    /// Whether the daemon should be on its way out: while apps run, with no
    /// app attached.
    public static func shouldExit(mode: ApplicationSuiteDaemonRunMode, attachedApps: Int) -> Bool {
        mode == .whileAppsRun && attachedApps == 0
    }

    /// Starts listening, the start window (a while-apps-run daemon that no
    /// app connects to within ``startAttachWindow`` exits then), the idle
    /// wait and the ``bundleWatcher``.
    public func resume() {
        if let codeSigningRequirement {
            listener.setConnectionCodeSigningRequirement(codeSigningRequirement)
        }
        listener.delegate = self
        listener.resume()
        queue.async { self.evaluate() }
        queue.asyncAfter(deadline: .now() + startAttachWindow) { [weak self] in
            self?.endStartWindow()
        }
        bundleWatcher?.start()
        Self.logger.info("daemon listening, version \(self.version, privacy: .public)")
    }

    /// Listens and runs until the process exits. Does not return.
    public func run() -> Never {
        resume()
        dispatchMain()
    }

    /// The endpoint of an anonymous listener, for a test's connection.
    public var endpoint: NSXPCListenerEndpoint { listener.endpoint }

    /// How many apps are attached now.
    public var attachedCount: Int { queue.sync { attached.count } }

    /// Ends every connection the daemon has accepted, as its going away
    /// would; for an in-process test of an app's recovery.
    public func dropConnections() {
        let all = queue.sync { Array(connections.values) }
        all.forEach { $0.invalidate() }
    }

    /// The run mode now.
    public var runMode: ApplicationSuiteDaemonRunMode { queue.sync { mode } }

    /// Hands `endpoint` out to callers asking for the service called `name`
    /// (``ApplicationSuiteDaemonXPC/serviceEndpoint(named:withReply:)``), in
    /// place of any endpoint published under that name before. A login item
    /// vends only its one Mach service, so its other XPC services are reached
    /// this way. Callable before or after ``resume()``.
    public func publish(service name: String, endpoint: NSXPCListenerEndpoint) {
        queue.sync { services[name] = endpoint }
        Self.logger.info("daemon publishes the service \(name, privacy: .public)")
    }

    /// The endpoint published under `name`, or nil.
    fileprivate func endpoint(named name: String) -> NSXPCListenerEndpoint? {
        queue.sync { services[name] }
    }

    // MARK: - From the sessions

    fileprivate func attach(_ session: Session, runMode: String) {
        queue.async {
            self.attached.insert(ObjectIdentifier(session))
            self.mode = self.requestedMode(runMode)
            self.evaluate()
        }
    }

    fileprivate func accepted(_ connection: NSXPCConnection, for session: Session) {
        // Safe to hand to `queue`: it is only stored and looked up there, and
        // the one call made on it later, `invalidate()`, may come from any thread.
        nonisolated(unsafe) let connection = connection
        queue.async {
            self.sawConnection = true
            self.connections[ObjectIdentifier(session)] = connection
        }
    }

    /// The end of the start window, on `queue`: a while-apps-run daemon that
    /// no app has connected to was started with no app (at login), so it
    /// exits now rather than ``idleExitDelay`` later. A connection in the
    /// window (an app's start on demand, or a tool fetching an endpoint)
    /// leaves the ordinary idle exit in charge.
    private func endStartWindow() {
        guard !sawConnection, Self.shouldExit(mode: mode, attachedApps: attached.count) else { return }
        Self.logger.info("started with no app of the suite (a login start) while apps run: exiting at once")
        idleExit?.cancel()
        idleExit = nil
        exitProcess()
    }

    fileprivate func detach(_ session: Session) {
        queue.async {
            self.connections[ObjectIdentifier(session)] = nil
            self.attached.remove(ObjectIdentifier(session))
            self.evaluate()
        }
    }

    fileprivate func setRunMode(_ runMode: String) {
        queue.async {
            self.mode = self.requestedMode(runMode)
            self.evaluate()
        }
    }

    /// The mode a caller asked for, or, for a value that names no mode, the
    /// mode the daemon is in: the one it started with (the suite's default
    /// when none is stored) or the last valid one asked for. An unrecognised
    /// value never switches an at-login daemon to while-apps-run. On `queue`.
    private func requestedMode(_ raw: String) -> ApplicationSuiteDaemonRunMode {
        if let requested = ApplicationSuiteDaemonRunMode(rawValue: raw) { return requested }
        Self.logger.warning(
            "ignored unknown run mode \(raw, privacy: .public); staying \(self.mode.rawValue, privacy: .public)")
        return mode
    }

    fileprivate func terminateSoon() {
        queue.asyncAfter(deadline: .now() + 0.2) { self.exitProcess() }
    }

    fileprivate var status: (pid: Int32, version: String, mode: String) {
        (getpid(), version, queue.sync { mode.rawValue })
    }

    /// Schedules or cancels the idle exit; on `queue`.
    private func evaluate() {
        guard Self.shouldExit(mode: mode, attachedApps: attached.count) else {
            idleExit?.cancel()
            idleExit = nil
            return
        }
        guard idleExit == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.idleExit = nil
            guard Self.shouldExit(mode: self.mode, attachedApps: self.attached.count) else { return }
            Self.logger.info("no app of the suite attached: exiting")
            self.exitProcess()
        }
        idleExit = work
        queue.asyncAfter(deadline: .now() + idleExitDelay, execute: work)
    }
}

extension ApplicationSuiteDaemonListener: NSXPCListenerDelegate {
    public func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        let session = Session(daemon: self)
        connection.exportedInterface = NSXPCInterface(with: ApplicationSuiteDaemonXPC.self)
        connection.exportedObject = session
        connection.invalidationHandler = { [weak self] in self?.detach(session) }
        connection.interruptionHandler = { [weak self] in self?.detach(session) }
        accepted(connection, for: session)
        connection.resume()
        return true
    }
}

extension ApplicationSuiteDaemonListener {

    /// Why a suite's daemon listener could not be made.
    public enum SetupError: Error, Sendable, Equatable, LocalizedError {
        /// The App Group id has no team prefix, so no caller requirement can
        /// be built, and the caller did not opt in to admitting every process.
        case noTeamIdentifier(appGroupID: String)

        public var errorDescription: String? {
            switch self {
            case let .noTeamIdentifier(appGroupID):
                "The App Group id \(appGroupID) has no team prefix, so the daemon cannot require its callers "
                    + "to be signed by the suite's team; refusing to admit every process "
                    + "(pass allowsAnyCaller: true to allow it)."
            }
        }
    }

    /// One connection's exported object.
    final class Session: NSObject, ApplicationSuiteDaemonXPC, @unchecked Sendable {
        private weak var daemon: ApplicationSuiteDaemonListener?

        init(daemon: ApplicationSuiteDaemonListener) {
            self.daemon = daemon
        }

        func daemonStatus(withReply reply: @escaping @Sendable (Int32, String, String) -> Void) {
            let status = daemon?.status
                ?? (pid: getpid(), version: "unknown", mode: ApplicationSuiteDaemonRunMode.defaultMode.rawValue)
            reply(status.pid, status.version, status.mode)
        }

        func attach(appName: String, runMode: String, withReply reply: @escaping @Sendable (Int32) -> Void) {
            daemon?.attach(self, runMode: runMode)
            ApplicationSuiteDaemonListener.logger.info("\(appName, privacy: .public) attached")
            reply(getpid())
        }

        func setRunMode(_ runMode: String, withReply reply: @escaping @Sendable () -> Void) {
            daemon?.setRunMode(runMode)
            reply()
        }

        func echo(_ text: String, withReply reply: @escaping @Sendable (String, Int32) -> Void) {
            reply(text, getpid())
        }

        func serviceEndpoint(
            named name: String, withReply reply: @escaping @Sendable (NSXPCListenerEndpoint?) -> Void
        ) {
            reply(daemon?.endpoint(named: name))
        }

        func terminate(withReply reply: @escaping @Sendable () -> Void) {
            reply()
            daemon?.terminateSoon()
        }
    }
}

extension ApplicationSuiteDaemonListener: Loggable {
    public static nonisolated let logger = makeLogger()
}
