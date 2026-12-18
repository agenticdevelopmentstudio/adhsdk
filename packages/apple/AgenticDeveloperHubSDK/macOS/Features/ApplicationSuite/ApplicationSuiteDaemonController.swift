import AgenticDeveloperHubSDKCore
import Combine
import Foundation
import OSLog

/// An app's side of its suite's daemon: registers it (the host only), keeps
/// the app attached over XPC, reports its state for the Daemon panel, keeps
/// the shared run mode, and recovers or prompts when the daemon stops.
///
/// - At launch (``start()``): a bundle without the daemon is reported and
///   nothing more is tried. An app that may not connect (a scratch home that
///   did not opt in) reads the login item's state and makes no XPC call. The host registers a login item that is not
///   registered, unless registration is not allowed (a scratch home). A
///   login item waiting for approval gets the prompt; otherwise the app
///   attaches, which starts the daemon on demand.
/// - When an attached connection is lost: still enabled, the app attaches
///   again within ``recoveryLimit``, with no prompt; needing approval, it
///   prompts once for that state and starts nothing; not in the bundle, it
///   reports it and stops.
/// - The run mode is the suite's shared value; setting it here tells the
///   daemon, and a change another app makes reaches this one through the
///   shared preferences.
@MainActor
public final class ApplicationSuiteDaemonController: ApplicationSuiteDaemonControlling {

    /// The daemon.
    public let daemon: ApplicationSuiteMember
    /// This app's name.
    public let appName: String
    /// The suite's name (the host's), for the prompt.
    public let suiteName: String
    /// Whether this app is the host, the only app that registers.
    public let isHost: Bool
    /// Whether register and unregister may be called: never under a scratch
    /// home unless the app opted in for a live check.
    public let allowsRegistration: Bool
    /// Whether the app may connect to the daemon over XPC at all: never under
    /// a scratch home unless the app opted in to connect or to register.
    /// Without it the state is read from the bundle and the login item only.
    public let connects: Bool
    /// The run mode used while the suite has stored none (the definition's
    /// `daemonDefaultRunMode`).
    public let defaultRunMode: ApplicationSuiteDaemonRunMode
    /// The longest a recovery or a start keeps trying to attach.
    public let recoveryLimit: TimeInterval
    /// The wait between two attempts to attach.
    public let retryInterval: TimeInterval
    /// How often a login item waiting for approval is read again, so the
    /// app attaches once the user allows it.
    public let approvalPollInterval: TimeInterval
    /// The XPC client, one for the app's run.
    public let client: ApplicationSuiteDaemonClient
    /// The version of the daemon in the host's bundle
    /// (`CFBundleShortVersionString`), or nil when it cannot be read. The
    /// host restarts a running daemon that reports another version, one
    /// left running from a bundle an update replaced.
    public let bundledDaemonVersion: String?

    public private(set) var state: ApplicationSuiteDaemonState
    public var daemonName: String { daemon.name }

    private let daemonInBundle: Bool
    private let registration: any ApplicationSuiteDaemonRegistering
    private let sharedPreferences: ApplicationSuiteSharedPreferences
    private let alertPresenter: any ApplicationSuiteDaemonAlertPresenting
    private var observers: [@MainActor () -> Void] = []
    private var subscription: AnyCancellable?
    private var isAttached = false
    private var isRecovering = false
    private var promptedForApproval = false
    private var reportedMissing = false
    private var approvalPoll: Task<Void, Never>?
    /// Set while an update is being installed (``stopForUpdateInstall()``):
    /// no connection is made, so nothing starts the daemon from the bundle
    /// while it is replaced.
    private var isHeldForUpdate = false

    /// Whether a connection may be made now: ``connects``, and no update
    /// being installed.
    private var mayConnect: Bool { connects && !isHeldForUpdate }

