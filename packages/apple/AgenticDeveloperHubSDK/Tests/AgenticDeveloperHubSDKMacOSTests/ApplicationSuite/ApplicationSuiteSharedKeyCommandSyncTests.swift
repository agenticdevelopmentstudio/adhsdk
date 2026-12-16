import AgenticDeveloperHubSDKCore
@preconcurrency import KeyboardShortcuts
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Review finding 8.7: a shared command rebound in one app of the suite
/// reaches the other running apps' registries: their global chords are set
/// again and `bindingsDidChangeNotification` is posted, which the menu bridge
/// follows to set the menus' key equivalents. Two apps are two
/// `ApplicationSuiteSettings` over one scratch home; app B is the process's
/// `UserSettings.shared` for the test (restored after), and its registry
/// registers chords with an `InertHotkeyStore`, so nothing system-wide is
/// touched. The other app's write reaches B through B's shared preferences'
/// `reload()`, which is what B's change-stamp observer runs.
@MainActor
final class ApplicationSuiteSharedKeyCommandSyncTests: XCTestCase {

    private static let commandID = "test.suite.shared.global"

    private var scratch: ApplicationSuiteScratch!
    private var savedSettings: UserSettings!
    private let suite = ApplicationSuiteFixture.definition()

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
        savedSettings = UserSettings.shared
    }

    override func tearDown() async throws {
        UserSettings.shared = savedSettings
        scratch.remove()
        try await super.tearDown()
    }

    private func open(_ app: String) throws -> ApplicationSuiteSettings {
        try ApplicationSuiteSettings(
            definition: suite, appName: app, environment: scratch.testHomeEnvironment,
            realHome: scratch.realHome, sharedKeychain: InMemorySuiteSecretKeychain())
    }

    /// 8.7: app A rebinds a shared global command; app B's registry sets the
    /// new chord and posts `bindingsDidChangeNotification`.
    func test_8_7_k_sharedBindingReboundInOtherAppReachesThisRegistry() async throws {
        let appA = try open(ApplicationSuiteFixture.hostName)
        let appB = try open("ADEmail")
        UserSettings.shared = UserSettings(with: appB.provider, secureSettingsProvider: appB.secureProvider)
        let storeA = SettingsStore(with: appA.provider, secureSettingsProvider: appA.secureProvider)

        let hotkeys = InertHotkeyStore()
        let registry = KeyCommandRegistry(hotkeys: hotkeys)
        registry.install(KeyCommandSection(
            title: "Suite", scope: .global, isShared: true,
            commands: [KeyCommandDescriptor(id: Self.commandID, title: "Shared") {}]))
        XCTAssertTrue(registry.isShared(Self.commandID))

        let posted = expectation(forNotification: KeyCommandRegistry.bindingsDidChangeNotification, object: registry)
        posted.assertForOverFulfill = false
        let chord = KeyboardShortcuts.Shortcut(.f9, modifiers: [.command, .option])
        storeA.set(
            [Self.commandID: KeyCommandBinding(shortcut: chord, isEnabled: true)],
            for: UserSettings.sharedKeyCommandBindings)
        appB.sharedPreferences.reload()

        await fulfillment(of: [posted], timeout: 5)
        XCTAssertEqual(registry.shortcut(for: Self.commandID), chord)
        XCTAssertEqual(hotkeys.shortcut(for: KeyboardShortcuts.Name("keyCommand.\(Self.commandID)")), chord)
    }
}
