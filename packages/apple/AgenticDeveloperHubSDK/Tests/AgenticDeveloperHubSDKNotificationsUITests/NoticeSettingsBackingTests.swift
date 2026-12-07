import Combine
import XCTest
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKNotifications
@testable import AgenticDeveloperHubSDKNotificationsUI

/// `cookbook/notifications-ui/notice-settings` conformance vectors
/// `notice-settings-001` through `notice-settings-008`. Each test runs
/// against its own `UserSettings.shared` over a private defaults suite, and
/// puts the process's shared store back afterwards.
@MainActor
final class NoticeSettingsBackingTests: XCTestCase {

    /// A shared settings store in memory. Its loads fail while `failsLoad`
    /// is set; `externalSet` stands in for another process writing a key.
    private final class Backend: SharedSettingsBackend, @unchecked Sendable {
        struct Unreachable: Error {}

        private let lock = NSLock()
        private var values: [String: Data]
        private var continuations: [AsyncStream<String>.Continuation] = []
        private let failsLoad: Bool

        init(values: [String: Data] = [:], failsLoad: Bool = false) {
            self.values = values
            self.failsLoad = failsLoad
        }

        func stored(_ key: String) -> Data? { lock.withLock { values[key] } }

        func externalSet(_ value: Data, forKey key: String) {
            let listeners = lock.withLock {
                values[key] = value
                return continuations
            }
            listeners.forEach { $0.yield(key) }
        }

        func load() async throws -> [String: Data] {
            if failsLoad { throw Unreachable() }
            return lock.withLock { values }
        }

        func value(forKey key: String) async throws -> Data? { lock.withLock { values[key] } }
        func set(_ value: Data, forKey key: String) async throws { lock.withLock { values[key] = value } }
        func remove(forKey key: String) async throws { _ = lock.withLock { values.removeValue(forKey: key) } }

        var changes: AsyncStream<String> {
            AsyncStream { continuation in
                lock.withLock { continuations.append(continuation) }
            }
        }
    }

    private var previousSettings: UserSettings!
    private var suiteName = ""
    private var defaults = UserDefaults.standard
    private var plain: UserDefaultsSettingsStorageProvider!
    private let unrelated = UserSetting<Int>("notice_settings_backing_tests.unrelated", default: 0)

    override func setUp() async throws {
        try await super.setUp()
        previousSettings = UserSettings.shared
        suiteName = "NoticeSettingsBackingTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName) ?? .standard
        plain = UserDefaultsSettingsStorageProvider(defaults: defaults)
        UserSettings.shared = UserSettings(
            with: plain, secureSettingsProvider: InMemorySecureSettingsStorageProvider())
    }

    override func tearDown() async throws {
        UserSettings.shared = previousSettings
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try await super.tearDown()
    }

    private var customRules: NoticeRoutingRules {
        var rules = NoticeRoutingRules.defaults
        rules.toastStackLimit = 7
        rules.overrides = [.init(source: "ci", target: .hide)]
        return rules
    }