    /// - Parameters:
    ///   - daemon: the suite's daemon.
    ///   - appName: this app.
    ///   - suiteName: the suite's name, for the prompt.
    ///   - isHost: whether this app is the host.
    ///   - daemonInBundle: whether `<host>/Contents/Library/LoginItems/<daemon>.app` exists.
    ///   - registration: registers and reads the login item.
    ///   - client: the XPC client.
    ///   - sharedPreferences: the suite's shared preferences (the run mode,
    ///     the host's published registration).
    ///   - alertPresenter: shows the Login Items prompt.
    ///   - allowsRegistration: false under a scratch home.
    ///   - connects: false under a scratch home unless the app opted in; then
    ///     no XPC connection is made.
    ///   - defaultRunMode: the suite's run mode while none is stored.
    ///   - recoveryLimit: how long a recovery tries (10 s, 4.5 a).
    ///   - retryInterval: the wait between attempts.
    ///   - bundledDaemonVersion: the bundled daemon's version; nil: unknown,
    ///     and no running daemon is restarted for its version.
    public init(
        daemon: ApplicationSuiteMember,
        appName: String,
        suiteName: String,
        isHost: Bool,
        daemonInBundle: Bool,
        registration: any ApplicationSuiteDaemonRegistering,
        client: ApplicationSuiteDaemonClient,
        sharedPreferences: ApplicationSuiteSharedPreferences,
        alertPresenter: any ApplicationSuiteDaemonAlertPresenting,
        allowsRegistration: Bool,
        connects: Bool = true,
        defaultRunMode: ApplicationSuiteDaemonRunMode = .defaultMode,
        recoveryLimit: TimeInterval = 9,
        retryInterval: TimeInterval = 0.5,
        approvalPollInterval: TimeInterval = 3,
        bundledDaemonVersion: String? = nil
    ) {
        self.daemon = daemon
        self.appName = appName
        self.suiteName = suiteName
        self.isHost = isHost
        self.daemonInBundle = daemonInBundle
        self.registration = registration
        self.client = client
        self.sharedPreferences = sharedPreferences
        self.alertPresenter = alertPresenter
        self.allowsRegistration = allowsRegistration
        self.connects = connects
        self.defaultRunMode = defaultRunMode
        self.recoveryLimit = recoveryLimit
        self.retryInterval = retryInterval
        self.approvalPollInterval = approvalPollInterval
        self.bundledDaemonVersion = bundledDaemonVersion
        self.state = daemonInBundle ? .notRegistered : .notFoundInBundle
        client.onConnectionLost { [weak self] loss in
            Task { @MainActor in await self?.connectionLost(loss) }
        }
        subscription = sharedPreferences.changes.sink { [weak self] key in
            self?.sharedValueChanged(key)
        }
    }

    // MARK: - Run mode

    public var runMode: ApplicationSuiteDaemonRunMode {
        let stored = sharedPreferences.defaults.string(forKey: ApplicationSuiteDaemonRunMode.key)
        return ApplicationSuiteDaemonRunMode(stored: stored, default: defaultRunMode)
    }

    public func setRunMode(_ mode: ApplicationSuiteDaemonRunMode) {
        sharedPreferences.defaults.set(mode.rawValue, forKey: ApplicationSuiteDaemonRunMode.key)
        sharedPreferences.noteLocalChange(keys: [ApplicationSuiteDaemonRunMode.key])
        if mode == .atLogin, daemonInBundle {
            let status = registration.status(identifier: daemon.bundleIdentifier)
            if status == .notRegistered || status == .notFound { registerIfAllowed() }
        }
        tellDaemonRunMode()
        notify()
    }

    private func tellDaemonRunMode() {
        guard isAttached else { return }
        let mode = runMode, client = client
        Task { try? await client.setRunMode(mode) }
    }

    private func sharedValueChanged(_ key: String) {
        switch key {
        case ApplicationSuiteDaemonRunMode.key:
            tellDaemonRunMode()
            notify()
        case SharedSettingKeys.daemonLoginItemStatus where !isHost:
            Task { await refresh() }
        default:
            break
        }
    }

    // MARK: - Launch

    /// The launch path: report a missing daemon, register (the host), prompt
    /// for approval, or attach.
    public func start() async {
        guard daemonInBundle else { return reportMissing() }
        var status = registration.status(identifier: daemon.bundleIdentifier)
        if status == .notRegistered || status == .notFound {
            registerIfAllowed()
            status = registration.status(identifier: daemon.bundleIdentifier)
        }
        publish(status)
        guard mayConnect else { return setState(Self.stateWithoutAnswer(status)) }
        if status == .requiresApproval { return enterNeedsApproval() }
        let deadline = Date().addingTimeInterval(status == .enabled ? recoveryLimit : 0)
        if await !attach(until: deadline) {
            return await settleAfterFailedAttach(notPID: nil)
        }
        await restartIfOutdated()
    }

    /// The host, once attached at launch: a running daemon whose version is
    /// not the bundled one's (left running from a bundle an update replaced)
    /// is restarted once, as Restart does, so the bundle's daemon runs.
    /// Only the host that registers the daemon does it: a helper, or a
    /// scratch home's copy that only connects, never stops a daemon.
    private func restartIfOutdated() async {
        guard isHost, allowsRegistration, let bundled = bundledDaemonVersion,
              case let .running(pid, version) = state, version != "unknown", version != bundled
        else { return }
        let name = daemon.name
        Self.logger.info("""
            \(name, privacy: .public) \(version, privacy: .public) runs, the bundle holds \
            \(bundled, privacy: .public): restarting it
            """)
        await restart(oldPID: pid)
    }

