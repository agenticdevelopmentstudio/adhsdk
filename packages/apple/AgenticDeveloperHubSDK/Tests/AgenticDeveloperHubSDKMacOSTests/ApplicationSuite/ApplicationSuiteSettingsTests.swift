import AgenticDeveloperHubSDKCore
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Criterion 1.3: a setting is declared shared or per-app and stored
/// accordingly. Two apps of one suite (the host and ADEmail) are two
/// `ApplicationSuiteSettings` over one scratch home. One test per case
/// (1.3.1 to 1.3.11; 1.3.12 is this class passing). No test touches the
/// real home, the real group suite or the real Keychain.
@MainActor
final class ApplicationSuiteSettingsTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    private let suite = ApplicationSuiteFixture.definition()
    private let host = ApplicationSuiteFixture.hostName
    private let theme = SuiteTestKey<String>(name: SharedSettingKeys.activeThemeID, defaultValue: "default-theme")
    private let fontSize = SuiteTestKey<Int>(name: "editor.font_size", defaultValue: 12)

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    /// One app's settings under the scratch home, as a settings store.
    private func open(
        _ app: String, keychain: (any AIProviderSecretKeychain)? = nil
    ) throws -> (settings: ApplicationSuiteSettings, store: SettingsStore) {
        let settings = try ApplicationSuiteSettings(
            definition: suite, appName: app, environment: scratch.testHomeEnvironment,
            realHome: scratch.realHome, sharedKeychain: keychain)
        let store = SettingsStore(with: settings.provider, secureSettingsProvider: settings.secureProvider)
        return (settings, store)
    }

    private func synchronize(_ file: URL) {
        CFPreferencesAppSynchronize(file.path as CFString)
    }

    /// 1.3.1: the declaration (the shared key set) decides the store.
    func test_1_3_1_declarationDecidesStore() throws {
        let declared = SharedSettingKeys(names: ["custom.shared"])
        let settings = try ApplicationSuiteSettings(
            definition: suite, appName: host, environment: scratch.testHomeEnvironment,
            realHome: scratch.realHome, sharedKeys: declared)
        XCTAssertEqual(settings.provider.scope(of: "custom.shared"), .shared)
        XCTAssertEqual(settings.provider.scope(of: SharedSettingKeys.activeThemeID), .perApp)
        settings.provider.set(true, for: SuiteTestKey<Bool>(name: "custom.shared", defaultValue: false))
        XCTAssertEqual(settings.sharedPreferences.defaults.object(forKey: "custom.shared") as? Bool, true)
        XCTAssertNil(settings.provider.perAppDefaults.object(forKey: "custom.shared"))
    }

    /// 1.3.2 (a): a shared setting A writes, B reads with the same value.
    func test_1_3_2_sharedSettingWrittenByAReadByB() throws {
        let appA = try open(host)
        let appB = try open("ADEmail")
        appA.store.set("dark-theme", for: theme)
        XCTAssertEqual(appB.store.get(theme), "dark-theme")
    }

    /// 1.3.3 (a): before anyone writes, B reads the default.
    func test_1_3_3_unwrittenSharedSettingReadsDefault() throws {
        let appB = try open("ADEmail")
        XCTAssertEqual(appB.store.get(theme), "default-theme")
        XCTAssertFalse(appB.store.contains(theme))
    }

    /// 1.3.4 (a): overwriting and removing in A are seen by B.
    func test_1_3_4_overwriteAndRemoveSeenByB() throws {
        let appA = try open(host)
        let appB = try open("ADEmail")
        appA.store.set("one", for: theme)
        appA.store.set("two", for: theme)
        XCTAssertEqual(appB.store.get(theme), "two")
        appA.store.remove(theme)
        XCTAssertEqual(appB.store.get(theme), "default-theme")
    }

    /// 1.3.5 (b): a per-app setting A writes is absent from B.
    func test_1_3_5_perAppSettingAbsentFromOtherApp() throws {
        let appA = try open(host)
        let appB = try open("ADEmail")
        appA.store.set(18, for: fontSize)
        XCTAssertEqual(appA.store.get(fontSize), 18)
        XCTAssertEqual(appB.store.get(fontSize), 12)
        XCTAssertFalse(appB.store.contains(fontSize))
    }

    /// 1.3.6 (b): the same per-app key keeps each app's own value.
    func test_1_3_6_samePerAppKeyKeepsEachAppsValue() throws {
        let appA = try open(host)
        let appB = try open("ADEmail")
        appA.store.set(14, for: fontSize)
        appB.store.set(20, for: fontSize)
        XCTAssertEqual(appA.store.get(fontSize), 14)
        XCTAssertEqual(appB.store.get(fontSize), 20)
    }

    /// 1.3.7 (c): a per-app setting is stored in A's own folder of the data area.
    func test_1_3_7_perAppSettingStoredInAppsFolder() throws {
        let appA = try open(host)
        appA.store.set(16, for: fontSize)
        let file = appA.settings.dataArea.perAppPreferencesFileURL(forApp: host)
        XCTAssertEqual(file.deletingLastPathComponent(), appA.settings.dataArea.folder(forApp: host))
        synchronize(file)
        let stored = try XCTUnwrap(NSDictionary(contentsOf: file), "no preferences file at \(file.path)")
        XCTAssertEqual(stored[fontSize.name] as? Int, 16)
        XCTAssertNil(appA.settings.sharedPreferences.defaults.object(forKey: fontSize.name))
    }

    /// 1.3.8 (d): a secure shared setting goes to the Keychain group
    /// `com.agenticdevelopmentstudio.shared` (team-prefixed), under the suite's id.
    func test_1_3_8_secureSharedSettingUsesSharedAccessGroup() throws {
        let settings = try ApplicationSuiteSettings(
            definition: suite, appName: host, environment: [:], realHome: scratch.realHome,
            realSharedDefaults: { [scratch] in scratch?.realGroupSuite(groupID: $0) },
            perAppSecure: InMemorySecureSettingsStorageProvider(),
            entitledAccessGroup: { "TEAMID." + $0 })
        // The group is the current location of the recovery (7.3) around it.
        let recovering = try XCTUnwrap(settings.secureProvider.sharedKeychain as? RecoveringKeychainLocation)
        let keychain = try XCTUnwrap(recovering.current as? SharedGroupAIProviderKeychain)
        XCTAssertEqual(keychain.accessGroup, "TEAMID.com.agenticdevelopmentstudio.shared")
        XCTAssertEqual(keychain.service, suite.id)
    }

    /// 1.3.9 (d): a secure shared setting A writes, B reads.
    func test_1_3_9_secureSharedSettingWrittenByAReadByB() throws {
        let group = InMemorySuiteSecretKeychain()
        let appA = try open(host, keychain: group)
        let appB = try open("ADEmail", keychain: group)
        let secret = SuiteTestKey<String>(
            name: SharedSettingKeys.aiProviderConfigPrefix + "x.field.api_key", defaultValue: "", isSecure: true)
        appA.store.set("sk-shared", for: secret)
        XCTAssertEqual(appB.store.get(secret), "sk-shared")
        XCTAssertEqual(group.value(forAccount: secret.name), "sk-shared")
    }

    /// 1.3.10 (d): a secure value never lands in the shared preferences or an app's folder.
    func test_1_3_10_secureValueNeverInPlainStores() throws {
        let appA = try open(host, keychain: InMemorySuiteSecretKeychain())
        let secretValue = "sk-\(UUID().uuidString)"
        let secret = SuiteTestKey<String>(
            name: SharedSettingKeys.aiProviderConfigPrefix + "y.field.api_key", defaultValue: "", isSecure: true)
        appA.store.set(secretValue, for: secret)
        appA.store.set(13, for: fontSize)
        appA.store.set("plain", for: theme)
        let area = appA.settings.dataArea
        synchronize(area.sharedPreferencesFileURL)
        synchronize(area.perAppPreferencesFileURL(forApp: host))
        let shared = appA.settings.sharedPreferences.defaults.dictionaryRepresentation()
        XCTAssertFalse(shared.values.contains { ($0 as? String) == secretValue })
        XCTAssertNil(appA.settings.provider.perAppDefaults.object(forKey: secret.name))
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: area.url, includingPropertiesForKeys: nil))
        for case let file as URL in enumerator {
            guard let data = try? Data(contentsOf: file) else { continue }
            XCTAssertNil(data.range(of: Data(secretValue.utf8)), "secret found in \(file.path)")
        }
    }

    /// 1.3.11: the toolkit's shared key set (plus the appearance mode) is
    /// shared; any other key is per-app.
    func test_1_3_11_sharedSettingKeysRoutedSharedOthersPerApp() throws {
        let appA = try open(host)
        for name in SharedSettingKeys.all.names {
            XCTAssertEqual(appA.settings.provider.scope(of: name), .shared, name)
        }
        XCTAssertEqual(appA.settings.provider.scope(of: "aiplugin.config.1234.model"), .shared)
        XCTAssertEqual(appA.settings.provider.scope(of: SharedSettingKeys.appearanceMode), .shared)
        XCTAssertEqual(appA.settings.provider.scope(of: "editor.font_size"), .perApp)
        XCTAssertEqual(appA.settings.provider.scope(of: "show_dock_icon"), .perApp)
    }
}
