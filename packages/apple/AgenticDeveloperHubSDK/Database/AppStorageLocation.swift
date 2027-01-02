#if canImport(AgenticDeveloperHubSDKCore)
import AgenticDeveloperHubSDKCore
#endif
import Foundation

/// Where an app keeps its own files, derived from its display name without
/// assuming that name is safe to put in a path.
///
/// A display name is chosen for menu bars, not filesystems: "Coffee Grinder"
/// has a space in it, and `~/.coffee grinder/` is the hostile default that
/// `ProjectDatabase.defaultPath` already argued against in prose while
/// producing it in code. The token is the name reduced to what a path can hold.
public enum AppStorageLocation {

    /// The fallback when a bundle carries no usable name — also what a test
    /// harness with no `CFBundleName` gets.
    public static let fallbackToken = "AgenticDeveloperHubSDK"

    /// `"Coffee Grinder"` -> `"CoffeeGrinder"`. Everything that is not a letter
    /// or a digit is dropped rather than substituted: a separator would only
    /// move the problem (`.coffee-grinder` vs `.coffee_grinder` is a coin toss
    /// that later has to be guessed correctly to find the file again).
    public static func token(for displayName: String) -> String {
        let stripped = displayName.unicodeScalars
            .filter { CharacterSet.alphanumerics.contains($0) }
            .reduce(into: "") { $0.unicodeScalars.append($1) }
        return stripped.isEmpty ? fallbackToken : stripped
    }

    /// The running app's display name, spaces and all — `CFBundleName`, or
    /// `fallbackToken` when the bundle has none.
    ///
    /// Absent and empty are the same answer here. A missing key and a key set
    /// to `""` both mean "this bundle did not say", and every consumer of this
    /// property either interpolates it into a sentence the user reads or
    /// appends it to a path — a `""` produces a sentence with a hole in it and
    /// a path component that silently collapses onto its parent
    /// (`Application Support/Plugins` instead of the app's own subdirectory).
    /// Neither failure announces itself, so the emptiness is resolved once,
    /// here, rather than at each call site that would have to remember.
    public static var displayName: String {
        let name = RunningAppBundle.current.object(forInfoDictionaryKey: "CFBundleName") as? String ?? ""
        return name.isEmpty ? fallbackToken : name
    }

    /// The running app's token, from `CFBundleName`.
    public static var token: String {
        token(for: displayName)
    }

    /// `~/.<token lowercased>` — the one directory all of this app's stores
    /// share. Each store picks its own filename inside it; they must not share
    /// a *file* (see `MarkdownStore.defaultPath`).
    ///
    /// The token is case-folded because a directory is matched by name and a
    /// display name's capitalization is cosmetic: renaming "Coffee grinder" to
    /// "Coffee Grinder" must not strand the store. For the same reason no
    /// store names its *file* after the token — `Markdown.db`, `Projects.db` —
    /// so there is no second spelling of the app name that could fold
    /// differently from this one.
    public static func directory(inHome home: URL, token: String = AppStorageLocation.token) -> URL {
        home.appendingPathComponent(".\(token.lowercased())")
    }

    // MARK: - The app's support folder and its one database

    /// The launch-environment variable naming the scratch home a test run
    /// gives an app (`dev.py relaunch --home`, the UI tests). Everything the
    /// app keeps on disk moves under it, the support folder included.
    public static let testHomeVariable = ApplicationSuiteDataRule.testHomeVariable

    /// Whether this process runs under a test home (`APP_TEST_HOME` set to
    /// something). A copy run so must never write the owner's defaults,
    /// recent items or global hotkeys: every such write asks this first.
    public static func isTestHome(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        !(environment[testHomeVariable] ?? "").isEmpty
    }

    /// The signed-in user's home, the default of this type's own home
    /// parameters (``home(environment:default:)`` and
    /// ``supportDirectory(environment:home:displayName:)``). Other stores
    /// pick their own defaults. `homeDirectoryForCurrentUser` is macOS only; iOS has no user home
    /// outside the app's container, which `NSHomeDirectory()` names.
    public static var currentUserHome: URL {
        ApplicationSuiteDataRule.currentUserHome
    }

    /// The home the app's storage hangs off: `APP_TEST_HOME` when it is set
    /// to something, otherwise `home`. An empty value counts as unset, the
    /// same rule every reader of the variable applies.
    public static func home(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        default home: URL = AppStorageLocation.currentUserHome
    ) -> URL {
        testHome(environment: environment) ?? home
    }