    /// Reads the state afresh: the bundle, the registration and whether the
    /// daemon answers. A daemon that answers while this app is not attached
    /// to it (a helper told of the host's new registration, a daemon started
    /// by another app) is attached to, so its later loss is noticed and
    /// recovered from; running is shown only for a daemon this app is
    /// attached to.
    public func refresh() async {
        await refresh(notPID: nil)
    }

    /// ``refresh()``, a daemon answering with `notPID` (one on its way out)
    /// counting as no answer. When the daemon answers and the app is not
    /// attached, it attaches once; when that fails the state is the login
    /// item's alone. While a recovery is attaching, the recovery settles
    /// the state and this leaves it as it is.
    private func refresh(notPID: Int32?) async {
        guard daemonInBundle else { return setState(.notFoundInBundle) }
        let status = registration.status(identifier: daemon.bundleIdentifier)
        publish(status)
        if status == .requiresApproval { return setState(.needsApproval) }
        if mayConnect, let answer = try? await client.status(), answer.pid != notPID {
            if isAttached { return setState(.running(pid: answer.pid, version: answer.version)) }
            if isRecovering { return }
            if await attach(until: Date(), notPID: notPID) { return }
        }
        setState(Self.stateWithoutAnswer(status))
    }

    /// The state a login item's status gives when no daemon answers (or none
    /// is asked).
    nonisolated static func stateWithoutAnswer(
        _ status: ApplicationSuiteLoginItemStatus
    ) -> ApplicationSuiteDaemonState {
        switch status {
        case .requiresApproval: .needsApproval
        case .enabled: .registeredNotRunning
        case .notRegistered, .notFound: .notRegistered
        }
    }

    // MARK: - Panel actions

    public func performAction() async {
        guard mayConnect else { return await refresh() }
        switch state {
        case let .running(oldPID, _):
            await restart(oldPID: oldPID)
        case .registeredNotRunning:
            if await !attach(until: Date().addingTimeInterval(recoveryLimit)) {
                await settleAfterFailedAttach(notPID: nil)
            }
        case .notRegistered:
            registerIfAllowed()
            publish(registration.status(identifier: daemon.bundleIdentifier))
            if await !attach(until: Date().addingTimeInterval(allowsRegistration ? recoveryLimit : 0)) {
                await settleAfterFailedAttach(notPID: nil)
            }
        case .needsApproval, .notFoundInBundle:
            return
        }
    }

    /// Unregisters the login item (the host, when registration is allowed),
    /// which stops the daemon, closes the app's connection to it and takes
    /// the state from the login item alone: a daemon still answering while
    /// it shuts down is on its way out, not running. With nothing registered
    /// it changes nothing and the state is not registered; when unregistering
    /// fails, or the app may not unregister, it reads the state again.
    public func unregister() async {
        guard isHost, allowsRegistration, daemonInBundle else { return await refresh() }
        do {
            try registration.unregister(identifier: daemon.bundleIdentifier)
        } catch {
            let name = daemon.name, reason = error.localizedDescription
            Self.logger.error("\(name, privacy: .public) could not be unregistered: \(reason, privacy: .public)")
            return await refresh()
        }
        isAttached = false
        client.invalidate()
        let status = registration.status(identifier: daemon.bundleIdentifier)
        publish(status)
        setState(Self.stateWithoutAnswer(status))
    }

    public func openLoginItemsSettings() {
        registration.openLoginItemsSettings()
    }

    // MARK: - Updates

    /// Before an update replaces the host's bundle (the host, when it
    /// registers the daemon): the running daemon is told to exit, as Restart
    /// does, and no connection is made until ``resumeAfterUpdateInstall()``,
    /// so no daemon runs, serves or launches a helper from the bundle while
    /// it is replaced. The login item stays registered: after the update an
    /// at-login daemon is started again by the next app or CLI that attaches
    /// (the relaunched host first) or at the next login.
    public func stopForUpdateInstall() async {
        guard isHost, allowsRegistration, daemonInBundle, !isHeldForUpdate else { return }
        let wasConnecting = mayConnect
        isHeldForUpdate = true
        guard wasConnecting else { return }
        isAttached = false
        try? await client.terminate()
        client.invalidate()
        setState(Self.stateWithoutAnswer(registration.status(identifier: daemon.bundleIdentifier)))
        let name = daemon.name
        Self.logger.info("\(name, privacy: .public) stopped for an update install")
    }

    /// The update ended without replacing the bundle (Sparkle aborted it):
    /// connections are allowed again and the launch path runs, which starts
    /// the daemon again.
    public func resumeAfterUpdateInstall() async {
        guard isHeldForUpdate else { return }
        isHeldForUpdate = false
        await start()
    }

    public func addObserver(_ observer: @escaping @MainActor () -> Void) {
        observers.append(observer)
    }

    // MARK: - Recovery

