import AgenticDeveloperHubSDKAgents
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AIPluginKit
import Combine
import XCTest

/// A Stenographer XPC client that records each body and answers as told,
/// never a connection to the owner's running Stenographer.
final class FakeStenographerAIPreferencesClient: StenographerAIPreferencesSending, @unchecked Sendable {
    private let lock = NSLock()
    private var sent: [Data] = []
    private var answer: Bool
    init(answer: Bool = true) { self.answer = answer }
    var bodies: [Data] { lock.withLock { sent } }
    func answer(_ value: Bool) { lock.withLock { answer = value } }
    func setAIPreferences(_ body: Data) async -> Bool {
        lock.withLock { sent.append(body); return answer }
    }
}

/// A client that never answers: what a hung daemon looks like.
final class HangingStenographerAIPreferencesClient: StenographerAIPreferencesSending {
    func setAIPreferences(_ body: Data) async -> Bool {
        try? await Task.sleep(nanoseconds: 60_000_000_000)
        return false
    }
}

/// Criterion 13.9 (a), (c), (d) and (e): ADCode gives Stenographer's daemon
/// the suite's AI provider configurations over its XPC `setAIPreferences`.
@MainActor
final class StenographerAIProviderPushTests: XCTestCase {

    private let baseURL = AIPluginDescriptor.Field(key: "baseURL", label: "Base URL", kind: .text)
    private let apiKey = AIPluginDescriptor.Field(key: "apiKey", label: "API Key", kind: .secret)
    private let secret = "sk-13-9-never-logged"
    private var savedBacking: (any AIProviderConfigBacking)!
    private var backing: RecordingAIProviderConfigBacking!
    private var defaults: UserDefaults!
    private var defaultsName: String!
    private var config: AIProviderConfiguration!

    override func setUp() async throws {
        try await super.setUp()
        savedBacking = AIProviderConfigStore.backing
        backing = RecordingAIProviderConfigBacking()
        AIProviderConfigStore.backing = backing
        defaultsName = "StenographerAIProviderPushTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: defaultsName)
        config = AIProviderConfiguration(name: "Groq", pluginIdentifier: "com.x.openai-compatible", templateId: "groq")
        backing.configurations = [config]
        backing.selectedConfigurationId = config.id.uuidString
        backing.setFieldValue(secret, config: config.id, field: "apiKey", secure: true)
    }

    override func tearDown() async throws {
        AIProviderConfigStore.backing = savedBacking
        defaults.removePersistentDomain(forName: defaultsName)
        try await super.tearDown()
    }

    private func manager() -> AIPluginManager {
        let manager = AIPluginManager(searchPaths: [], appName: "Test")
        manager.registerForTesting(AIPluginDescriptor(
            schemaVersion: 3, identifier: "com.x.openai-compatible", displayName: "OpenAI-compatible",
            version: "1.0", fields: [baseURL, apiKey],
            templates: [.init(id: "groq", displayName: "Groq",
                              defaultValues: ["baseURL": "https://api.groq.com/openai/v1"],
                              models: ["m1"], defaultModel: "m1")]))
        return manager
    }

    private func makePush(client: any StenographerAIPreferencesSending, reports: ReportBox = ReportBox(),
                          backoffs: [UInt64] = [0]) -> StenographerAIProviderPush {
        StenographerAIProviderPush(
            client: client, pluginManager: manager(),
            ledger: AIConfigPushLedger(key: StenographerAIProviderPush.ledgerKey, defaults: defaults),
            backoffs: backoffs, report: { reports.add($0) })
    }

    private func decode(_ body: Data) throws -> AIProviderConfigSync {
        try JSONDecoder().decode(AIProviderConfigSync.self, from: body)
    }

    /// 13.9 (a): at start the whole set goes to the daemon, key included.
    func test_13_9_a_startSendsTheConfigurations() async throws {
        let client = FakeStenographerAIPreferencesClient()
        let push = makePush(client: client)
        push.start()
        await push.awaitPendingPush()
        XCTAssertEqual(client.bodies.count, 1)
        let sync = try decode(try XCTUnwrap(client.bodies.first))
        XCTAssertEqual(sync.selectedConfigId, config.id)
        XCTAssertEqual(sync.configs.map(\.id), [config.id])
        XCTAssertEqual(sync.configs.first?.secrets["apiKey"], secret)
        XCTAssertEqual(sync.configs.first?.values["baseURL"], "https://api.groq.com/openai/v1")
        push.stop()
    }

