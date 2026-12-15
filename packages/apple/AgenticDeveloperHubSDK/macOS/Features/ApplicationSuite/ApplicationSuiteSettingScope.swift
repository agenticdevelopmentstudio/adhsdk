import AgenticDeveloperHubSDKCore
import Foundation

/// Whether a setting of a suite's app is one value for the whole suite or
/// each app's own.
///
/// The declaration is a shared-settings key set: a key it contains, by name
/// or prefix, is shared; every other key is per-app. The suite's set is
/// `SharedSettingKeys.applicationSuite`.
public enum ApplicationSuiteSettingScope: String, Sendable, Hashable {
    /// One value for every app of the suite, kept in the shared preferences
    /// (or, for a secure setting, the shared Keychain group).
    case shared
    /// Each app's own value, kept in the app's folder of the data area (or,
    /// for a secure setting, the app's own Keychain service).
    case perApp

    /// The scope `sharedKeys` declares for the key named `name`.
    public static func scope(
        of name: String, sharedKeys: SharedSettingKeys = .applicationSuite
    ) -> ApplicationSuiteSettingScope {
        sharedKeys.contains(name) ? .shared : .perApp
    }
}
