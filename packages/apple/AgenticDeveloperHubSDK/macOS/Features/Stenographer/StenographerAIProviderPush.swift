import AgenticDeveloperHubSDKAgents
import AgenticDeveloperHubSDKCore
import AIPluginKit
import Combine
import Foundation
import OSLog
import Security

/// The two methods of Stenographer's XPC service a suite app calls, with the
/// selectors and signatures of Stenographer's daemon's `StenographerXPCProtocol`:
/// `healthCheck(reply:)`, read-only, which the client asks first so that the
/// server's reply proves its signature before any key is sent, and
/// `setAIPreferences(_:reply:)`, which applies a pushed `AIProviderConfigSync`
/// and replies its secret-free preferences, or an empty reply when its caller
/// trust (`XPCCallerTrust`: same team) refuses the caller.
@objc public protocol StenographerAIPreferencesXPC {
    func healthCheck(reply: @escaping (Data) -> Void)
    func setAIPreferences(_ body: Data, reply: @escaping (Data) -> Void)
}

/// Sends one AI provider sync to Stenographer's daemon: true when the daemon
/// took it, false when it could not be reached or refused it.
public protocol StenographerAIPreferencesSending: Sendable {
    func setAIPreferences(_ body: Data) async -> Bool
}

/// ``StenographerAIPreferencesSending`` over Stenographer's Mach service
/// (``defaultMachServiceName(environment:arguments:home:)``), never its
/// loopback HTTP, whose `POST /preferences/ai` refuses every write. One
/// connection per call, invalidated after it; a daemon that is absent fails at
/// lookup at once, and one that does not answer within `timeout` counts as
/// unreached. Nothing here blocks a thread.
///
/// The body carries the provider keys, so the server must prove it is the
/// team's before the body is sent: every connection requires the server's
/// code to be signed by this process's own team
/// (`NSXPCConnection.setCodeSigningRequirement(_:)`, the requirement
/// ``ApplicationSuiteDaemonListener/teamRequirement(teamIdentifier:)``
/// writes). XPC checks that requirement on the messages the client
/// *receives*, never on what it sends, so the client first asks the
/// read-only `healthCheck` and sends the body only from inside its reply,
/// which XPC delivers only from a server that passed. A server that fails is
/// refused by XPC, which invalidates the connection, and the send answers
/// false at once with nothing but the probe sent. A process with no team (an
/// unsigned or ad hoc build) sends nothing, and so does one whose
/// Stenographer instance cannot be resolved: neither ever makes a connection.
public final class StenographerXPCAIPreferencesClient: StenographerAIPreferencesSending, @unchecked Sendable {

    /// The Mach service sent to, or nil when the process's Stenographer
    /// instance cannot be resolved, which sends nothing.
    public let machServiceName: String?
    /// The team the server must be signed by, or nil, which sends nothing.
    public let teamIdentifier: String?
    public let timeout: TimeInterval
    private let makeConnection: @Sendable (String) -> NSXPCConnection

    public init(
        machServiceName: String? = StenographerXPCAIPreferencesClient.defaultMachServiceName(),
        teamIdentifier: String? = StenographerXPCAIPreferencesClient.ownTeamIdentifier,
        timeout: TimeInterval = 5,
        makeConnection: @escaping @Sendable (String) -> NSXPCConnection = {
            NSXPCConnection(machServiceName: $0, options: [])
        }
    ) {
        self.machServiceName = machServiceName
        self.teamIdentifier = teamIdentifier
        self.timeout = timeout
        self.makeConnection = makeConnection
    }