    /// 13.9 (a): a change of the configurations or of the selected one sends again.
    func test_13_9_a_aChangeSendsAgain() async throws {
        let client = FakeStenographerAIPreferencesClient()
        let push = makePush(client: client)
        push.start()
        await push.awaitPendingPush()
        let other = AIProviderConfiguration(name: "Other", pluginIdentifier: "com.x.openai-compatible",
                                            templateId: "groq")
        backing.configurations = [config, other]
        let sentList = await waitUntil(timeout: 3) { client.bodies.count == 2 }
        XCTAssertTrue(sentList)
        await push.awaitPendingPush()
        backing.selectedConfigurationId = other.id.uuidString
        let sentSelection = await waitUntil(timeout: 3) { client.bodies.count == 3 }
        XCTAssertTrue(sentSelection)
        let last = try decode(try XCTUnwrap(client.bodies.last))
        XCTAssertEqual(last.selectedConfigId, other.id)
        XCTAssertEqual(Set(last.configs.map(\.id)), [config.id, other.id])
        push.stop()
    }

    /// 13.9 (a): a selection made in another app of the suite (a write to
    /// the shared defaults and a new change stamp, nothing told in this
    /// process) sends again, over the suite's real settings on a scratch home.
    func test_13_9_a_aChangeInAnotherAppSendsAgain() async throws {
        let scratch = try ApplicationSuiteScratch()
        defer { scratch.remove() }
        let previousStore = UserSettings.shared
        defer { UserSettings.shared = previousStore }
        UserSettings.shared = UserSettings()
        let settings = try ApplicationSuiteSettings(
            definition: ApplicationSuiteFixture.definition(), appName: "ADEmail",
            environment: scratch.testHomeEnvironment)
        settings.install(into: UserSettings.shared)
        let suiteBacking = UserSettingsAIProviderConfigBacking()
        AIProviderConfigStore.backing = suiteBacking
        let other = AIProviderConfiguration(name: "Other", pluginIdentifier: "com.x.openai-compatible",
                                            templateId: "groq")
        suiteBacking.configurations = [config, other]
        suiteBacking.selectedConfigurationId = config.id.uuidString

        let client = FakeStenographerAIPreferencesClient()
        let push = makePush(client: client)
        push.start()
        await push.awaitPendingPush()
        let before = client.bodies.count
        let shared = settings.sharedPreferences.defaults
        shared.set(other.id.uuidString, forKey: UserSettings.selectedAIProviderConfigurationId.name)
        shared.set(UUID().uuidString, forKey: ApplicationSuiteSharedPreferences.changeStampKey)
        let resent = await waitUntil(timeout: 5) { client.bodies.count > before }
        XCTAssertTrue(resent, "another app's selection was never sent")
        await push.awaitPendingPush()
        XCTAssertEqual(try decode(try XCTUnwrap(client.bodies.last)).selectedConfigId, other.id)
        push.stop()
    }

    /// 13.9 (a): over XPC, never HTTP: the client is the Mach service one, and
    /// the push holds no URL.
    func test_13_9_a_theClientIsStenographersXPCService() throws {
        let client = StenographerXPCAIPreferencesClient()
        XCTAssertEqual(client.machServiceName, StenographerXPCAIPreferencesClient.defaultMachServiceName())
        let source = try String(
            contentsOf: ApplicationSuiteDaemonRegistrationTests.featureFile("SMAppServiceDaemonRegistration.swift")
                .deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Stenographer/StenographerAIProviderPush.swift"),
            encoding: .utf8)
        XCTAssertTrue(source.contains("NSXPCConnection(machServiceName:"))
        for http in ["URLSession", "URLRequest", "http://", "StenographerHTTPClient"] {
            XCTAssertFalse(source.contains(http), http)
        }
    }

    /// 13.9 (c): with the daemon absent, nothing fails or waits, and the next
    /// change sends the set again.
    func test_13_9_c_anAbsentDaemonIsLeftAndTheNextChangeSends() async throws {
        let client = FakeStenographerAIPreferencesClient(answer: false)
        let push = makePush(client: client)
        let started = Date()
        push.start()
        XCTAssertLessThan(Date().timeIntervalSince(started), 0.5, "start never waits on the daemon")
        await push.awaitPendingPush()
        XCTAssertEqual(client.bodies.count, 1)
        client.answer(true)
        backing.setFieldValue("https://other.test/v1", config: config.id, field: "baseURL", secure: false)
        let resent = await waitUntil(timeout: 3) { client.bodies.count == 2 }
        XCTAssertTrue(resent)
        push.stop()
    }

