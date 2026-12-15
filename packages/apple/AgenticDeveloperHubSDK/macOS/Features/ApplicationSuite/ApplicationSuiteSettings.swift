import AgenticDeveloperHubSDKCore
import Foundation

/// One app's settings in a suite, assembled from the suite's definition: the
/// data area, the shared preferences, and the two providers an app installs
/// into its settings store (``install(into:)``).
///
/// | Setting | Where it is kept |
/// |---|---|
/// | shared | the group's defaults suite (a scratch home: a file in `<area>/Library/Preferences/`) |
/// | per-app | `<area>/<App>/Preferences.plist` |
/// | secure, shared | Keychain group `<team>.com.agenticdevelopmentstudio.shared` (a scratch home: memory) |
/// | secure, per-app | the app's own secure provider (a scratch home: in memory) |
///
/// A key is shared when `sharedKeys` contains it (`ApplicationSuiteSettingScope`).
@MainActor
public final class ApplicationSuiteSettings {

    public let definition: ApplicationSuiteDefinition
    public let appName: String
    public let dataArea: ApplicationSuiteDataArea
    public let sharedPreferences: ApplicationSuiteSharedPreferences
    public let provider: ApplicationSuiteSettingsProvider
    public let secureProvider: ApplicationSuiteSecureSettingsProvider

    /// - Parameters:
    ///   - definition: the suite.
    ///   - appName: the app these settings are for, one of `definition.apps`.
    ///   - environment: read for `APP_TEST_HOME`.
    ///   - realHome: the home without a scratch home; tests pass a scratch root.
    ///     Nil (an app's launch): the system's container for the group
    ///     (`ApplicationSuiteDataArea.resolve`).
    ///   - containerResolver: asks the system for the group's container when
    ///     `realHome` is nil and there is no scratch home.
    ///   - sharedKeys: which keys are shared.
    ///   - realSharedDefaults: opens the real group suite from the group id;
    ///     never called under a scratch home.
    ///   - sharedKeychain: the shared secure location. Nil: in memory under a
    ///     scratch home, otherwise the shared Keychain group as this binary is
    ///     entitled to it, under the suite's id.
    ///   - perAppSecure: the app's own secure provider. Nil: in memory under a
    ///     scratch home, otherwise `UserSettings.shared`'s current one.
    ///   - entitledAccessGroup: the team-prefixed group this binary carries
    ///     for a group name (`KeychainHelper.entitledAccessGroup`).
    public init(
        definition: ApplicationSuiteDefinition,
        appName: String,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        realHome: URL? = nil,
        containerResolver: ApplicationSuiteDataRule.ContainerResolver =
            ApplicationSuiteDataRule.systemContainerResolver,
        sharedKeys: SharedSettingKeys = .applicationSuite,
        realSharedDefaults: (String) -> UserDefaults? = { UserDefaults(suiteName: $0) },
        sharedKeychain: (any AIProviderSecretKeychain)? = nil,
        perAppSecure: SecureSettingsStorageProvider? = nil,
        entitledAccessGroup: (String) -> String? = KeychainHelper.entitledAccessGroup
    ) throws {
        guard definition.apps.contains(where: { $0.name == appName }) else {
            throw OpenError.unknownApp(appName)
        }
        let dataArea = try ApplicationSuiteDataArea.resolve(
            definition: definition, environment: environment, realHome: realHome,
            containerResolver: containerResolver)
        guard let shared = ApplicationSuiteSharedPreferences.resolve(
            dataArea: dataArea, realSuite: { realSharedDefaults(definition.appGroupID) })
        else {
            throw OpenError.preferencesUnavailable(definition.appGroupID)
        }
        let perAppURL = dataArea.perAppPreferencesFileURL(forApp: appName)
        try FileManager.default.createDirectory(
            at: perAppURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let perAppDefaults = UserDefaults(suiteName: perAppURL.path) else {
            throw OpenError.preferencesUnavailable(perAppURL.path)
        }
        let keychain: any AIProviderSecretKeychain = sharedKeychain ?? (dataArea.isTestHome
            ? InMemorySuiteSecretKeychain()
            : SharedGroupAIProviderKeychain(
                accessGroup: entitledAccessGroup(definition.sharedKeychainGroup) ?? definition.sharedKeychainGroup,
                service: definition.id))
        let ownSecure: SecureSettingsStorageProvider = perAppSecure ?? (dataArea.isTestHome
            ? InMemorySecureSettingsStorageProvider()
            : UserSettings.shared.secureSettingsStorageProvider)

        self.definition = definition
        self.appName = appName
        self.dataArea = dataArea
        let preferences = ApplicationSuiteSharedPreferences(defaults: shared, sharedKeys: sharedKeys)
        self.sharedPreferences = preferences
        self.provider = ApplicationSuiteSettingsProvider(
            sharedPreferences: preferences, perAppDefaults: perAppDefaults)
        self.secureProvider = ApplicationSuiteSecureSettingsProvider(
            sharedKeychain: keychain, perApp: ownSecure, sharedKeys: sharedKeys)
    }

    /// Sends `store`'s non-secure keys to ``provider`` and its secure keys to
    /// ``secureProvider``. The store stays the same object, so every
    /// `UserSetting` already made reads through the suite from now on.
    public func install(into store: SettingsStore = UserSettings.shared) {
        store.installSettingsProvider(provider)
        store.installSecureSettingsProvider(secureProvider)
    }
}

extension ApplicationSuiteSettings {

    /// Why the settings could not be opened.
    public enum OpenError: Error, Equatable {
        /// The app is not one of the suite's apps.
        case unknownApp(String)
        /// The system would not open a defaults suite at this name.
        case preferencesUnavailable(String)
    }
}
