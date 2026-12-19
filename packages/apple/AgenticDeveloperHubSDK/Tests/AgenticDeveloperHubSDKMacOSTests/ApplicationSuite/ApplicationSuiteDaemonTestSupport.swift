import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit
import Foundation

/// A login item registration the tests control: the status it reports and
/// every call made to it, never `SMAppService`.
@MainActor
final class FakeDaemonRegistration: ApplicationSuiteDaemonRegistering {

    enum Call: Equatable {
        case status(String)
        case register(String)
        case unregister(String)
        case openLoginItemsSettings
    }

    var currentStatus: ApplicationSuiteLoginItemStatus
    /// The status a successful register leaves.
    var statusAfterRegister: ApplicationSuiteLoginItemStatus = .enabled
    private(set) var calls: [Call] = []

    init(status: ApplicationSuiteLoginItemStatus = .notRegistered) {
        currentStatus = status
    }

    var registerCalls: Int { calls.filter { if case .register = $0 { true } else { false } }.count }
    var unregisterCalls: Int { calls.filter { if case .unregister = $0 { true } else { false } }.count }
    var statusCalls: Int { calls.filter { if case .status = $0 { true } else { false } }.count }
    var openedLoginItems: Int { calls.filter { $0 == .openLoginItemsSettings }.count }

    func status(identifier: String) -> ApplicationSuiteLoginItemStatus {
        calls.append(.status(identifier))
        return currentStatus
    }

    func register(identifier: String) throws {
        calls.append(.register(identifier))
        currentStatus = statusAfterRegister
    }

    func unregister(identifier: String) throws {
        calls.append(.unregister(identifier))
        currentStatus = .notRegistered
    }

    func openLoginItemsSettings() {
        calls.append(.openLoginItemsSettings)
    }
}

/// Records each connection asked for and points it at an in-process
/// daemon's anonymous listener (or, with none, at a Mach service nobody
/// vends, which fails at lookup).
final class RecordingDaemonConnector: ApplicationSuiteDaemonConnecting, @unchecked Sendable {
    private let lock = NSLock()
    private var endpoint: NSXPCListenerEndpoint?
    private var names: [String] = []

    init(endpoint: NSXPCListenerEndpoint? = nil) {
        self.endpoint = endpoint
    }

    /// Connections made from now on reach `endpoint`.
    func point(at endpoint: NSXPCListenerEndpoint?) {
        lock.withLock { self.endpoint = endpoint }
    }

    var connectionsMade: Int { lock.withLock { names.count } }
    var machServiceNames: [String] { lock.withLock { names } }

    func makeConnection(machServiceName: String) -> NSXPCConnection {
        let target = lock.withLock { () -> NSXPCListenerEndpoint? in
            names.append(machServiceName)
            return endpoint
        }
        if let target { return NSXPCConnection(listenerEndpoint: target) }
        return NSXPCConnection(machServiceName: "com.agenticdevelopmentstudio.tests.nobody-\(UUID().uuidString)")
    }
}

/// Records each connection loss a client reports, from any thread.
final class LossRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var losses: [ApplicationSuiteDaemonClient.Loss] = []

    func record(_ loss: ApplicationSuiteDaemonClient.Loss) {
        lock.withLock { losses.append(loss) }
    }

    var all: [ApplicationSuiteDaemonClient.Loss] { lock.withLock { losses } }
}

/// Records each Login Items prompt and answers as told.
@MainActor
final class RecordingDaemonAlert: ApplicationSuiteDaemonAlertPresenting {
    private(set) var shown: [(daemon: String, app: String)] = []
    var choosesOpen = false

    func presentLoginItemOff(daemonName: String, appName: String, suiteName: String) -> Bool {
        shown.append((daemonName, appName))
        return choosesOpen
    }
}

/// A daemon in the test process: the toolkit's listener on an anonymous
/// XPC listener, no signing requirement, a short idle delay, and an exit
/// that is recorded instead of ending the process.
final class InProcessDaemon: @unchecked Sendable {
    let listener: ApplicationSuiteDaemonListener
    private let lock = NSLock()
    private var exits = 0

