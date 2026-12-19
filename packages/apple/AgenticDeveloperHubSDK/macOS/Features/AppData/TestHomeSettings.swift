import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKPermissions
import AgenticDeveloperHubSDKPermissionsUI
import Foundation

/// Keeps a test home's settings out of the owner's defaults.
///
/// Every `UserSetting` reads and writes `UserSettings.shared`, which goes to
/// `UserDefaults.standard` (the app's own domain) and the Keychain. A copy run
/// with `APP_TEST_HOME` set — the one scripts and checks drive — would change
/// the owner's real settings with every write. Under a test home this points
/// `UserSettings.shared` at `TestHomeSettings.db` in the scratch home's support
/// folder and secure settings at memory, before any feature is built, so the
/// owner's domain and Keychain are never touched. Replacing `shared` refreshes
/// every setting's mirror (`UserSettings.sharedChanges`).
@MainActor
public enum TestHomeSettings {

    /// The settings file beside the scratch home's `<Name>.db`.
    public static let fileName = "TestHomeSettings.db"

    /// Installs the test home's store when `APP_TEST_HOME` is set; returns the
    /// file it uses, or nil when there is no test home (nothing changes).
    @discardableResult
    public static func installIfNeeded(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL? {
        guard let url = settingsURL(environment: environment) else { return nil }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // A file that cannot open still never falls back to the owner's
        // defaults: memory is the answer then, empty each launch.
        let provider: SettingsStorageProvider =
            (try? SqliteStorageProvider(path: url.path)) ?? InMemorySettingsStorageProvider()
        UserSettings.shared = UserSettings(
            with: provider, secureSettingsProvider: InMemorySecureSettingsStorageProvider())
        installSideStores()
        return url
    }

    /// Points the flags kept outside `UserSettings` at memory: the permission
    /// records (the keychain grants, which a keychain read records and an
    /// unknown one erases, and the walkthrough flag) and the custom file-type
    /// list. Each otherwise writes `UserDefaults.standard`, the owner's own
    /// domain, so a scratch home's copy left a `<bundle id>.plist` in the real
    /// `~/Library/Preferences` (contract application-suite, criterion 13.5).
    /// Called by every test home: here, and by `ApplicationSuiteSettings`'s
    /// `install(into:)` for an app built on the suite's starting type.
    public static func installSideStores() {
        PermissionRecords.defaults = permissionRecords()
        CustomFileTypeMappings.defaults = InMemoryUserDefaults()
    }

    /// A test home's permission records: memory, with the first-launch
    /// walkthrough already done.
    ///
    /// Memory is empty at every launch, so an empty store would put the
    /// walkthrough's app-modal alert up at every launch of a test home — the
    /// copy scripts and checks drive. While it is up AppKit refuses every
    /// action aimed at another window and beeps for each one
    /// (`-[NSControl sendAction:to:]` beeps when the send fails inside a modal
    /// session), so a script's presses, closes and picks did nothing but beep.
    /// Before test homes kept to memory they read the owner's flag, which is
    /// set, and saw no walkthrough; this keeps that. The walkthrough still runs
    /// when asked for (`PermissionWalkthrough.run`, Settings ▸ Permissions).
    public static func permissionRecords() -> UserDefaults {
        let defaults = InMemoryUserDefaults()
        defaults.set(true, forKey: PermissionWalkthrough.walkthroughCompleteKey)
        return defaults
    }

    /// Where a test home's settings go, or nil outside a test home.
    public static func settingsURL(environment: [String: String]) -> URL? {
        guard let home = environment[AppStorageLocation.testHomeVariable], !home.isEmpty else { return nil }
        return AppStorageLocation.supportDirectory(environment: environment)
            .appendingPathComponent(fileName, isDirectory: false)
    }
}