    private func json(_ rules: NoticeRoutingRules) throws -> Data {
        try JSONEncoder().encode(rules)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, file: StaticString = #filePath, line: UInt = #line)
        async throws {
        let deadline = Date().addingTimeInterval(5)
        while !condition(), Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(condition(), "timed out", file: file, line: line)
    }

    /// notice-settings-001
    func testKeysHoldExactlyTheTwoSettingNames() {
        XCTAssertEqual(NoticeSettings.keys.names, ["notice_routing_rules", "notice_toast_stack_offsets"])
        XCTAssertEqual(NoticeSettings.keys.prefixes, [])
        XCTAssertEqual(NoticeSettings.routingRules.name, "notice_routing_rules")
        XCTAssertEqual(NoticeSettings.toastStackOffsets.name, "notice_toast_stack_offsets")
    }

    func testInstallReturnsTheInstalledProviderUnstartedOverThePlainOne() {
        let provider = NoticeSettings.install(backing: Backend())

        XCTAssertTrue(UserSettings.shared.settingsStorageProvider as? RoutedSettingsStorageProvider === provider)
        XCTAssertTrue(provider.fallback as? UserDefaultsSettingsStorageProvider === plain)
        XCTAssertEqual(provider.routed, NoticeSettings.keys)
        XCTAssertFalse(provider.isLoaded)
    }

    /// notice-settings-002
    func testInstalledKeysReachTheBackendAndOthersTheFallback() async throws {
        let backend = Backend()
        let provider = NoticeSettings.install(backing: backend)

        NoticeSettings.routingRules.value = customRules
        NoticeSettings.toastStackOffsets.value = ["bottomRight": NoticeStackOffset(dx: 2, dy: 5)]
        unrelated.value = 9
        await provider.waitForPendingWrites()

        let stored = try XCTUnwrap(backend.stored("notice_routing_rules"))
        XCTAssertEqual(try JSONDecoder().decode(NoticeRoutingRules.self, from: stored), customRules)
        XCTAssertNotNil(backend.stored("notice_toast_stack_offsets"))
        XCTAssertNil(defaults.object(forKey: "notice_routing_rules"))
        XCTAssertNil(defaults.object(forKey: "notice_toast_stack_offsets"))
        XCTAssertEqual(plain.get(unrelated), 9)
        XCTAssertNil(backend.stored(unrelated.name))
        XCTAssertEqual(NoticeSettings.routingRules.value, customRules)
    }

    /// notice-settings-003
    func testStartedBackendIsReadAndItsChangesReachAnObserver() async throws {
        let backend = Backend(values: ["notice_routing_rules": try json(customRules)])
        let provider = NoticeSettings.install(backing: backend)
        try await provider.start()
        defer { provider.stop() }

        XCTAssertEqual(NoticeSettings.routingRules.value, customRules)
        XCTAssertEqual(NoticeSettings.routingRules.currentValue, customRules)

        var heard: [NoticeRoutingRules] = []
        let observation = NoticeSettings.routingRules.$currentValue.dropFirst().sink { heard.append($0) }
        defer { observation.cancel() }

        var changed = customRules
        changed.toastStackLimit = 2
        backend.externalSet(try json(changed), forKey: "notice_routing_rules")

        try await waitUntil { NoticeSettings.routingRules.value == changed }
        XCTAssertEqual(heard.last, changed)
        XCTAssertEqual(NoticeSettings.routingRules.currentValue, changed)
    }

    func testRemoveReachesTheBackendAndReadsTheDefault() async throws {
        let backend = Backend(values: ["notice_routing_rules": try json(customRules)])
        let provider = NoticeSettings.install(backing: backend)
        try await provider.start()
        defer { provider.stop() }

        NoticeSettings.routingRules.remove()
        await provider.waitForPendingWrites()

        XCTAssertNil(backend.stored("notice_routing_rules"))
        XCTAssertEqual(NoticeSettings.routingRules.value, .defaults)
        XCTAssertEqual(NoticeSettings.routingRules.currentValue, .defaults)
    }

    /// notice-settings-004
    func testBeforeALoadSucceedsTheFallbacksValueIsRead() async throws {
        plain.set(customRules, for: NoticeSettings.routingRules)
        let provider = NoticeSettings.install(backing: Backend(failsLoad: true))

        do {
            try await provider.start()
            XCTFail("the load should fail")
        } catch {}

        XCTAssertFalse(provider.isLoaded)
        XCTAssertEqual(NoticeSettings.routingRules.value, customRules)
    }

    /// notice-settings-007
    func testTheFirstLoadSeedsAnEmptyBackendWithTheLocalSettings() async throws {
        let offsets = ["bottomRight": NoticeStackOffset(dx: 2, dy: 5)]
        plain.set(customRules, for: NoticeSettings.routingRules)
        plain.set(offsets, for: NoticeSettings.toastStackOffsets)
        let backend = Backend()
        let provider = NoticeSettings.install(backing: backend)

        try await provider.start()
        defer { provider.stop() }

        XCTAssertEqual(NoticeSettings.routingRules.value, customRules)
        XCTAssertEqual(NoticeSettings.toastStackOffsets.value, offsets)
        let stored = try XCTUnwrap(backend.stored("notice_routing_rules"))
        XCTAssertEqual(try JSONDecoder().decode(NoticeRoutingRules.self, from: stored), customRules)
        XCTAssertNotNil(backend.stored("notice_toast_stack_offsets"))
    }

    /// notice-settings-008
    func testABackendValueWinsOverTheLocalSeedAndARemoveIsNotReseeded() async throws {
        plain.set(customRules, for: NoticeSettings.routingRules)
        var shared = NoticeRoutingRules.defaults
        shared.toastStackLimit = 3
        let backend = Backend(values: ["notice_routing_rules": try json(shared)])
        let provider = NoticeSettings.install(backing: backend)

        try await provider.start()
        defer { provider.stop() }
        XCTAssertEqual(NoticeSettings.routingRules.value, shared)

        NoticeSettings.routingRules.remove()
        await provider.waitForPendingWrites()
        try await provider.start()
        XCTAssertNil(backend.stored("notice_routing_rules"), "a later load never seeds")
        XCTAssertEqual(NoticeSettings.routingRules.value, .defaults)
    }

    /// notice-settings-005
    func testWithoutAnInstallTheSettingsUseThePlainProvider() {
        NoticeSettings.routingRules.value = customRules
        NoticeSettings.toastStackOffsets.value = ["topLeft": NoticeStackOffset(dx: -1, dy: 1)]

        XCTAssertFalse(UserSettings.shared.settingsStorageProvider is RoutedSettingsStorageProvider)
        XCTAssertNotNil(defaults.object(forKey: "notice_routing_rules"))
        XCTAssertNotNil(defaults.object(forKey: "notice_toast_stack_offsets"))
        XCTAssertEqual(plain.get(NoticeSettings.routingRules), customRules)
        XCTAssertEqual(plain.get(NoticeSettings.toastStackOffsets), ["topLeft": NoticeStackOffset(dx: -1, dy: 1)])
    }

    /// notice-settings-006
    func testStackOffsetCodingIsUnchanged() throws {
        let offset = NoticeStackOffset(dx: 3, dy: -4)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(offset)
        XCTAssertEqual(String(bytes: data, encoding: .utf8), #"{"dx":3,"dy":-4}"#)
        XCTAssertEqual(try JSONDecoder().decode(NoticeStackOffset.self, from: data), offset)
    }
}