    /// `startAttachWindow` is long by default, so a test that connects
    /// whenever it likes sees no login-start exit; the 13.7 (a) tests pass a
    /// short one.
    init(runMode: ApplicationSuiteDaemonRunMode = .atLogin, idleExitDelay: TimeInterval = 0.5,
         startAttachWindow: TimeInterval = 600, version: String = "9.9.9") {
        let box = ExitBox()
        listener = ApplicationSuiteDaemonListener(
            listener: NSXPCListener.anonymous(), version: version, runMode: runMode,
            codeSigningRequirement: nil, idleExitDelay: idleExitDelay, startAttachWindow: startAttachWindow,
            exitProcess: { box.fire() },
            bundleWatcher: nil)
        box.onFire = { [weak self] in self?.lock.withLock { self?.exits += 1 } }
        listener.resume()
    }

    var endpoint: NSXPCListenerEndpoint { listener.endpoint }
    var exitCount: Int { lock.withLock { exits } }

    final class ExitBox: @unchecked Sendable {
        var onFire: (() -> Void)?
        func fire() { onFire?() }
    }
}

/// A controller over one scratch shared-preferences file, a fake
/// registration, a recording connector and a recording alert.
@MainActor
struct DaemonControllerRig {
    let controller: ApplicationSuiteDaemonController
    let registration: FakeDaemonRegistration
    let connector: RecordingDaemonConnector
    let alert: RecordingDaemonAlert
    let preferences: ApplicationSuiteSharedPreferences

    static let daemon = ApplicationSuiteMember(
        name: "SampleDaemon", bundleIdentifier: "com.agenticdevelopmentstudio.adkitchen.sampledaemon")

    init(
        scratch: ApplicationSuiteScratch,
        status: ApplicationSuiteLoginItemStatus = .enabled,
        endpoint: NSXPCListenerEndpoint? = nil,
        isHost: Bool = true,
        inBundle: Bool = true,
        allowsRegistration: Bool = true,
        preferencesFile: String = "Shared.plist",
        recoveryLimit: TimeInterval = 9,
        connects: Bool = true,
        defaultRunMode: ApplicationSuiteDaemonRunMode = .defaultMode,
        bundledDaemonVersion: String? = nil
    ) {
        registration = FakeDaemonRegistration(status: status)
        connector = RecordingDaemonConnector(endpoint: endpoint)
        alert = RecordingDaemonAlert()
        let file = scratch.root.appendingPathComponent(preferencesFile).path
        // swiftlint:disable:next force_unwrapping
        preferences = ApplicationSuiteSharedPreferences(defaults: UserDefaults(suiteName: file)!)
        controller = ApplicationSuiteDaemonController(
            daemon: Self.daemon, appName: "ADEmail", suiteName: "Agentic Developer Kitchen",
            isHost: isHost, daemonInBundle: inBundle, registration: registration,
            client: ApplicationSuiteDaemonClient(
                daemonName: Self.daemon.name, machServiceName: Self.daemon.bundleIdentifier, connector: connector),
            sharedPreferences: preferences, alertPresenter: alert,
            allowsRegistration: allowsRegistration, connects: connects, defaultRunMode: defaultRunMode,
            recoveryLimit: recoveryLimit, retryInterval: 0.1, bundledDaemonVersion: bundledDaemonVersion)
    }
}

/// A stand-in controller for the panel tests: a settable state and run
/// mode, and a record of what the panel asked.
@MainActor
final class FakeDaemonControl: ApplicationSuiteDaemonControlling {
    let daemonName: String
    var state: ApplicationSuiteDaemonState { didSet { observers.forEach { $0() } } }
    var runMode: ApplicationSuiteDaemonRunMode = .atLogin
    private(set) var setModes: [ApplicationSuiteDaemonRunMode] = []
    private(set) var actions = 0
    private(set) var openedLoginItems = 0
    var nextPID: Int32 = 5001
    private var observers: [@MainActor () -> Void] = []

    init(daemonName: String = "adhd", state: ApplicationSuiteDaemonState) {
        self.daemonName = daemonName
        self.state = state
    }

    func setRunMode(_ mode: ApplicationSuiteDaemonRunMode) {
        setModes.append(mode)
        runMode = mode
        observers.forEach { $0() }
    }

    /// Restart and Start both end with a daemon at a new pid.
    func performAction() async {
        actions += 1
        nextPID += 1
        state = .running(pid: nextPID, version: "0.9.14")
    }

    func openLoginItemsSettings() { openedLoginItems += 1 }

    func addObserver(_ observer: @escaping @MainActor () -> Void) { observers.append(observer) }
}

/// Waits for `condition` on the main actor, up to `timeout` seconds.
@MainActor
func waitUntil(timeout: TimeInterval, _ condition: @MainActor () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 20_000_000)
    }
    return condition()
}