    /// The label of the Stenographer instance this process names
    /// (`STENOGRAPHER_INSTANCE` or `-instance`), resolved without
    /// `StenographerInstance.current`, which exits the process on an instance
    /// with no definition: nil then, so the push sends nothing rather than
    /// quitting the app or sending a development instance's keys to the
    /// installed Stenographer.
    public static func defaultMachServiceName(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        arguments: [String] = ProcessInfo.processInfo.arguments,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> String? {
        let name = StenographerInstance.requestedName(environment: environment, arguments: arguments)
        return (try? StenographerInstance.resolve(name: name, home: home))?.label
    }

    /// This process's team identifier, read from its own signature, or nil
    /// when it has none. Read once: a running process's signature cannot
    /// change underneath it.
    public static let ownTeamIdentifier: String? = {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(
            staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dictionary = info as? [String: Any],
              let team = dictionary[kSecCodeInfoTeamIdentifier as String] as? String,
              !team.isEmpty
        else { return nil }
        return team
    }()

    public func setAIPreferences(_ body: Data) async -> Bool {
        guard let machServiceName, let teamIdentifier else { return false }
        let connection = makeConnection(machServiceName)
        connection.setCodeSigningRequirement(
            ApplicationSuiteDaemonListener.teamRequirement(teamIdentifier: teamIdentifier))
        connection.remoteObjectInterface = NSXPCInterface(with: StenographerAIPreferencesXPC.self)
        let once = OnceResult()
        // A refused server (the signature check) or a vanished one
        // invalidates the connection; neither ever replies.
        connection.invalidationHandler = { once.finish(false) }
        connection.interruptionHandler = { once.finish(false) }
        connection.resume()
        defer { connection.invalidate() }
        let timeout = timeout
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { once.finish(false) }
        let proxy = connection.remoteObjectProxyWithErrorHandler { _ in once.finish(false) }
        if let service = proxy as? StenographerAIPreferencesXPC {
            // The probe's reply reaches here only from a server that met the
            // requirement; only then does the body, with its keys, go out.
            service.healthCheck { _ in
                // An empty reply is the daemon's refusal; anything else is its state.
                service.setAIPreferences(body) { reply in once.finish(!reply.isEmpty) }
            }
        } else {
            once.finish(false)
        }
        return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            once.set(continuation)
        }
    }

    /// Resumes its continuation exactly once with the first of the reply, the
    /// error handler, the invalidation and the timeout, even when that came
    /// before the continuation was handed over.
    private final class OnceResult: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Bool, Never>?
        private var result: Bool?
        private var resumed = false
        func set(_ continuation: CheckedContinuation<Bool, Never>) {
            let early: Bool? = lock.withLock {
                guard let result else { self.continuation = continuation; return nil }
                resumed = true
                return result
            }
            if let early { continuation.resume(returning: early) }
        }
        func finish(_ value: Bool) {
            let pending: CheckedContinuation<Bool, Never>? = lock.withLock {
                guard result == nil else { return nil }
                result = value
                guard let continuation, !resumed else { return nil }
                resumed = true
                self.continuation = nil
                return continuation
            }
            pending?.resume(returning: value)
        }
    }
}

/// Gives Stenographer's daemon the suite's AI provider configurations, API
/// keys included, over its XPC `setAIPreferences`: once at ``start()`` and
/// again after each burst of changes to the configurations or the selected
/// one (`AIProviderConfigStore.changes`, which follows the suite's shared
/// settings, so another app's change is sent too).
///
/// Every send is in a task, so nothing waits on the daemon; one that is absent
/// is retried briefly (`BoundedPush`) and then left, and the next start or
/// change sends the whole set again. A push names the configurations dropped
/// since the last one that landed (`AIConfigPushLedger`), so the daemon never
/// deletes a configuration another host (the Stenographer app) pushed. A
/// secret the keychain holds but cannot read is never sent as empty, which the
/// daemon would take as a delete. No body, key or configuration value is ever
/// logged: only counts and outcomes, through `report`.
///
/// Built only outside a test home (``make(isTestHome:pluginManager:defaults:)``):
/// a copy under `APP_TEST_HOME` sends nothing.
@MainActor
public final class StenographerAIProviderPush {

    public static let ledgerKey = "application_suite.stenographer_ai_push.last_pushed_ids"
    public static let changeCoalescing: DispatchQueue.SchedulerTimeType.Stride = .milliseconds(50)

    private let client: any StenographerAIPreferencesSending
    private let pluginManager: AIPluginManager
    private let ledger: AIConfigPushLedger
    private let changes: AnyPublisher<Void, Never>
    private let backing: () -> any AIProviderConfigBacking
    private let backoffs: [UInt64]
    private let report: @Sendable (String) -> Void
    private var observer: AnyCancellable?
    private var pushTask: Task<Void, Never>?

