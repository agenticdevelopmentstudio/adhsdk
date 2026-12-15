import AgenticDeveloperHubSDKCore
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Criterion 3.4: every setting under an app's card is that app's alone,
/// kept in its own preferences in the data area. Two apps (the host and
/// ADEmail) over one scratch home, each with its own `SettingsStore`; the
/// settings are the toolkit's own `UserSetting`s the panels write.
@MainActor
final class ApplicationSuitePerAppValuesTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    private let suite = ApplicationSuiteFixture.definition()
    private let host = ApplicationSuiteFixture.hostName

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    private func open(_ app: String) throws -> (settings: ApplicationSuiteSettings, store: SettingsStore) {
        let settings = try ApplicationSuiteSettings(
            definition: suite, appName: app, environment: scratch.testHomeEnvironment,
            realHome: scratch.realHome, sharedKeychain: InMemorySuiteSecretKeychain())
        let store = SettingsStore(with: settings.provider, secureSettingsProvider: settings.secureProvider)
        return (settings, store)
    }

    /// Asserts `key` is per-app: A's value leaves B's earlier value, and the
    /// reverse.
    private func assertPerApp<Value: Codable & Sendable & Equatable>(
        _ key: UserSetting<Value>, a valueA: Value, b valueB: Value,
        file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let appA = try open(host)
        let appB = try open("ADEmail")
        XCTAssertEqual(appA.settings.provider.scope(of: key.name), .perApp, key.name, file: file, line: line)
        appB.store.set(valueB, for: key)
        appA.store.set(valueA, for: key)
        XCTAssertEqual(appB.store.get(key), valueB, key.name, file: file, line: line)
        appB.store.remove(key)
        XCTAssertEqual(appA.store.get(key), valueA, key.name, file: file, line: line)
    }

    /// 3.4.1: Launch at Login, both ways.
    func test_3_4_1_launchAtLoginPerApp() throws {
        try assertPerApp(UserSettings.launchAtLogin, a: true, b: false)
        try assertPerApp(UserSettings.launchAtLogin, a: false, b: true)
    }

    /// 3.4.2: Window Behavior's two settings.
    func test_3_4_2_windowBehaviorPerApp() throws {
        try assertPerApp(UserSettings.recentWindowsCount, a: 3, b: 25)
        let policies = ReopenOnLaunchPolicy.allCases
        XCTAssertGreaterThan(policies.count, 1)
        try assertPerApp(UserSettings.reopenOnLaunchPolicy, a: policies[0], b: policies[1])
    }

    /// 3.4.3: a binding of a command only A has is not written into B's
    /// settings, and B's own bindings stay.
    func test_3_4_3_ownCommandBindingPerApp() throws {
        let appA = try open(host)
        let appB = try open("ADEmail")
        let key = UserSettings.keyCommandBindings
        XCTAssertEqual(appA.settings.provider.scope(of: key.name), .perApp)
        let bOwn = ["ademail.compose": KeyCommandBinding(shortcut: nil, isEnabled: true)]
        appB.store.set(bOwn, for: key)
        appA.store.set(["kitchen.palette": KeyCommandBinding(shortcut: nil, isEnabled: false)], for: key)
        XCTAssertNil(appB.store.get(key)["kitchen.palette"])
        XCTAssertEqual(appB.store.get(key), bOwn)
        // The registry files an own section's command under the per-app key.
        let registry = KeyCommandRegistry(hotkeys: InertHotkeyStore())
        registry.install(KeyCommandSection(title: "Palette", scope: .app, commands: [
            KeyCommandDescriptor(id: "kitchen.palette", title: "Palette", run: {})
        ]))
        XCTAssertFalse(registry.isShared("kitchen.palette"))
    }

    /// 3.4.4: two apps each with their own command of one id: A's binding
    /// leaves B's.
    func test_3_4_4_sameIDOwnCommandsStayApart() throws {
        let appA = try open(host)
        let appB = try open("ADEmail")
        let key = UserSettings.keyCommandBindings
        appB.store.set(["window.show": KeyCommandBinding(shortcut: nil, isEnabled: true)], for: key)
        appA.store.set(["window.show": KeyCommandBinding(shortcut: nil, isEnabled: false)], for: key)
        XCTAssertEqual(appB.store.get(key)["window.show"]?.isEnabled, true)
        XCTAssertEqual(appA.store.get(key)["window.show"]?.isEnabled, false)
    }

    /// 3.4.5: the Debug testing words' two settings.
    func test_3_4_5_testingWordsPerApp() throws {
        try assertPerApp(UserSettings.privacyTestingWordsEnabled, a: true, b: false)
        try assertPerApp(UserSettings.privacyTestingWordsPath, a: "/tmp/a.json", b: "/tmp/b.json")
    }

    /// 3.4.6: every per-app value goes to `<area>/<App>/Preferences.plist`,
    /// never to the shared preferences.
    func test_3_4_6_perAppValuesInTheAppsOwnFile() throws {
        let appA = try open(host)
        appA.store.set(true, for: UserSettings.launchAtLogin)
        appA.store.set(7, for: UserSettings.recentWindowsCount)
        appA.store.set(["x": KeyCommandBinding(shortcut: nil, isEnabled: false)], for: UserSettings.keyCommandBindings)
        appA.store.set(true, for: UserSettings.privacyTestingWordsEnabled)
        appA.store.set("/tmp/a.json", for: UserSettings.privacyTestingWordsPath)
        let file = appA.settings.dataArea.perAppPreferencesFileURL(forApp: host)
        XCTAssertEqual(file.lastPathComponent, "Preferences.plist")
        XCTAssertEqual(file.deletingLastPathComponent(), appA.settings.dataArea.folder(forApp: host))
        CFPreferencesAppSynchronize(file.path as CFString)
        let names = [UserSettings.launchAtLogin.name, UserSettings.recentWindowsCount.name,
                     UserSettings.keyCommandBindings.name, UserSettings.privacyTestingWordsEnabled.name,
                     UserSettings.privacyTestingWordsPath.name]
        for name in names {
            XCTAssertNotNil(appA.settings.provider.perAppDefaults.object(forKey: name), name)
            XCTAssertNil(appA.settings.sharedPreferences.defaults.object(forKey: name), name)
        }
        let written = try XCTUnwrap(NSDictionary(contentsOf: file) as? [String: Any])
        for name in names {
            XCTAssertNotNil(written[name], "\(name) not in \(file.path)")
        }
    }
}
