import AgenticDeveloperHubSDKCore
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Criterion 3.3: every setting under a Shared card is one value for the
/// whole suite. Two apps (the host and ADEmail) are two
/// `ApplicationSuiteSettings` over one scratch home, each with its own
/// `SettingsStore`, the secure shared location one in-memory keychain both
/// are given. The settings are the toolkit's own `UserSetting`s, so the
/// names are the ones the panels write.
@MainActor
final class ApplicationSuiteSharedValuesTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    private var keychain: InMemorySuiteSecretKeychain!
    private let suite = ApplicationSuiteFixture.definition()

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
        keychain = InMemorySuiteSecretKeychain()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    private func open(_ app: String) throws -> (settings: ApplicationSuiteSettings, store: SettingsStore) {
        let settings = try ApplicationSuiteSettings(
            definition: suite, appName: app, environment: scratch.testHomeEnvironment,
            realHome: scratch.realHome, sharedKeychain: keychain)
        let store = SettingsStore(with: settings.provider, secureSettingsProvider: settings.secureProvider)
        return (settings, store)
    }

    private func pair() throws -> (appA: SettingsStore, appB: SettingsStore) {
        (try open(ApplicationSuiteFixture.hostName).store, try open("ADEmail").store)
    }

    /// Asserts `key` is a shared key and that a value A writes, B reads.
    private func assertShared<Value: Codable & Sendable & Equatable>(
        _ key: UserSetting<Value>, _ value: Value, file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let (appA, appB) = try pair()
        XCTAssertTrue(SharedSettingKeys.applicationSuite.contains(key.name), key.name, file: file, line: line)
        appA.set(value, for: key)
        XCTAssertEqual(appB.get(key), value, key.name, file: file, line: line)
    }

    /// 3.3.1: the active theme.
    func test_3_3_1_activeThemeShared() throws {
        try assertShared(UserSettings.activeThemeID, "solarized-dark")
    }

    /// 3.3.2: custom themes added, edited and deleted in A, the same in B.
    func test_3_3_2_customThemesShared() throws {
        let (appA, appB) = try pair()
        let key = SuiteTestKey<[String]>(name: SharedSettingKeys.customThemes, defaultValue: [])
        XCTAssertTrue(SharedSettingKeys.applicationSuite.contains(key.name))
        appA.set(["Mine"], for: key)
        XCTAssertEqual(appB.get(key), ["Mine"])
        appA.set(["Mine, edited"], for: key)
        XCTAssertEqual(appB.get(key), ["Mine, edited"])
        appA.remove(key)
        XCTAssertEqual(appB.get(key), [])
    }

    /// 3.3.3: the appearance mode.
    func test_3_3_3_appearanceModeShared() throws {
        try assertShared(UserSettings.appearanceMode, .dark)
    }

    /// 3.3.4: the text size.
    func test_3_3_4_textSizeShared() throws {
        XCTAssertEqual(UserSettings.textSize.name, SharedSettingKeys.textSize)
        try assertShared(UserSettings.textSize, .large)
    }

    /// 3.3.5: rounded corners.
    func test_3_3_5_roundedCornersShared() throws {
        let key = SuiteTestKey<Bool>(name: SharedSettingKeys.preferRoundedCorners, defaultValue: true)
        let (appA, appB) = try pair()
        XCTAssertTrue(SharedSettingKeys.applicationSuite.contains(key.name))
        appA.set(false, for: key)
        XCTAssertEqual(appB.get(key), false)
    }

    /// 3.3.6: all ten spacing values.
    func test_3_3_6_allTenSpacingValuesShared() throws {
        let (appA, appB) = try pair()
        XCTAssertEqual(SharedSettingKeys.spacing.count, 10)
        for (offset, name) in SharedSettingKeys.spacing.enumerated() {
            let key = SuiteTestKey<Double>(name: name, defaultValue: 0)
            XCTAssertTrue(SharedSettingKeys.applicationSuite.contains(name), name)
            appA.set(Double(offset) + 3, for: key)
            XCTAssertEqual(appB.get(key), Double(offset) + 3, name)
        }
    }

    /// 3.3.7: AI provider configurations added, changed and removed in A.
    func test_3_3_7_aiProviderConfigurationsShared() throws {
        let (appA, appB) = try pair()
        let list = SuiteTestKey<[String]>(name: SharedSettingKeys.aiProviderConfigurations, defaultValue: [])
        let field = SuiteTestKey<String>(
            name: "\(SharedSettingKeys.aiProviderConfigPrefix)c1.field.model", defaultValue: "")
        appA.set(["c1"], for: list)
        appA.set("sonnet", for: field)
        XCTAssertEqual(appB.get(list), ["c1"])
        XCTAssertEqual(appB.get(field), "sonnet")
        appA.set("opus", for: field)
        XCTAssertEqual(appB.get(field), "opus")
        appA.set([], for: list)
        appA.remove(field)
        XCTAssertEqual(appB.get(list), [])
        XCTAssertFalse(appB.contains(field))
    }

    /// 3.3.8: the selected configuration.
    func test_3_3_8_selectedConfigurationShared() throws {
        let key = SuiteTestKey<String>(name: SharedSettingKeys.selectedAIProviderConfiguration, defaultValue: "")
        let (appA, appB) = try pair()
        XCTAssertTrue(SharedSettingKeys.applicationSuite.contains(key.name))
        appA.set("c1", for: key)
        XCTAssertEqual(appB.get(key), "c1")
    }

    /// 3.3.9: a provider's secret field, through the shared secure location
    /// (the in-memory keychain both are given), never the real Keychain.
    func test_3_3_9_aiProviderSecretShared() throws {
        let (appA, appB) = try pair()
        let secret = SuiteTestKey<String>(
            name: "\(SharedSettingKeys.aiProviderConfigPrefix)c1.field.apiKey", defaultValue: "", isSecure: true)
        appA.set("sk-test", for: secret)
        XCTAssertEqual(appB.get(secret), "sk-test")
        // It went through the keychain both were given: an app over another
        // keychain does not see it.
        let other = try ApplicationSuiteSettings(
            definition: suite, appName: "ADWeb", environment: scratch.testHomeEnvironment,
            realHome: scratch.realHome, sharedKeychain: InMemorySuiteSecretKeychain())
        let otherStore = SettingsStore(with: other.provider, secureSettingsProvider: other.secureProvider)
        XCTAssertEqual(otherStore.get(secret), "")
    }

    /// 3.3.10: the hub sign-in through A is signed in from B; signing out in
    /// either signs out both.
    func test_3_3_10_hubSignInShared() throws {
        let hubA = ApplicationSuiteHubSession(settings: try open(ApplicationSuiteFixture.hostName).settings)
        let hubB = ApplicationSuiteHubSession(settings: try open("ADEmail").settings)
        XCTAssertFalse(hubB.isSignedIn)
        hubA.set("token-1", forKey: ApplicationSuiteHubSession.tokenKey)
        hubA.set("jwt", forKey: ApplicationSuiteHubSession.kindKey)
        hubA.set("refresh-1", forKey: ApplicationSuiteHubSession.refreshKey)
        XCTAssertTrue(hubB.isSignedIn)
        XCTAssertEqual(hubB.value(forKey: ApplicationSuiteHubSession.tokenKey), "token-1")
        hubB.clear()
        XCTAssertFalse(hubA.isSignedIn)
        hubA.set("token-2", forKey: ApplicationSuiteHubSession.tokenKey)
        hubA.clear()
        XCTAssertFalse(hubB.isSignedIn)
        XCTAssertTrue(SharedSettingKeys.hubSession.allSatisfy(SharedSettingKeys.applicationSuite.contains))
    }

    /// 3.3.11: the three lock settings.
    func test_3_3_11_secretsLockSettingsShared() throws {
        XCTAssertEqual(SharedSettingKeys.secretsLock.count, 3)
        try assertShared(UserSettings.secretsLockWhenAppInactive, false)
        try assertShared(UserSettings.secretsLockOnSleep, false)
        try assertShared(UserSettings.secretsLockAfterIdleMinutes, 30)
    }

    /// 3.3.12: a shared command's binding, changed and cleared in A, is B's.
    func test_3_3_12_sharedCommandBindingShared() throws {
        let (appA, appB) = try pair()
        let key = UserSettings.sharedKeyCommandBindings
        XCTAssertTrue(SharedSettingKeys.applicationSuite.contains(key.name))
        let off = KeyCommandBinding(shortcut: nil, isEnabled: false)
        appA.set([ApplicationSuiteKeyCommands.showSettingsID: off], for: key)
        XCTAssertEqual(appB.get(key)[ApplicationSuiteKeyCommands.showSettingsID], off)
        appA.remove(key)
        XCTAssertNil(appB.get(key)[ApplicationSuiteKeyCommands.showSettingsID])
        // The registry files the shared section's commands under the shared key.
        let registry = KeyCommandRegistry(hotkeys: InertHotkeyStore())
        registry.install(ApplicationSuiteKeyCommands.section {})
        XCTAssertTrue(registry.isShared(ApplicationSuiteKeyCommands.showSettingsID))
    }

    /// 3.3.14: every check above is under a scratch home: the real group
    /// suite (under the scratch real home) is never written, and the shared
    /// secure location is in memory.
    func test_3_3_14_scratchHomeOnly() throws {
        let app = try open(ApplicationSuiteFixture.hostName)
        XCTAssertTrue(app.settings.dataArea.isTestHome)
        XCTAssertTrue(app.settings.dataArea.url.path.hasPrefix(scratch.testHome.path))
        XCTAssertTrue(app.settings.secureProvider.sharedKeychain is InMemorySuiteSecretKeychain)
        app.store.set("solarized-dark", for: UserSettings.activeThemeID)
        let real = scratch.realGroupSuite(groupID: suite.appGroupID)
        XCTAssertNil(real.object(forKey: SharedSettingKeys.activeThemeID))
        let untouched = try ApplicationSuiteSettings(
            definition: suite, appName: "ADEmail", environment: scratch.testHomeEnvironment,
            realHome: scratch.realHome)
        XCTAssertTrue(untouched.secureProvider.sharedKeychain is InMemorySuiteSecretKeychain)
    }
}