    /// The connection went. Only a connection that was attached counts, so a
    /// failed attempt to attach never sets off another.
    public func connectionLost(_ loss: ApplicationSuiteDaemonClient.Loss) async {
        guard isAttached, !isRecovering else { return }
        isAttached = false
        isRecovering = true
        defer { isRecovering = false }
        guard daemonInBundle else { return reportMissing() }
        let status = registration.status(identifier: daemon.bundleIdentifier)
        publish(status)
        switch status {
        case .requiresApproval:
            enterNeedsApproval()
        case .notRegistered, .notFound:
            setState(.notRegistered)
        case .enabled:
            setState(.registeredNotRunning)
            if await !attach(until: Date().addingTimeInterval(recoveryLimit)) {
                let name = daemon.name
                Self.logger.error("\(name, privacy: .public) did not come back within the recovery limit")
            }
        }
    }

    // MARK: - Steps

    /// Restart: the old daemon replies, then exits; attaching before it has
    /// gone would only reach it again, so wait for another pid.
    private func restart(oldPID: Int32) async {
        isAttached = false
        try? await client.terminate()
        client.invalidate()
        if await !attach(until: Date().addingTimeInterval(recoveryLimit), notPID: oldPID) {
            await settleAfterFailedAttach(notPID: oldPID)
        }
    }

    /// Attaches, trying until `deadline` (once when it has passed). With
    /// `notPID`, a daemon answering with that pid (one on its way out) does
    /// not count.
    private func attach(until deadline: Date, notPID: Int32? = nil) async -> Bool {
        guard mayConnect else { return false }
        repeat {
            do {
                let pid = try await client.attach(appName: appName, runMode: runMode)
                if let notPID, pid == notPID {
                    client.invalidate()
                    throw ApplicationSuiteDaemonError.notRunning(daemon: daemon.name, reason: "still exiting")
                }
                isAttached = true
                let version = (try? await client.status())?.version ?? "unknown"
                setState(.running(pid: pid, version: version))
                return true
            } catch {
                guard Date() < deadline else { break }
                try? await Task.sleep(nanoseconds: UInt64(retryInterval * 1_000_000_000))
            }
        } while Date() < deadline
        return false
    }

    /// After an attach that failed: reads the state again, so a state left
    /// over from before (a restarted daemon's old pid) is never shown, a
    /// daemon answering with `notPID` counting as none. A daemon that does
    /// answer is attached once more by the refresh, so its loss is recovered
    /// from; when that fails too, the state is the login item's alone.
    private func settleAfterFailedAttach(notPID: Int32?) async {
        await refresh(notPID: notPID)
    }

    private func registerIfAllowed() {
        guard allowsRegistration, daemonInBundle else { return }
        do {
            try registration.register(identifier: daemon.bundleIdentifier)
        } catch {
            let name = daemon.name, reason = error.localizedDescription
            Self.logger.error("\(name, privacy: .public) could not be registered: \(reason, privacy: .public)")
        }
    }

    /// The host tells the helpers what `SMAppService` said.
    private func publish(_ status: ApplicationSuiteLoginItemStatus) {
        guard isHost else { return }
        let key = SharedSettingKeys.daemonLoginItemStatus
        guard sharedPreferences.defaults.string(forKey: key) != status.rawValue else { return }
        sharedPreferences.defaults.set(status.rawValue, forKey: key)
        sharedPreferences.noteLocalChange(keys: [key])
    }

    /// Needs approval: one prompt for the state, no start, and a watch for
    /// the user allowing it, after which the launch path runs again.
    private func enterNeedsApproval() {
        setState(.needsApproval)
        promptForApproval()
        guard approvalPoll == nil else { return }
        let interval = UInt64(approvalPollInterval * 1_000_000_000)
        approvalPoll = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: interval)
                guard let self else { return }
                let status = self.registration.status(identifier: self.daemon.bundleIdentifier)
                guard status != .requiresApproval else { continue }
                self.approvalPoll = nil
                await self.start()
                return
            }
        }
    }

    private func promptForApproval() {
        guard !promptedForApproval else { return }
        promptedForApproval = true
        if alertPresenter.presentLoginItemOff(daemonName: daemon.name, appName: appName, suiteName: suiteName) {
            registration.openLoginItemsSettings()
        }
    }

    private func reportMissing() {
        setState(.notFoundInBundle)
        guard !reportedMissing else { return }
        reportedMissing = true
        let name = daemon.name
        Self.logger.error("\(name, privacy: .public) is not in the app bundle; nothing to start")
    }

    private func setState(_ next: ApplicationSuiteDaemonState) {
        if next.isRunning { promptedForApproval = false }
        guard next != state else { return }
        state = next
        notify()
    }

    private func notify() {
        observers.forEach { $0() }
    }
}

extension ApplicationSuiteDaemonController: Loggable {
    public static nonisolated let logger = makeLogger()
}