    /// 13.9 (c): a real XPC client with no daemon behind its Mach service
    /// answers false at once, and a hung daemon never holds the main actor.
    func test_13_9_c_anUnreachableServiceAnswersAtOnce() async {
        let client = StenographerXPCAIPreferencesClient(
            machServiceName: "com.agenticdevelopmentstudio.tests.no-such-stenographer-\(UUID().uuidString)",
            teamIdentifier: "ZZZZZZZZZZ", timeout: 2)
        let started = Date()
        let landed = await client.setAIPreferences(Data("{}".utf8))
        XCTAssertFalse(landed)
        XCTAssertLessThan(Date().timeIntervalSince(started), 3)

        let hung = makePush(client: HangingStenographerAIPreferencesClient())
        let before = Date()
        hung.start()
        XCTAssertLessThan(Date().timeIntervalSince(before), 0.5)
        hung.stop()
    }

    /// 13.9 (d): under a test home nothing is built, so nothing is sent.
    func test_13_9_d_aTestHomeSendsNothing() async {
        let client = FakeStenographerAIPreferencesClient()
        let push = StenographerAIProviderPush.make(
            isTestHome: true, pluginManager: manager(), defaults: defaults, client: client)
        XCTAssertNil(push)
        XCTAssertTrue(client.bodies.isEmpty)
        XCTAssertNotNil(StenographerAIProviderPush.make(
            isTestHome: false, pluginManager: manager(), defaults: defaults, client: client))
    }

    /// 13.9 (e): no provider key is logged, whether the send lands or not, nor
    /// when a secret cannot be read.
    func test_13_9_e_noKeyIsLogged() async throws {
        let reports = ReportBox()
        let client = FakeStenographerAIPreferencesClient()
        let push = makePush(client: client, reports: reports)
        push.start()
        await push.awaitPendingPush()
        client.answer(false)
        push.push()
        await push.awaitPendingPush()
        backing.unreadableSecrets = ["\(config.id.uuidString).apiKey"]
        backing.setFieldValue("", config: config.id, field: "apiKey", secure: true)
        await push.awaitPendingPush()
        push.push()
        XCTAssertGreaterThanOrEqual(reports.lines.count, 3)
        for line in reports.lines {
            XCTAssertFalse(line.contains(secret), line)
            XCTAssertFalse(line.contains("api.groq.com"), line)
        }
        XCTAssertEqual(client.bodies.count, 2, "an unreadable secret is never sent as empty")
        push.stop()
    }
}

/// Every line the push reports, in order.
final class ReportBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [String] = []
    var lines: [String] { lock.withLock { stored } }
    func add(_ line: String) { lock.withLock { stored.append(line) } }
}

/// An XPC connection that records the code-signing requirement it is given.
final class RequirementRecordingConnection: NSXPCConnection, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [String] = []
    var requirements: [String] { lock.withLock { recorded } }
    override func setCodeSigningRequirement(_ requirement: String) {
        lock.withLock { recorded.append(requirement) }
        super.setCodeSigningRequirement(requirement)
    }
}

/// Counts every connection the client asks for.
final class ConnectionCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var made: [NSXPCConnection] = []
    var connections: [NSXPCConnection] { lock.withLock { made } }
    func add(_ connection: NSXPCConnection) -> NSXPCConnection {
        lock.withLock { made.append(connection) }
        return connection
    }
}

/// An in-process Stenographer stand-in that records every body it receives
/// and answers with a non-empty reply.
final class RecordingStenographerServer: NSObject, NSXPCListenerDelegate, StenographerAIPreferencesXPC,
                                         @unchecked Sendable {
    let listener = NSXPCListener.anonymous()
    private let lock = NSLock()
    private var received: [Data] = []
    private var probed = 0
    var bodies: [Data] { lock.withLock { received } }
    var probes: Int { lock.withLock { probed } }
    override init() {
        super.init()
        listener.delegate = self
        listener.resume()
    }
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: StenographerAIPreferencesXPC.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }
    func healthCheck(reply: @escaping (Data) -> Void) {
        lock.withLock { probed += 1 }
        reply(Data("{}".utf8))
    }
    func setAIPreferences(_ body: Data, reply: @escaping (Data) -> Void) {
        lock.withLock { received.append(body) }
        reply(Data("{}".utf8))
    }
}

/// Review finding 14 (medium and low): the client sends the provider keys only
/// to a server signed by its own team, sends nothing without a team or a
/// resolvable instance, and never quits the process over an unknown instance.
final class StenographerXPCAIPreferencesClientTests: XCTestCase {

    private let team = "ABCDE12345"