    public init(
        client: any StenographerAIPreferencesSending,
        pluginManager: AIPluginManager,
        ledger: AIConfigPushLedger,
        changes: AnyPublisher<Void, Never> = AIProviderConfigStore.changes,
        backing: @escaping () -> any AIProviderConfigBacking = { AIProviderConfigStore.backing },
        backoffs: [UInt64] = BoundedPush.defaultBackoffs,
        report: @escaping @Sendable (String) -> Void = {
            StenographerAIProviderPush.logger.info("\($0, privacy: .public)")
        }
    ) {
        self.client = client
        self.pluginManager = pluginManager
        self.ledger = ledger
        self.changes = changes
        self.backing = backing
        self.backoffs = backoffs
        self.report = report
    }

    /// The push for an app of the suite, or nil under a test home, which
    /// sends nothing.
    public static func make(
        isTestHome: Bool, pluginManager: AIPluginManager, defaults: UserDefaults,
        client: any StenographerAIPreferencesSending = StenographerXPCAIPreferencesClient()
    ) -> StenographerAIProviderPush? {
        guard !isTestHome else { return nil }
        return StenographerAIProviderPush(
            client: client, pluginManager: pluginManager,
            ledger: AIConfigPushLedger(key: ledgerKey, defaults: defaults))
    }

    /// Subscribes to the changes and sends the current set once. A repeat
    /// call does nothing.
    public func start() {
        guard observer == nil else { return }
        observer = changes
            .debounce(for: Self.changeCoalescing, scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.push() }
        push()
    }

    /// Ends the subscription and cancels a send still retrying.
    public func stop() {
        observer = nil
        pushTask?.cancel()
        pushTask = nil
    }

    /// Waits for the latest send to end, for tests.
    public func awaitPendingPush() async {
        await pushTask?.value
    }

    /// Builds the sync of every configuration and sends it, superseding a
    /// send still retrying so a stale set never lands after a newer one.
    public func push() {
        let backing = backing()
        let manager = pluginManager
        let sync = AIProviderConfigSync(
            enabled: true,
            selectedConfigId: UUID(uuidString: backing.selectedConfigurationId),
            configs: backing.configurations.compactMap { config in
                AIProviderResolver.resolve(config, manager: manager).map { Self.wireConfig(config, resolved: $0) }
            },
            removedConfigIds: ledger.removed(configured: backing.configurations.map(\.id)))
        let unreadable = sync.configs.flatMap { config in
            config.secrets.filter { $0.value.isEmpty && backing.secretIsUnreadable(config: config.id, field: $0.key) }
        }
        guard unreadable.isEmpty else {
            report("not sending AI provider configurations: \(unreadable.count) stored secret(s) could not be read")
            return
        }
        guard let body = try? JSONEncoder().encode(sync) else {
            report("not sending AI provider configurations: the sync could not be encoded")
            return
        }
        let client = client
        let ledger = ledger
        let backoffs = backoffs
        let report = report
        pushTask?.cancel()
        pushTask = Task {
            let landed = await BoundedPush.send(label: "AI provider configurations", logger: Self.logger,
                                                backoffs: backoffs) {
                await client.setAIPreferences(body)
            }
            if landed { ledger.recordLanded(sync) }
            report(landed
                   ? "sent \(sync.configs.count) AI provider configuration(s) to Stenographer"
                   : "Stenographer's daemon did not take the AI provider configurations; the next change sends them")
        }
    }

    /// Splits a resolved configuration into the non-secret `values` and the
    /// secret `secrets` the wire carries; `model` goes in its own field.
    static func wireConfig(_ config: AIProviderConfiguration,
                           resolved: AIProviderResolver.Resolved) -> ResolvedProviderConfig {
        let secretKeys = Set(resolved.fields.filter(\.isSecret).map(\.key))
        var values: [String: String] = [:]
        var secrets: [String: String] = [:]
        for (key, value) in resolved.values where key != "model" {
            if secretKeys.contains(key) { secrets[key] = value } else { values[key] = value }
        }
        return ResolvedProviderConfig(
            id: config.id, name: config.name, pluginIdentifier: resolved.pluginIdentifier,
            templateId: config.templateId, model: resolved.model, values: values, secrets: secrets)
    }

    public nonisolated static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "AgenticDeveloperHubSDK", category: "StenographerAIProviderPush")
}
