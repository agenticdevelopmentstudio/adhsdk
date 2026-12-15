import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKMarkdown
import Foundation
import os

/// An app's data: one SQLite file, `<CFBundleName>.db`, in its support folder
/// (`<home>/Library/Application Support/<CFBundleName>/`, the scratch home's
/// under `APP_TEST_HOME`), in every build.
///
/// Every store an app opens keeps its tables in that one file
/// (`AppDatabase`): the project registry and the window state (one
/// `ProjectDatabase`), the notes, the notations, the browser history,
/// downloads and hidden items, and the Coding Partner's attention items. The GRDB stores
/// share the database's pool; the raw-sqlite ones open their own connection
/// to the same path. Each store's schema history is its own, so none reads
/// another's version, and a store's tables are made only when the app first
/// opens it: an app that never asks for the partner store has no partner
/// tables. The app's other files — the Partner's folder, the Safari extension
/// library, the project caches and the user's grammars — sit beside the file
/// in the same folder.
///
/// Every app of the suite opens its data through this one type, so the rule
/// for where each store lives is written once (`dry`).
public struct AppDataStores: Sendable, Loggable {
    public static nonisolated let logger = makeLogger()

    /// The one file every store runs over.
    public let database: AppDatabase

    /// The folder holding the file and the app's other files.
    public var supportDirectory: URL { database.directory }

    public init(database: AppDatabase) {
        self.database = database
    }

    /// Opens (creating if needed) `<CFBundleName>.db` in `home`'s support
    /// folder. Throws when the folder cannot be made or the file will not
    /// open, which fails the app's launch.
    ///
    /// For an app of a suite whose folder is in the signed-in user's real
    /// group container, the system is asked for that container first
    /// (`ApplicationSuiteDataRule.realDataArea`), which makes it for this app
    /// and lets it write there; a folder made there by path alone is refused
    /// on a fresh Mac (`NSCocoaErrorDomain` 513). A scratch home is never asked.
    public static func open(
        home: URL,
        suiteAppGroup: String? = AppStorageLocation.suiteAppGroupIdentifier,
        realHome: URL = ApplicationSuiteDataArea.realUserHome,
        containerResolver: ApplicationSuiteDataRule.ContainerResolver = ApplicationSuiteDataRule.systemContainerResolver
    ) throws -> AppDataStores {
        if let suiteAppGroup,
           home.standardizedFileURL.path == realHome.standardizedFileURL.path {
            _ = try ApplicationSuiteDataRule.realDataArea(appGroup: suiteAppGroup, resolver: containerResolver)
        }
        let support = AppStorageLocation.supportDirectory(inHome: home, suiteAppGroup: suiteAppGroup)
        let url = AppStorageLocation.databaseURL(inSupportDirectory: support)
        // Every app opens its stores once at launch, so this is where the
        // restore lists of deleted scratch homes are swept out of the
        // preferences, before any window kind reads its own.
        let swept = StandaloneWindowRows.removeRestoreListsOfMissingHomes()
        if !swept.isEmpty {
            logger.info("Removed \(swept.count) restore lists of scratch homes that no longer exist")
        }
        return AppDataStores(database: try AppDatabase(url: url))
    }

    /// The window state — layouts, panes, tabs, browser jars and project
    /// settings — with `.windowState`'s upgrades, so migration 5's data step
    /// (the jars) runs on it. It is also the project registry
    /// (`projects(windowState:)`).
    public func windowState() throws -> ProjectDatabase {
        try ProjectDatabase(database: database, upgrades: .windowState)
    }

    /// Which projects exist: `windowState` itself, which then needs no mirror
    /// (`ProjectsCoordinator`).
    public func projects(windowState: ProjectDatabase) -> any ProjectRegistry {
        windowState
    }

    /// One markdown note per branch.
    public func notations() throws -> any NotationsStoring {
        try NotationsStore(database: database)
    }

    /// The pages browser panes have shown.
    public func browserHistory() throws -> any BrowserHistoryStoring {
        try BrowserHistoryStore(database: database.pool)
    }

    /// The downloads browser panes have made: the history the Downloads
    /// window lists. Its table is made the first time an app asks for it,
    /// so an app that keeps no download history (the Kitchen) never has one.
    public func browserDownloads() throws -> any BrowserDownloadsStoring {
        try BrowserDownloadsStore(database: database.pool)
    }

    /// The notes. The tenancy is empty, stated rather than defaulted: no adh
    /// account is behind an app's own notes, and every row belongs to whoever
    /// is logged into this Mac.
    public func notes() throws -> MarkdownNoteStorage {
        let store = try MarkdownStore(database: database.pool, customerID: "", ecosystemID: "")
        return MarkdownNoteStorage(store: store)
    }

    /// The Coding Partner's jobs and attention items.
    public func partnerStore() throws -> PartnerStore {
        try PartnerStore(database: database)
    }

    /// The Partner's folder, `partner` beside the file; its skills stay in
    /// `home`'s `.claude/skills`, where Claude Code reads them.
    public func partnerPaths(home: URL) -> PartnerPaths {
        PartnerPaths(supportDirectory: supportDirectory, home: home)
    }

    /// The user's own TextMate grammars.
    public var grammarsDirectory: URL {
        supportDirectory.appendingPathComponent("Grammars", isDirectory: true)
    }

    /// Points the Safari panes' extensions at the catalog in the support
    /// folder and the agent's hidden items at this file. `current` is set
    /// before `WebBrowserWindowsFeature` starts, and is never left nil, so the
    /// feature never opens a file of its own: a nil `current` is what sends it
    /// to its default `BrowserHiddenItems.db`. The store opens off the main
    /// actor and every call waits for it (`OpeningBrowserHiddenItemsStore`).
    /// A hidden-items store that will not open is logged and stands in as a
    /// store whose every call throws that error, so reads fail closed and a
    /// launch does not fail.
    @MainActor
    public func installBrowserSupport(home: URL) {
        SafariExtensionSupport.homeDirectory = home
        SafariExtensionSupport.catalog = LocalSafariExtensionCatalog(
            root: LocalSafariExtensionCatalog.root(inSupportDirectory: supportDirectory))
        SafariExtensionSupport.stagingRoot = nil
        let logger = Self.logger
        BrowserHiddenItemsStore.current = OpeningBrowserHiddenItemsStore { [pool = database.pool] in
            do {
                return try BrowserHiddenItemsStore.open(database: pool)
            } catch {
                logger.error("browser hidden items unavailable: \(error.localizedDescription, privacy: .public)")
                throw error
            }
        }
    }
}
