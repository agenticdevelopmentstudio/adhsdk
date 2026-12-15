import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase
import Foundation

/// The suite's shared data area: the App Group container of the suite's group
/// id, `<home>/Library/Group Containers/<group id>/`, holding one folder per
/// app (`<area>/<App>/`) with the app's one database in it
/// (`<area>/<App>/<App>.db`).
///
/// `<home>` is the scratch home `APP_TEST_HOME` names when it is set to
/// something, and the signed-in user's real home otherwise. The real home is
/// read from the user database, not from `NSHomeDirectory()`, which in a
/// sandboxed process is the app's container: the path is the same whether
/// the suite is sandboxed or not.
public struct ApplicationSuiteDataArea: Sendable, Hashable {

    /// The App Group id whose container this is.
    public let groupID: String

    /// The container: `<home>/Library/Group Containers/<group id>/`.
    public let url: URL

    /// Whether `<home>` is a scratch home (`APP_TEST_HOME`).
    public let isTestHome: Bool

    /// The path alone, the system not asked: for naming the area (the daemon
    /// probe's preferences suite) and for tests. An app that makes folders in
    /// the real area opens it through ``resolve(definition:environment:realHome:containerResolver:)``.
    /// - Parameters:
    ///   - definition: supplies the App Group id.
    ///   - environment: read for `APP_TEST_HOME`; empty counts as unset.
    ///   - realHome: the home used when no scratch home is set. Tests pass a
    ///     scratch root so nothing touches the real one.
    public init(
        definition: ApplicationSuiteDefinition,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        realHome: URL = ApplicationSuiteDataArea.realUserHome
    ) {
        let testHome = AppStorageLocation.testHome(environment: environment)
        self.groupID = definition.appGroupID
        self.isTestHome = testHome != nil
        self.url = Self.containerURL(groupID: definition.appGroupID, home: testHome ?? realHome)
    }

    private init(groupID: String, url: URL, isTestHome: Bool) {
        self.groupID = groupID
        self.url = url
        self.isTestHome = isTestHome
    }

    /// The data area an app opens its settings and database in, resolved as
    /// the app must before it makes a folder in it:
    ///
    /// - under a scratch home (`APP_TEST_HOME`), the plain path in it; the
    ///   system is never asked;
    /// - with `realHome` given (a test's scratch root), the plain path under it;
    /// - otherwise the system's container for the group
    ///   (`ApplicationSuiteDataRule.realDataArea`, through `containerResolver`),
    ///   which makes the container for this app and lets it write there. A
    ///   path built by hand is refused on a fresh Mac (`NSCocoaErrorDomain` 513).
    /// - Throws: `ApplicationSuiteDataRule.ContainerError.unavailable` when the
    ///   system gives no container (the binary lacks the group's entitlement).
    public static func resolve(
        definition: ApplicationSuiteDefinition,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        realHome: URL? = nil,
        containerResolver: ApplicationSuiteDataRule.ContainerResolver = ApplicationSuiteDataRule.systemContainerResolver
    ) throws -> ApplicationSuiteDataArea {
        if AppStorageLocation.testHome(environment: environment) != nil || realHome != nil {
            return ApplicationSuiteDataArea(
                definition: definition, environment: environment, realHome: realHome ?? realUserHome)
        }
        let url = try ApplicationSuiteDataRule.realDataArea(
            appGroup: definition.appGroupID, resolver: containerResolver)
        return ApplicationSuiteDataArea(groupID: definition.appGroupID, url: url, isTestHome: false)
    }

    /// `<home>/Library/Group Containers/<group id>/`.
    public static func containerURL(groupID: String, home: URL) -> URL {
        AppStorageLocation.suiteDataArea(inHome: home, appGroup: groupID)
    }

    /// The signed-in user's home directory from the user database, which a
    /// sandbox does not redirect. Falls back to `AppStorageLocation.currentUserHome`
    /// when the database has no entry.
    public static var realUserHome: URL {
        if let entry = getpwuid(getuid()), let directory = entry.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: directory), isDirectory: true)
        }
        return AppStorageLocation.currentUserHome
    }

    /// The folder of the app named `appName`: `<area>/<App>/`, the name made
    /// path-safe as the app support folder's is.
    public func folder(forApp appName: String) -> URL {
        url.appendingPathComponent(AppStorageLocation.folderName(for: appName), isDirectory: true)
    }

    /// The app's one database: `<area>/<App>/<App>.db`.
    public func databaseURL(forApp appName: String) -> URL {
        AppStorageLocation.databaseURL(inSupportDirectory: folder(forApp: appName), displayName: appName)
    }

    /// Opens the app's database, creating its folder when absent and opening
    /// the file that is already there otherwise.
    public func openDatabase(forApp appName: String) throws -> AppDatabase {
        try AppDatabase(url: databaseURL(forApp: appName))
    }

    /// The file name of the shared preferences under a scratch home.
    public static let sharedPreferencesFileName = "ApplicationSuiteSharedPreferences.plist"

    /// The preferences file that holds the suite's shared preferences under a
    /// scratch home: `<area>/Library/Preferences/ApplicationSuiteSharedPreferences.plist`.
    ///
    /// Never `<group id>.plist`: cfprefsd takes a defaults suite named by a
    /// path whose file is `<group id>.plist` for the group's own suite, and a
    /// process entitled to the group then reads and writes the real group
    /// container's file, whatever folder the path names (seen with the
    /// sample suite on 2026-12-14).
    public var sharedPreferencesFileURL: URL {
        url.appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Preferences", isDirectory: true)
            .appendingPathComponent(Self.sharedPreferencesFileName, isDirectory: false)
    }

    /// The preferences file that holds the per-app settings of the app named
    /// `appName`, inside its own folder: `<area>/<App>/Preferences.plist`.
    public func perAppPreferencesFileURL(forApp appName: String) -> URL {
        folder(forApp: appName).appendingPathComponent("Preferences.plist", isDirectory: false)
    }
}