    /// The connection the client makes requires the server to be signed by
    /// the client's team, before anything is sent.
    func test_14_f1_theConnectionRequiresTheTeamsSignature() async {
        let counter = ConnectionCounter()
        let client = StenographerXPCAIPreferencesClient(
            machServiceName: "com.agenticdevelopmentstudio.tests.no-such-stenographer-\(UUID().uuidString)",
            teamIdentifier: team, timeout: 2,
            makeConnection: { counter.add(RequirementRecordingConnection(machServiceName: $0, options: [])) })
        _ = await client.setAIPreferences(Data("{}".utf8))
        XCTAssertEqual(counter.connections.count, 1)
        let connection = try? XCTUnwrap(counter.connections.first as? RequirementRecordingConnection)
        XCTAssertEqual(connection?.requirements,
                       ["anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""])
        XCTAssertEqual(connection?.requirements,
                       [ApplicationSuiteDaemonListener.teamRequirement(teamIdentifier: team)])
    }

    /// With no team (an unsigned build) no connection is made and nothing is sent.
    func test_14_f1_noTeamMakesNoConnectionAndSendsNothing() async {
        let counter = ConnectionCounter()
        let server = RecordingStenographerServer()
        let client = StenographerXPCAIPreferencesClient(
            machServiceName: "com.agenticdevelopmentstudio.tests.stenographer", teamIdentifier: nil,
            makeConnection: { _ in counter.add(NSXPCConnection(listenerEndpoint: server.listener.endpoint)) })
        let landed = await client.setAIPreferences(Data("{\"secret\":1}".utf8))
        XCTAssertFalse(landed)
        XCTAssertTrue(counter.connections.isEmpty)
        XCTAssertTrue(server.bodies.isEmpty)
    }

    /// A server that is not signed by the team is refused: it receives
    /// nothing, and the send answers false well before its timeout.
    func test_14_f1_aServerOfAnotherTeamGetsNothingAndNothingHangs() async {
        let server = RecordingStenographerServer()
        let client = StenographerXPCAIPreferencesClient(
            machServiceName: "com.agenticdevelopmentstudio.tests.stenographer", teamIdentifier: "ZZZZZZZZZZ",
            timeout: 20,
            makeConnection: { _ in NSXPCConnection(listenerEndpoint: server.listener.endpoint) })
        let started = Date()
        let landed = await client.setAIPreferences(Data("{\"secret\":1}".utf8))
        XCTAssertFalse(landed)
        XCTAssertLessThan(Date().timeIntervalSince(started), 10, "refused at once, never by the timeout")
        XCTAssertTrue(server.bodies.isEmpty, "a server that fails the signature check receives no key")
    }

    /// A connection that is already invalidated completes false at once.
    func test_14_f1_anInvalidatedConnectionCompletesWithoutHanging() async {
        let client = StenographerXPCAIPreferencesClient(
            machServiceName: "com.agenticdevelopmentstudio.tests.stenographer", teamIdentifier: team,
            timeout: 20,
            makeConnection: { name in
                let connection = NSXPCConnection(machServiceName: name, options: [])
                connection.invalidate()
                return connection
            })
        let started = Date()
        let landed = await client.setAIPreferences(Data("{}".utf8))
        XCTAssertFalse(landed)
        XCTAssertLessThan(Date().timeIntervalSince(started), 10)
    }

    /// An instance name with no definition resolves to no service, without
    /// exiting the process, and the client then sends nothing.
    func test_14_f2_anUnknownInstanceResolvesToNoServiceWithoutExiting() async throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("stenographer-instance-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        XCTAssertNil(StenographerXPCAIPreferencesClient.defaultMachServiceName(
            environment: [StenographerInstance.environmentKey: "no-such-instance"], arguments: [], home: home))
        XCTAssertNil(StenographerXPCAIPreferencesClient.defaultMachServiceName(
            environment: [:], arguments: [StenographerInstance.argumentFlag, "no-such-instance"], home: home))
        XCTAssertNil(StenographerXPCAIPreferencesClient.defaultMachServiceName(
            environment: [StenographerInstance.environmentKey: "Not A Name"], arguments: [], home: home))
        XCTAssertEqual(StenographerXPCAIPreferencesClient.defaultMachServiceName(
            environment: [:], arguments: [], home: home), StenographerInstance.baseLabel)

        let counter = ConnectionCounter()
        let client = StenographerXPCAIPreferencesClient(
            machServiceName: nil, teamIdentifier: team,
            makeConnection: { counter.add(NSXPCConnection(machServiceName: $0, options: [])) })
        let landed = await client.setAIPreferences(Data("{}".utf8))
        XCTAssertFalse(landed)
        XCTAssertTrue(counter.connections.isEmpty)
    }
}
