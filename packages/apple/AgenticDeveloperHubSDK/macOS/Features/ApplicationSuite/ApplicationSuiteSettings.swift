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
///
/// A secure shared value filed where the suite's apps kept it before the
/// suite (the old shared AI provider group, then the host's own bundle id,
/// the suite's id, then each retired bundle id of
/// `definition.retiredIdentities`, newest first) is still found: the shared
/// location is a `RecoveringKeychainLocation`, which stores it again in the
/// shared group and leaves the old item. The hub session's three items are
/// recovered together.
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
    ///     for a group name (`KeychainHelper.entitledAccessGroup`); never
    ///     asked under a scratch home.
    ///   - retiredKeychain: opens a retired location from its service and its
    ///     access group (nil: the login keychain). Nil: under a scratch home
    ///     nothing is recovered, otherwise ``systemRetiredKeychain(service:accessGroup:)``.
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
        entitledAccessGroup: (String) -> String? = KeychainHelper.entitledAccessGroup,
        retiredKeychain: RetiredKeychainOpener? = nil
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
        // Under a scratch home no Keychain is read, not even to ask which
        // team-prefixed group this binary carries.
        let group = dataArea.isTestHome
            ? definition.sharedKeychainGroup
            : entitledAccessGroup(definition.sharedKeychainGroup) ?? definition.sharedKeychainGroup
        let sharedLocation: any AIProviderSecretKeychain = sharedKeychain ?? (dataArea.isTestHome
            ? InMemorySuiteSecretKeychain()
            : SharedGroupAIProviderKeychain(accessGroup: group, service: definition.id))
        var opener: RetiredKeychainOpener? = retiredKeychain
        if opener == nil, !dataArea.isTestHome {
            opener = { service, accessGroup in
                ApplicationSuiteSettings.systemRetiredKeychain(service: service, accessGroup: accessGroup)
            }
        }
        let keychain: any AIProviderSecretKeychain
        if let opener {
            keychain = ApplicationSuiteSettings.recovering(
                sharedLocation, definition: definition, sharedGroup: group, opener: opener,
                clearedAccounts: DefaultsKeychainRecoveryLedger(defaults: shared))
        } else {
            keychain = sharedLocation
        }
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

    /// `shared`, finding a secret in the retired locations: first the
    /// studio's old shared AI provider service in `sharedGroup`
    /// (`SharedGroupAIProviderKeychain.service`, where the apps kept the AI
    /// keys before the suite), then the host's own service in the login
    /// keychain (the suite's id, which is the host's bundle id: where the
    /// host filed its secrets before the suite, the hub session's
    /// `adh.api.*` items among them, under `HubKeychainHelper.service`), then
    /// each of the definition's other retired bundle ids in the login
    /// keychain, newest first. With no retired location it is `shared`
    /// itself.
    ///
    /// The old shared AI provider service is read only
    /// (``ReadOnlyKeychainLocation``): the studio's apps outside the suite
    /// still keep their keys there, so a secret cleared in the suite is
    /// never deleted from it. `clearedAccounts` records the clear instead,
    /// so the secret is not recovered from there again.
    public static func recovering(
        _ shared: any AIProviderSecretKeychain,
        definition: ApplicationSuiteDefinition,
        sharedGroup: String,
        opener: RetiredKeychainOpener,
        clearedAccounts: (any KeychainRecoveryLedger)? = nil
    ) -> any AIProviderSecretKeychain {
        let loginServices = [definition.id]
            + definition.retiredBundleIdentifiers.filter { $0 != definition.id }
        let retired = [ReadOnlyKeychainLocation(opener(SharedGroupAIProviderKeychain.service, sharedGroup))]
            + loginServices.map { opener($0, nil) }
        return RecoveringKeychainLocation(
            current: shared, retired: retired, accountGroups: [SharedSettingKeys.hubSession],
            clearedAccounts: clearedAccounts)
    }

    /// The real Keychain at a retired location: the group's service, or the
    /// service's items in the login keychain when `accessGroup` is nil.
    public static func systemRetiredKeychain(service: String, accessGroup: String?) -> any SecretKeychainLocation {
        guard let accessGroup else { return LoginKeychainLocation(service: service) }
        return SharedGroupAIProviderKeychain(accessGroup: accessGroup, service: service)
    }

    /// Sends `store`'s non-secure keys to ``provider`` and its secure keys to
    /// ``secureProvider``. The store stays the same object, so every
    /// `UserSetting` already made reads through the suite from now on.
    ///
    /// Under a scratch home it also points the flags kept outside the store
    /// at memory (`TestHomeSettings.installSideStores()`), so nothing the
    /// app records goes to the owner's `UserDefaults.standard`.
    public func install(into store: SettingsStore = UserSettings.shared) {
        store.installSettingsProvider(provider)
        store.installSecureSettingsProvider(secureProvider)
        if dataArea.isTestHome {
            TestHomeSettings.installSideStores()
        }
    }
}

extension ApplicationSuiteSettings {

    /// Opens a retired Keychain location from its service and its access
    /// group (nil: the login keychain).
    public typealias RetiredKeychainOpener = (_ service: String, _ accessGroup: String?) -> any SecretKeychainLocation

    /// Why the settings could not be opened.
    public enum OpenError: Error, Equatable {
        /// The app is not one of the suite's apps.
        case unknownApp(String)
        /// The system would not open a defaults suite at this name.
        case preferencesUnavailable(String)
    }
}
