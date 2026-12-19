import AgenticDeveloperHubSDKAgents
import AgenticDeveloperHubSDKCore
import AIPluginKit
import Combine
import Foundation
import OSLog

/// The one method of Stenographer's XPC service a suite app calls: the
/// selector and signature of `StenographerXPCProtocol.setAIPreferences(_:reply:)`
/// in Stenographer's daemon, which applies a pushed `AIProviderConfigSync` and
/// replies its secret-free preferences, or an empty reply when its caller
/// trust (`XPCCallerTrust`: same team) refuses the caller.
@objc public protocol StenographerAIPreferencesXPC {
    func setAIPreferences(_ body: Data, reply: @escaping (Data) -> Void)
}

/// Sends one AI provider sync to Stenographer's daemon: true when the daemon
/// took it, false when it could not be reached or refused it.
public protocol StenographerAIPreferencesSending: Sendable {
    func setAIPreferences(_ body: Data) async -> Bool
}

/// ``StenographerAIPreferencesSending`` over Stenographer's Mach service
/// (`StenographerInstance.current.label`), never its loopback HTTP, whose
/// `POST /preferences/ai` refuses every write. One connection per call,
/// invalidated after it; a daemon that is absent fails at lookup at once, and
/// one that does not answer within `timeout` counts as unreached. Nothing here
/// blocks a thread.
public final class StenographerXPCAIPreferencesClient: StenographerAIPreferencesSending, @unchecked Sendable {

    public let machServiceName: String
    public let timeout: TimeInterval
    private let makeConnection: @Sendable (String) -> NSXPCConnection

    public init(
        machServiceName: String = StenographerInstance.current.label,
        timeout: TimeInterval = 5,
        makeConnection: @escaping @Sendable (String) -> NSXPCConnection = {
            NSXPCConnection(machServiceName: $0, options: [])
        }
    ) {
        self.machServiceName = machServiceName
        self.timeout = timeout
        self.makeConnection = makeConnection
    }

    public func setAIPreferences(_ body: Data) async -> Bool {
        let connection = makeConnection(machServiceName)
        connection.remoteObjectInterface = NSXPCInterface(with: StenographerAIPreferencesXPC.self)
        connection.resume()
        defer { connection.invalidate() }
        let once = OnceResult()
        return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            once.set(continuation)
            let proxy = connection.remoteObjectProxyWithErrorHandler { _ in once.finish(false) }
            guard let service = proxy as? StenographerAIPreferencesXPC else { return once.finish(false) }
            // An empty reply is the daemon's refusal; anything else is its state.
            service.setAIPreferences(body) { reply in once.finish(!reply.isEmpty) }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { once.finish(false) }
        }
    }

    /// Resumes its continuation exactly once, whichever of the reply, the
    /// error handler and the timeout comes first.
    private final class OnceResult: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Bool, Never>?
        func set(_ continuation: CheckedContinuation<Bool, Never>) {
            lock.withLock { self.continuation = continuation }
        }
        func finish(_ value: Bool) {
            let pending: CheckedContinuation<Bool, Never>? = lock.withLock {
                defer { continuation = nil }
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