    /// The scratch home `APP_TEST_HOME` names, or `nil` in a run with none.
    /// An empty value counts as unset. For a store that must pick a different
    /// backing altogether in a scratch run, not just a different folder (the
    /// window state, which otherwise lives in the app's real defaults domain).
    public static func testHome(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL? {
        ApplicationSuiteDataRule.testHome(environment: environment)
    }

    /// `"Coffee Grinder"` -> `"Coffee Grinder"`, `"A/B"` -> `"A-B"`: the
    /// display name as a single path component. Unlike ``token(for:)`` it
    /// keeps the spaces and the capitals: the support folder is the Finder's
    /// to show, where the name should read as the app's name. Only what a
    /// path cannot hold as one component (`/`, and `:`, which the Finder
    /// shows as `/`) is replaced.
    public static func folderName(for displayName: String) -> String {
        let name = displayName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty || name == "." || name == ".." ? fallbackToken : name
    }

    /// `<home>/Library/Application Support/<display name>/`: the folder that
    /// holds the app's one database (``databaseURL(inSupportDirectory:displayName:)``)
    /// and every other file the app keeps — the Coding Partner's files, the
    /// Safari extension library, the Chromium profile, the project caches.
    ///
    /// The macOS convention for an app's own data, rather than the dotfolder
    /// ``directory(inHome:token:)`` names: one file per app is not a registry
    /// the command line has to type its way to. Pass the test home as `home`
    /// to get a scratch run's folder (``supportDirectory(environment:home:displayName:)``
    /// does that from the environment).
    ///
    /// **An app of an application suite** keeps the same folder in the suite's
    /// data area instead: `<home>/Library/Group Containers/<group id>/<display name>/`,
    /// when `suiteAppGroup` names the suite's App Group (by default the running
    /// bundle's ``suiteAppGroupInfoKey``). One rule for every store, so no store
    /// of a suite app can stay behind in `Application Support`.
    public static func supportDirectory(
        inHome home: URL,
        displayName: String = AppStorageLocation.displayName,
        suiteAppGroup: String? = AppStorageLocation.suiteAppGroupIdentifier
    ) -> URL {
        if let suiteAppGroup {
            return suiteDataArea(inHome: home, appGroup: suiteAppGroup)
                .appendingPathComponent(folderName(for: displayName), isDirectory: true)
        }
        return home.appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent(folderName(for: displayName), isDirectory: true)
    }

    // MARK: - An application suite's data area

    /// The Info.plist key naming the App Group of the application suite the
    /// bundle belongs to (`ApplicationSuiteDataRule.appGroupInfoKey`).
    /// Present: the app's folder is in the suite's data area. Absent or empty:
    /// a standalone app, whose folder is in `Application Support`.
    public static let suiteAppGroupInfoKey = ApplicationSuiteDataRule.appGroupInfoKey

    /// The running bundle's suite App Group, or nil.
    public static var suiteAppGroupIdentifier: String? {
        ApplicationSuiteDataRule.mainBundleAppGroup
    }

    /// The suite App Group an Info.plist names, or nil when it names none.
    public static func suiteAppGroupIdentifier(infoDictionary: [String: Any]) -> String? {
        ApplicationSuiteDataRule.appGroup(infoDictionary: infoDictionary)
    }

    /// `<home>/Library/Group Containers/<group id>/`: the suite's data area
    /// (`ApplicationSuiteDataArea` builds the same path).
    public static func suiteDataArea(inHome home: URL, appGroup: String) -> URL {
        ApplicationSuiteDataRule.dataArea(inHome: home, appGroup: appGroup)
    }

    /// ``supportDirectory(inHome:displayName:)`` under ``home(environment:default:)``:
    /// `<APP_TEST_HOME>/Library/Application Support/<name>/` in a scratch
    /// run, the real one otherwise.
    public static func supportDirectory(
        environment: [String: String],
        home: URL = AppStorageLocation.currentUserHome,
        displayName: String = AppStorageLocation.displayName
    ) -> URL {
        supportDirectory(inHome: Self.home(environment: environment, default: home), displayName: displayName)
    }

    /// The running app's support folder, following `APP_TEST_HOME`.
    public static var supportDirectory: URL {
        supportDirectory(environment: ProcessInfo.processInfo.environment)
    }

    /// `<support folder>/<display name>.db`: the one SQLite file every store
    /// of the app keeps its tables in (`AppDatabase` opens it). Named after
    /// the app, so a file found on its own says whose it is.
    public static func databaseURL(
        inSupportDirectory directory: URL, displayName: String = AppStorageLocation.displayName
    ) -> URL {
        directory.appendingPathComponent(folderName(for: displayName) + ".db", isDirectory: false)
    }

    /// The running app's database, following `APP_TEST_HOME`.
    public static var databaseURL: URL {
        databaseURL(inSupportDirectory: supportDirectory)
    }
}

#if !canImport(AgenticDeveloperHubSDKCore)

// Core is not built for iOS, and this file is: `AppDatabase` and the iOS
// Markdown store use it. These two stand in for the Core types of the same
// names and hold only what this file asks of them. A change to the rule in
// Core's `ApplicationSuiteDataRule` is made here too.

/// Core's `RunningAppBundle` without its test-runner override.
private enum RunningAppBundle {
    static var current: Bundle { .main }
}

/// The part of Core's `ApplicationSuiteDataRule` this file uses.
private enum ApplicationSuiteDataRule {
    static let appGroupInfoKey = "ApplicationSuiteAppGroupIdentifier"
    static let testHomeVariable = "APP_TEST_HOME"

    static func appGroup(infoDictionary: [String: Any]) -> String? {
        let group = (infoDictionary[appGroupInfoKey] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return group.isEmpty ? nil : group
    }

    static var mainBundleAppGroup: String? {
        appGroup(infoDictionary: RunningAppBundle.current.infoDictionary ?? [:])
    }

    static func testHome(environment: [String: String]) -> URL? {
        guard let path = environment[testHomeVariable], !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    static var currentUserHome: URL {
        URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    }

    static func dataArea(inHome home: URL, appGroup: String) -> URL {
        home.appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Group Containers", isDirectory: true)
            .appendingPathComponent(appGroup, isDirectory: true)
    }
}

#endif
