import AgenticDeveloperHubSDKCore
@preconcurrency import KeyboardShortcuts
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Review finding 8.12: `KeyCommandRegistry.shared` and the static
/// `UserSetting`s it reads are made when the app delegate is, before
/// `openSuite()` installs the suite's settings providers. Installing a
/// provider has to make every existing mirror read from the new provider,
/// or the menus show defaults and the next rebind writes a dictionary with
/// one entry over the suite's saved bindings. The suite is a scratch one
/// (`ApplicationSuiteScratch`, an in-memory suite keychain); the process's
/// `UserSettings.shared` is an in-memory store for the test, restored after,
/// and the registry's chords go to an `InertHotkeyStore`.
@MainActor
final class SettingsProviderInstallReloadTests: XCTestCase {

    private static let firstID = "test.reload.first"
    private static let secondID = "test.reload.second"
    private static let sharedID = "test.reload.shared"

    private var scratch: ApplicationSuiteScratch!
    private var savedSettings: UserSettings!
    private let suite = ApplicationSuiteFixture.definition()

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
        savedSettings = UserSettings.shared
        UserSettings.shared = UserSettings(
            with: InMemorySettingsStorageProvider(),
            secureSettingsProvider: InMemorySecureSettingsStorageProvider())
    }

    override func tearDown() async throws {
        UserSettings.shared = savedSettings
        scratch.remove()
        try await super.tearDown()
    }

    private func openHost() throws -> ApplicationSuiteSettings {
        try ApplicationSuiteSettings(
            definition: suite, appName: ApplicationSuiteFixture.hostName, environment: scratch.testHomeEnvironment,
            realHome: scratch.realHome, sharedKeychain: InMemorySuiteSecretKeychain())
    }

    private func binding(_ key: KeyboardShortcuts.Key) -> KeyCommandBinding {
        KeyCommandBinding(shortcut: KeyboardShortcuts.Shortcut(key, modifiers: [.command, .option]), isEnabled: true)
    }

    /// A registry made before the suite opens, as the app delegate's is.
    private func makeRegistry() -> KeyCommandRegistry {
        let registry = KeyCommandRegistry(hotkeys: InertHotkeyStore())
        registry.install(KeyCommandSection(
            title: "Own", scope: .app,
            commands: [
                KeyCommandDescriptor(id: Self.firstID, title: "First") {},
                KeyCommandDescriptor(id: Self.secondID, title: "Second") {}
            ]))
        registry.install(KeyCommandSection(
            title: "Shared", scope: .global, isShared: true,
            commands: [KeyCommandDescriptor(id: Self.sharedID, title: "Shared") {}]))
        return registry
    }

    /// 8.12: bindings saved in the suite store are what the settings made
    /// before the provider install read after it, and what the registry
    /// answers.
    func test_8_12_k_bindingSavedInSuiteIsVisibleAfterProviderInstall() throws {
        let registry = makeRegistry()
        let earlySetting = UserSetting<[String: KeyCommandBinding]>("keyCommandBindings", default: [:])
        XCTAssertTrue(earlySetting.currentValue.isEmpty)

        let host = try openHost()
        let saved = [Self.firstID: binding(.f5), Self.secondID: binding(.f6)]
        let savedShared = [Self.sharedID: binding(.f7)]
        let suiteStore = SettingsStore(with: host.provider, secureSettingsProvider: host.secureProvider)
        suiteStore.set(saved, for: UserSettings.keyCommandBindings)
        suiteStore.set(savedShared, for: UserSettings.sharedKeyCommandBindings)

        host.install(into: UserSettings.shared)

        XCTAssertEqual(earlySetting.currentValue, saved)
        XCTAssertEqual(UserSettings.keyCommandBindings.currentValue, saved)
        XCTAssertEqual(UserSettings.sharedKeyCommandBindings.currentValue, savedShared)
        XCTAssertEqual(registry.binding(for: Self.firstID), saved[Self.firstID])
        XCTAssertEqual(registry.binding(for: Self.secondID), saved[Self.secondID])
        XCTAssertEqual(registry.binding(for: Self.sharedID), savedShared[Self.sharedID])
    }

    /// 8.12: a rebind after the install writes the suite's saved bindings
    /// with the one changed, never a dictionary holding only the new one.
    func test_8_12_k_rebindAfterProviderInstallKeepsOtherSavedBindings() throws {
        let registry = makeRegistry()
        let host = try openHost()
        let suiteStore = SettingsStore(with: host.provider, secureSettingsProvider: host.secureProvider)
        suiteStore.set(
            [Self.firstID: binding(.f5), Self.secondID: binding(.f6)],
            for: UserSettings.keyCommandBindings)

        host.install(into: UserSettings.shared)
        registry.setBinding(binding(.f8), for: Self.firstID)

        XCTAssertEqual(
            suiteStore.get(UserSettings.keyCommandBindings),
            [Self.firstID: binding(.f8), Self.secondID: binding(.f6)])
    }

    /// 8.12: an install that changes no value wakes no observer, so it
    /// starts no push or rebuild.
    func test_8_12_k_providerInstallWithUnchangedValueDoesNotRepublish() throws {
        let setting = UserSetting<Int>("test.reload.unchanged", default: 3)
        var published = 0
        let cancellable = setting.$currentValue.dropFirst().sink { _ in published += 1 }
        defer { cancellable.cancel() }

        UserSettings.shared.installSettingsProvider(InMemorySettingsStorageProvider())

        XCTAssertEqual(published, 0)
        XCTAssertEqual(setting.currentValue, 3)
    }
}
