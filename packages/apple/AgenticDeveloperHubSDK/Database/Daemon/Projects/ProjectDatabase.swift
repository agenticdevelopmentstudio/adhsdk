#if canImport(AgenticDeveloperHubSDKCore)

import Foundation
import SQLite3
import AgenticDeveloperHubSDKCore

public enum ProjectDatabaseError: Error {
    case openFailed(String)
    case prepareFailed(String)
    case executionFailed(String)
    case invalidSchema(String)
    /// A registry call was handed a row that is not a project. The registry
    /// holds `project` rows only; every other kind is window state, written
    /// through the `*Row` methods.
    case notAProject(GitRepo.Kind)
}

/// The app's one database.
///
/// Every project fact lives here — which git repositories exist, what the user
/// calls them, their per-project settings, and the window layout each one opens
/// with — keyed by `git_repo.id`. There is no per-project file: a project is a
/// row and the rows that reference it, which is what lets a repository move on
/// disk without losing anything (`optimize-for-change`).
///
/// One connection and one migration chain, with its ledger in
/// `projects_schema_migrations`, so the file may be its own `Projects.db` or
/// an app's one database (`AppDatabase`, `init(database:upgrades:)`) that
/// other stores keep their tables in too.
///
/// It is also the local `ProjectRegistry` (`ProjectDatabase+Registry`): the
/// `project` rows, which adhd keeps in its own copy of this file while each
/// app keeps its window state — layout, panes, standalone-window rows and
/// browser jars — in its own. The layout tables exist in adhd's copy because
/// it is the same schema, and stay empty there.
///
/// `@unchecked Sendable` because the registry is called from any task. The
/// connection is `FULLMUTEX`, so every single statement is safe from any
/// thread; what is not is a transaction, which another thread's statement
/// would otherwise land inside. `lock` is held around every transaction and
/// every registry call, which are the only writes made off the main actor.
public final class ProjectDatabase: @unchecked Sendable {

    /// The raw connection, for the extensions above this tier that keep their
    /// own tables in this file (layout, browser jars). Not API for anyone else.
    @_spi(ProjectDatabaseStorage)
    public private(set) var database: OpaquePointer?

    /// Held around every transaction and every registry call. Recursive, so a
    /// locked method may call another.
    @_spi(ProjectDatabaseStorage)
    public let lock = NSRecursiveLock()

    /// The live `changes` streams, keyed so each one can remove itself when
    /// its reader goes away. Guarded by `observerLock`, never by `lock`: a
    /// change is announced after the write's lock is released.
    let observerLock = NSLock()
    var observers: [UUID: AsyncStream<ProjectRegistryChange>.Continuation] = [:]

    public let databasePath: String

    /// The data steps of migrations whose upgrade needs types above this
    /// tier, supplied by the tier that has them.
    private let upgrades: Upgrades

    /// Whether the file is this store's own `Projects.db` rather than an
    /// app's shared database. Only then is each version mirrored into the
    /// legacy `schema_migrations`, which older builds read (`SchemaHistory`).
    private let ownsFile: Bool

    public static let currentSchemaVersion = 7

    /// This store's migration ledger, its own table so the file can be an
    /// app's one database shared with other stores. A legacy `Projects.db`
    /// (its `schema_migrations` beside `git_repo`) is carried over on the
    /// first open; see `SchemaHistory`.
    public static let schemaHistory = SchemaHistory(
        table: "projects_schema_migrations", ownedTables: ["git_repo"])

    /// Migration steps that rewrite data this tier cannot read.
    ///
    /// The schema half of every migration is here; a step that has to know
    /// what a browser pane is lives with the browser pane, and the app that
    /// owns window state passes it in (`dependency-injection`). A database
    /// opened without a step skips that data rewrite and still gets the
    /// schema: right for a file that has no window state (adhd's registry, a
    /// fresh file, a test), wrong for the app's own `Projects.db`.
    public struct Upgrades: Sendable {
        /// Migration 5's data half: every browser pane already in a saved
        /// layout keeps the shared storage jar, so an upgrade signs no one
        /// out. The macOS tier's `ProjectDatabase.Upgrades.windowState`.
        public var browserJars: (@Sendable (ProjectDatabase) throws -> Void)?

        public init(browserJars: (@Sendable (ProjectDatabase) throws -> Void)? = nil) {
            self.browserJars = browserJars
        }

        /// No data steps: the schema alone.
        public static let none = Upgrades()
    }

    /// `~/.<token>/Projects.db` — e.g. `~/.coffeegrinder/Projects.db`.
    ///
    /// A dotfolder in the home directory rather than Application Support: this
    /// is the same registry the command line tools read, and asking someone to
    /// type a path with two spaces in it is a hostile default.
    ///
    /// The directory carries the app's identity; the file says what is in it,
    /// exactly as `MarkdownStore.defaultPath` names `Markdown.db` in the same
    /// folder. Naming the file after the token too was a second spelling of
    /// the app name that folded differently from the first: the directory is
    /// lowercased and the filename was not, so changing the display name's
    /// capitalization alone — "Coffee grinder" to "Coffee Grinder" — resolved
    /// to the same directory and a *different* file, which `openDatabase`
    /// would then create empty beside the real one and migrate from scratch.
    /// - Parameter home: The home directory to hang it off. Defaults to the
    ///   user's; a test passes a temporary one so a run cannot edit the
    ///   developer's own registry (`homeDirectoryForCurrentUser` ignores
    ///   `$HOME`, so there is no ambient way to redirect this).
    /// - Parameter token: The storage token naming the directory. Defaults to
    ///   the running app's; present for the same reason `MarkdownStore` has
    ///   it, so the two stores that must land in one directory can be told to
    ///   use one and cannot drift apart in a test that overrides only one.
    public static func defaultPath(
        inHome home: URL = FileManager.default.homeDirectoryForCurrentUser,
        token: String = AppStorageLocation.token
    ) -> String {
        AppStorageLocation.directory(inHome: home, token: token)
            .appendingPathComponent("Projects.db")
            .path
    }

    /// - Parameter upgrades: The data steps of migrations this tier cannot
    ///   run itself. The app's own window-state file passes
    ///   `.windowState` (macOS tier).
    public convenience init(path: String, upgrades: Upgrades = .none) throws {
        try self.init(path: path, upgrades: upgrades, ownsFile: true)
    }

    /// Opens the store as tables in the app's one database, on a connection
    /// of its own to that file. The store migrates only its own tables, with
    /// its history in `projects_schema_migrations`.
    public convenience init(database: AppDatabase, upgrades: Upgrades = .none) throws {
        try self.init(path: database.path, upgrades: upgrades, ownsFile: false)
    }

    private init(path: String, upgrades: Upgrades, ownsFile: Bool) throws {
        self.databasePath = path
        self.upgrades = upgrades
        self.ownsFile = ownsFile
        let directory = (path as NSString).deletingLastPathComponent
        if !directory.isEmpty {
            try FileManager.default.createDirectory(
                atPath: directory, withIntermediateDirectories: true)
        }
        try openDatabase()
        try runMigrations()
    }

    /// The folder the file is in: the app's support folder when the file is
    /// the app's one database, the dotfolder beside the other stores' files
    /// when it is a `Projects.db` of its own. Files the projects keep beside
    /// their data (`ProjectWorkspace`'s caches) go here.
    public var supportDirectory: URL {
        URL(fileURLWithPath: databasePath).deletingLastPathComponent()
    }

    deinit {
        if let database { sqlite3_close(database) }
    }

    private func openDatabase() throws {
        let result = sqlite3_open_v2(
            databasePath, &database,
            SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX,
            nil
        )
        guard result == SQLITE_OK else {
            throw ProjectDatabaseError.openFailed(lastErrorMessage)
        }
        // WAL allows one writer at a time, and more than one process can have
        // this file open — two copies of a Debug app, or an app and a command
        // line tool, or another store on the app's one database. Without a
        // busy timeout the loser of a race gets `SQLITE_BUSY` immediately,
        // which surfaces as a lost save rather than a wait. Set before any
        // pragma: switching to WAL takes a lock too, and a store opening while
        // another holds the file would otherwise fail its init outright.
        sqlite3_busy_timeout(database, 5_000)
        try execute("PRAGMA journal_mode=WAL")
        try execute("PRAGMA foreign_keys=ON")
    }

    /// Flushes the WAL into the main file so a file-level copy captures every
    /// committed write.
    public func checkpoint() throws {
        try execute("PRAGMA wal_checkpoint(TRUNCATE)")
    }

    // MARK: - Migrations

    /// One transaction around the whole chain, the same way `saveTabs` wraps
    /// its own rewrite. SQLite's DDL is transactional, so this costs nothing
    /// and closes the window every migration here used to leave open: each
    /// one is a schema statement followed by the `INSERT` that records it,
    /// and a crash, a kill or a power loss between the two left the schema
    /// changed with `MAX(version)` still behind it. The next launch re-ran
    /// the schema statement, `ALTER TABLE ... ADD COLUMN` failed with
    /// `duplicate column name`, and `init(path:)` threw — on that launch and
    /// on every one after it, with every project, tab and pane state in the
    /// file unreachable. Rolled back, the file is exactly where it started
    /// and the next launch migrates it cleanly.
    ///
    /// Foreign keys are off for the length of the chain, because migration 6
    /// rebuilds `git_repo` and SQLite's own procedure for that requires it:
    /// with them on, `DROP TABLE git_repo` deletes every settings, tab and
    /// layout row by cascade. The pragma is a no-op inside a transaction, so
    /// it brackets the transaction rather than living in the migration, and
    /// `PRAGMA foreign_key_check` before the commit is what proves nothing was
    /// left dangling.
    private func runMigrations() throws {
        try execute("PRAGMA foreign_keys=OFF")
        defer { _ = try? execute("PRAGMA foreign_keys=ON") }
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            try prepareHistory()
            if try schemaVersion() < 1 {
                try migration001_createSchema()
            }
            if try schemaVersion() < 2 {
                try migration002_dropMissingSince()
            }
            if try schemaVersion() < 3 {
                try migration003_paneSizesAndState()
            }
            if try schemaVersion() < 4 {
                try migration004_tabWorkingDirectory()
            }
            if try schemaVersion() < 5 {
                try migration005_browserJars()
            }
            if try schemaVersion() < 6 {
                try migration006_repoKind()
            }
            if try schemaVersion() < 7 {
                try migration007_edgesFollowGlobal()
            }
            try checkForeignKeys()
            try execute("COMMIT")
        } catch {
            _ = try? execute("ROLLBACK")
            throw error
        }
    }

    /// Whether `table` already has a column called `column`.
    ///
    /// What makes a migration that adds a column safe to re-run. The
    /// transaction above stops this state from being *created* from here on,
    /// but a database already left mid-migration by an older build is still
    /// on disk, and nothing else would ever open it again (`idempotency`).
    @_spi(ProjectDatabaseStorage)
    public func columnExists(_ column: String, in table: String) throws -> Bool {
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        let sql = "SELECT COUNT(*) FROM pragma_table_info(?) WHERE name = ?"
        guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw ProjectDatabaseError.prepareFailed(lastErrorMessage)
        }
        bindText(stmt, 1, table)
        bindText(stmt, 2, column)
        guard try stepRow(stmt) else { return false }
        return sqlite3_column_int(stmt, 0) > 0
    }

    @_spi(ProjectDatabaseStorage)
    public func schemaVersion() throws -> Int {
        try ledger(as: ProjectDatabaseError.prepareFailed) { try Self.schemaHistory.version(on: database) }
    }

    private func prepareHistory() throws {
        try ledger(as: ProjectDatabaseError.executionFailed) {
            try Self.schemaHistory.prepare(on: database, mirroringLegacy: ownsFile)
        }
    }

    private func recordVersion(_ version: Int) throws {
        try ledger(as: ProjectDatabaseError.executionFailed) {
            try Self.schemaHistory.record(version, on: database, mirroringLegacy: ownsFile)
        }
    }

    /// Runs a ledger operation, reporting its failure as this store's error
    /// (`wrap`) with SQLite's detail, as every other statement here does,
    /// rather than as `SchemaHistoryError`.
    private func ledger<T>(as wrap: (String) -> ProjectDatabaseError, _ body: () throws -> T) throws -> T {
        do {
            return try body()
        } catch SchemaHistoryError.statementFailed(_, let detail) {
            throw wrap(detail)
        }
    }

    /// The original schema, left exactly as it shipped. Migrations are
    /// append-only — a fresh database runs this and then every later one, so
    /// this stays the description of v1 rather than of the current shape.
    ///
    /// `IF NOT EXISTS` throughout for the same reason the later migrations
    /// check before they alter: a database an older, un-transacted build left
    /// part-way through this chain is still on disk, and a bare `CREATE TABLE`
    /// over a table that is already there fails and takes the whole file with
    /// it (`idempotency`). The statements are otherwise as they shipped.
    private func migration001_createSchema() throws {
        try execute("""
            CREATE TABLE IF NOT EXISTS git_repo (
                id TEXT PRIMARY KEY,
                path TEXT NOT NULL UNIQUE,
                name TEXT NOT NULL,
                remote TEXT,
                first_seen REAL NOT NULL,
                last_seen REAL NOT NULL,
                last_opened REAL,
                missing_since REAL
            )
        """)
        try execute("CREATE INDEX IF NOT EXISTS idx_git_repo_name ON git_repo(name)")

        try execute("""
            CREATE TABLE IF NOT EXISTS project_setting (
                repo_id TEXT NOT NULL REFERENCES git_repo(id) ON DELETE CASCADE,
                key TEXT NOT NULL,
                value TEXT NOT NULL,
                PRIMARY KEY (repo_id, key)
            )
        """)

        try execute("""
            CREATE TABLE IF NOT EXISTS layout_nodes (
                id TEXT PRIMARY KEY,
                repo_id TEXT NOT NULL REFERENCES git_repo(id) ON DELETE CASCADE,
                parent_id TEXT REFERENCES layout_nodes(id) ON DELETE CASCADE,
                position INTEGER NOT NULL,
                kind TEXT NOT NULL CHECK(kind IN ('split','leaf')),
                orientation TEXT,
                content_type TEXT,
                pane_label TEXT
            )
        """)
        try execute("CREATE INDEX IF NOT EXISTS idx_layout_nodes_parent ON layout_nodes(parent_id)")
        try execute("CREATE INDEX IF NOT EXISTS idx_layout_nodes_repo ON layout_nodes(repo_id)")

        try execute("""
            CREATE TABLE IF NOT EXISTS project_tabs (
                id TEXT PRIMARY KEY,
                repo_id TEXT NOT NULL REFERENCES git_repo(id) ON DELETE CASCADE,
                position INTEGER NOT NULL,
                title TEXT NOT NULL,
                edge TEXT NOT NULL DEFAULT 'top',
                group_id TEXT,
                root_node_id TEXT REFERENCES layout_nodes(id),
                focused_node_id TEXT REFERENCES layout_nodes(id)
            )
        """)
        try execute("CREATE INDEX IF NOT EXISTS idx_project_tabs_repo ON project_tabs(repo_id, position)")

        try execute("""
            CREATE TABLE IF NOT EXISTS project_state (
                repo_id TEXT PRIMARY KEY REFERENCES git_repo(id) ON DELETE CASCADE,
                active_tab_id TEXT REFERENCES project_tabs(id),
                enabled_edges TEXT NOT NULL DEFAULT 'top'
            )
        """)

        try execute("""
            CREATE TABLE IF NOT EXISTS project_directories (
                repo_id TEXT NOT NULL REFERENCES git_repo(id) ON DELETE CASCADE,
                position INTEGER NOT NULL,
                path TEXT NOT NULL,
                PRIMARY KEY (repo_id, position)
            )
        """)

        try recordVersion(1)
    }

    /// Drops `missing_since`.
    ///
    /// v1 kept a repository the scan could not find, on the theory that an
    /// unmounted volume must not cost a project its settings. In practice a
    /// registry built from a whole home directory fills with rows that cannot
    /// be opened and that no scan ever clears. The scan now deletes what it
    /// does not find (`ProjectReconciler.plan`), so nothing writes the column.
    ///
    /// Deliberately does not delete the rows that were marked missing: the
    /// scan that runs moments later is the thing qualified to judge them, and
    /// it keeps — id, settings and layout intact — the ones that turn out to
    /// be on disk after all.
    ///
    /// The drop is conditional for the same reason migration 4's add is: a
    /// database an older, un-transacted build left between these two
    /// statements has the column already gone and no version row to say so,
    /// and the bare `ALTER` there fails with `no such column` on that launch
    /// and every one after it (`idempotency`).
    private func migration002_dropMissingSince() throws {
        if try columnExists("missing_since", in: "git_repo") {
            try execute("ALTER TABLE git_repo DROP COLUMN missing_since")
        }
        try recordVersion(2)
    }

    /// The two things a reopened window used to forget: how big each pane was,
    /// and everything a pane knew about itself.
    ///
    /// `thickness_fraction` is nullable because a node nobody has sized is a
    /// real state, distinct from one sized at zero — the descriptor's preferred
    /// fraction is what fills in for it.
    ///
    /// `pane_state` is a bag rather than a column per feature, for the same
    /// reason `project_setting` is: a pane that gains a remembered detail
    /// (a scroll position, a sort order) should not cost a schema migration.
    /// `node_id` is not a foreign key into `layout_nodes` — `saveTabs` deletes
    /// and rewrites that whole table on every layout change, which would
    /// cascade the state away seconds after it was written. `saveTabs` prunes
    /// by node id instead, so state outlives the rewrite but not the pane.
    ///
    /// Both statements are conditional, and this migration is the one that
    /// most needs it: it shipped in an un-transacted build, so it is the one
    /// likeliest to be half-applied on a database already on disk. Re-running
    /// the bare `ALTER` there fails with `duplicate column name` and takes
    /// every project, tab and pane in the file with it (`idempotency`).
    private func migration003_paneSizesAndState() throws {
        if try !columnExists("thickness_fraction", in: "layout_nodes") {
            try execute("ALTER TABLE layout_nodes ADD COLUMN thickness_fraction REAL")
        }
        try execute("""
            CREATE TABLE IF NOT EXISTS pane_state (
                repo_id TEXT NOT NULL REFERENCES git_repo(id) ON DELETE CASCADE,
                node_id TEXT NOT NULL,
                key TEXT NOT NULL,
                value TEXT NOT NULL,
                PRIMARY KEY (repo_id, node_id, key)
            )
        """)
        try recordVersion(3)
    }

    /// Version 4: every tab remembers the directory its panes run in.
    ///
    /// A later task opens one tab per git worktree, with the terminal and
    /// file browser rooted there instead of the project directory — this is
    /// only the column that remembers which directory that was. Nullable,
    /// and left null by every existing row: `nil` reads as "the project
    /// directory", not as an unset value that needs a default filled in.
    ///
    /// The column is added only if it is not already there: a database an
    /// older build left between this migration's two statements still carries
    /// it with no version row to say so, and re-running the bare `ALTER`
    /// there is what used to make the file permanently unopenable.
    private func migration004_tabWorkingDirectory() throws {
        if try !columnExists("working_directory", in: "project_tabs") {
            try execute("ALTER TABLE project_tabs ADD COLUMN working_directory TEXT")
        }
        try recordVersion(4)
    }

    /// Version 5: the browser's storage jars — which `WKWebsiteDataStore`
    /// identifier belongs to which worktree or pane.
    ///
    /// A table of its own rather than rows in `pane_state`, because a
    /// worktree jar belongs to no single pane: it is shared by every browser
    /// pane in that worktree's tabs and has to outlive any one of them. The
    /// reconciler (`BrowserJarReconciler`) is what deletes rows, by asking
    /// whether any pane still in a saved layout resolves to them.
    ///
    /// `repo_id` is deliberately not a foreign key into `git_repo`: a
    /// cascade would drop the row while the WebKit store it names stayed on
    /// disk, and the row is the only record of whose that store was. The
    /// reconciler removes a jar no live pane resolves to, repo or no repo.
    /// `pane_node_id` is not a foreign key into `layout_nodes` for the reason
    /// `pane_state.node_id` is not: `saveTabs` rewrites that whole table.
    ///
    /// The two partial unique indexes are the find-or-insert's guarantee:
    /// one worktree jar per repository and worktree path, one pane jar per
    /// pane node, so two writers racing to create the same jar collide in
    /// SQLite instead of each walking away with its own.
    ///
    /// `IF NOT EXISTS` throughout, in the style of the migrations above: a
    /// database left between these statements and the version row recording
    /// them re-runs them on the next launch, and must not fail
    /// (`idempotency`).
    ///
    /// Browser panes already in the file keep the shared store
    /// (`Upgrades.browserJars`, run when the opener supplies it), so an
    /// upgrade signs no one out; panes made afterwards get the setting's
    /// default, a jar of their own.
    private func migration005_browserJars() throws {
        try execute("""
            CREATE TABLE IF NOT EXISTS browser_jars (
                id TEXT PRIMARY KEY,
                kind TEXT NOT NULL CHECK(kind IN ('worktree','pane')),
                repo_id TEXT NOT NULL,
                worktree_path TEXT NOT NULL,
                pane_node_id TEXT,
                label TEXT NOT NULL DEFAULT '',
                created_at REAL NOT NULL
            )
        """)
        try execute("""
            CREATE UNIQUE INDEX IF NOT EXISTS idx_browser_jars_worktree
            ON browser_jars(kind, repo_id, worktree_path) WHERE kind = 'worktree'
        """)
        try execute("""
            CREATE UNIQUE INDEX IF NOT EXISTS idx_browser_jars_pane
            ON browser_jars(pane_node_id) WHERE pane_node_id IS NOT NULL
        """)
        try upgrades.browserJars?(self)
        try recordVersion(5)
    }

    /// Version 6: a row's kind, `project` or `fileBrowser`
    /// (`GitRepo.Kind`), so a File Browser window's workspace can live in the
    /// same table as the projects without being one.
    ///
    /// A rebuild rather than `ADD COLUMN`, because `path` was `UNIQUE` on its
    /// own and a folder that is both a scanned project and open in a File
    /// Browser window needs two rows; the constraint becomes
    /// `UNIQUE(path, kind)`. This is SQLite's documented procedure: a new
    /// table, the rows copied across, the old one dropped and the new one
    /// renamed into its place, with foreign keys off (`runMigrations()`), so
    /// the child tables' `REFERENCES git_repo(id)` resolve to the new table by
    /// name. Every existing row is a project.
    ///
    /// Skipped when the column is already there, for the same reason the
    /// other migrations check before they alter (`idempotency`).
    private func migration006_repoKind() throws {
        if try !columnExists("kind", in: "git_repo") {
            try execute("DROP TABLE IF EXISTS git_repo_v6")
            try execute("""
                CREATE TABLE git_repo_v6 (
                    id TEXT PRIMARY KEY,
                    path TEXT NOT NULL,
                    name TEXT NOT NULL,
                    remote TEXT,
                    first_seen REAL NOT NULL,
                    last_seen REAL NOT NULL,
                    last_opened REAL,
                    kind TEXT NOT NULL DEFAULT 'project',
                    UNIQUE(path, kind)
                )
            """)
            try execute("""
                INSERT INTO git_repo_v6 (id, path, name, remote, first_seen, last_seen, last_opened, kind)
                SELECT id, path, name, remote, first_seen, last_seen, last_opened, 'project' FROM git_repo
            """)
            try execute("DROP TABLE git_repo")
            try execute("ALTER TABLE git_repo_v6 RENAME TO git_repo")
            try execute("CREATE INDEX IF NOT EXISTS idx_git_repo_name ON git_repo(name)")
        }
        try recordVersion(6)
    }

    /// Every project saved before the global tab position existed follows it.
    /// The old code wrote `enabled_edges` on every save, `'top'` unless the
    /// user chose otherwise, so a stored `'top'` is the old default rather
    /// than a choice, yet it read as one and no such window followed View ▸
    /// Tab Position. It becomes `''`, "no choice". A user who did choose top
    /// alone sees no change, as the global position starts at top. The
    /// `UPDATE` is safe to re-run (`idempotency`).
    private func migration007_edgesFollowGlobal() throws {
        try execute("UPDATE project_state SET enabled_edges = '' WHERE enabled_edges = 'top'")
        try recordVersion(7)
    }

    /// Every table this store's migrations create, after the last one. The
    /// foreign key check runs over these alone: in an app's one database the
    /// other stores' tables are theirs to keep consistent, and a dangling row
    /// in one of them must not stop the projects from opening.
    static let ownedTables = [
        "git_repo", "project_setting", "layout_nodes", "project_tabs", "project_state",
        "project_directories", "pane_state", "browser_jars"
    ]

    /// Fails the migration when any row of this store's tables points at a
    /// parent that is not there — what a rebuild done wrong would leave
    /// behind.
    private func checkForeignKeys() throws {
        for table in Self.ownedTables {
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            guard sqlite3_prepare_v2(database, "PRAGMA foreign_key_check(\(table))", -1, &stmt, nil) == SQLITE_OK
            else {
                throw ProjectDatabaseError.prepareFailed(lastErrorMessage)
            }
            if try stepRow(stmt) {
                let failing = columnText(stmt, 0) ?? table
                throw ProjectDatabaseError.invalidSchema("foreign key check failed in \(failing)")
            }
        }
    }

    // MARK: - Repositories

    static let repoColumns =
        "id, path, name, remote, first_seen, last_seen, last_opened, kind"

    /// Every known project. They are all repositories the last scan found:
    /// one it did not is deleted, not filtered out here. File Browser rows
    /// are not projects, and are never listed, scanned or reconciled.
    public func allRepos() throws -> [GitRepo] {
        try queryRepos(
            "SELECT \(Self.repoColumns) FROM git_repo WHERE kind = 'project' ORDER BY name COLLATE NOCASE")
    }

    /// Every row of `kind`, in no particular order.
    public func repos(kind: GitRepo.Kind) throws -> [GitRepo] {
        try queryRepos("SELECT \(Self.repoColumns) FROM git_repo WHERE kind = ?") { stmt in
            self.bindText(stmt, 1, kind.rawValue)
        }
    }

    public func repo(id: UUID) throws -> GitRepo? {
        try queryRepos("SELECT \(Self.repoColumns) FROM git_repo WHERE id = ?") { stmt in
            self.bindText(stmt, 1, id.uuidString)
        }.first
    }

    /// The row of `kind` at `path`. A folder can have a project row and a
    /// File Browser row, so the kind is part of the key.
    public func repo(path: String, kind: GitRepo.Kind = .project) throws -> GitRepo? {
        try queryRepos("SELECT \(Self.repoColumns) FROM git_repo WHERE path = ? AND kind = ?") { stmt in
            self.bindText(stmt, 1, path)
            self.bindText(stmt, 2, kind.rawValue)
        }.first
    }

    /// Inserts a row of any kind. Window-state rows (File Browser, Document,
    /// Git window) come through here; a project goes through the registry's
    /// `insert(_:)`, which refuses any other kind and announces the change.
    public func insertRow(_ repo: GitRepo) throws {
        try executeBound("""
            INSERT INTO git_repo (\(Self.repoColumns))
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        """) { stmt in
            bindText(stmt, 1, repo.id.uuidString)
            bindText(stmt, 2, repo.path)
            bindText(stmt, 3, repo.name)
            bindOptionalText(stmt, 4, repo.remote)
            sqlite3_bind_double(stmt, 5, repo.firstSeen.timeIntervalSince1970)
            sqlite3_bind_double(stmt, 6, repo.lastSeen.timeIntervalSince1970)
            bindOptionalDate(stmt, 7, repo.lastOpened)
            bindText(stmt, 8, repo.kind.rawValue)
        }
    }

    /// Writes every mutable column. The caller always holds the whole record,
    /// so a per-field update API would be a second representation of the same
    /// knowledge (`dry`).
    public func updateRow(_ repo: GitRepo) throws {
        try executeBound("""
            UPDATE git_repo
            SET path = ?, name = ?, remote = ?, first_seen = ?, last_seen = ?,
                last_opened = ?
            WHERE id = ?
        """) { stmt in
            bindText(stmt, 1, repo.path)
            bindText(stmt, 2, repo.name)
            bindOptionalText(stmt, 3, repo.remote)
            sqlite3_bind_double(stmt, 4, repo.firstSeen.timeIntervalSince1970)
            sqlite3_bind_double(stmt, 5, repo.lastSeen.timeIntervalSince1970)
            bindOptionalDate(stmt, 6, repo.lastOpened)
            bindText(stmt, 7, repo.id.uuidString)
        }
    }

    /// Deletes a row of any kind and, by cascade, its settings, tabs and
    /// layout.
    public func deleteRow(id: UUID) throws {
        try executeBound("DELETE FROM git_repo WHERE id = ?") { stmt in
            bindText(stmt, 1, id.uuidString)
        }
    }

    func queryRepos(
        _ sql: String,
        bind: ((OpaquePointer?) -> Void)? = nil
    ) throws -> [GitRepo] {
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw ProjectDatabaseError.prepareFailed(lastErrorMessage)
        }
        bind?(stmt)
        var repos: [GitRepo] = []
        try forEachRow(stmt) {
            guard let idText = columnText(stmt, 0),
                  let id = UUID(uuidString: idText),
                  let path = columnText(stmt, 1) else { return }
            repos.append(GitRepo(
                id: id,
                path: path,
                name: columnText(stmt, 2) ?? GitRepo.defaultName(forPath: path),
                remote: columnText(stmt, 3),
                firstSeen: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 4)),
                lastSeen: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 5)),
                lastOpened: columnDate(stmt, 6),
                // An unknown kind is a row a newer build wrote; it is not a
                // project, so it is read as the kind that is never listed.
                kind: columnText(stmt, 7).flatMap(GitRepo.Kind.init(rawValue:)) ?? .fileBrowser
            ))
        }
        return repos
    }

    // MARK: - Project settings

    /// A project's settings as a key/value bag.
    ///
    /// Untyped on purpose: the settings a project carries are a moving target,
    /// and a column per setting would mean a migration every time a panel gains
    /// a checkbox. Callers own the meaning of their own keys.
    public func settings(repoID: UUID) throws -> [String: String] {
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        let sql = "SELECT key, value FROM project_setting WHERE repo_id = ?"
        guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw ProjectDatabaseError.prepareFailed(lastErrorMessage)
        }
        bindText(stmt, 1, repoID.uuidString)
        var result: [String: String] = [:]
        try forEachRow(stmt) {
            guard let key = columnText(stmt, 0), let value = columnText(stmt, 1) else { return }
            result[key] = value
        }
        return result
    }

    public func setting(repoID: UUID, key: String) throws -> String? {
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        let sql = "SELECT value FROM project_setting WHERE repo_id = ? AND key = ?"
        guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw ProjectDatabaseError.prepareFailed(lastErrorMessage)
        }
        bindText(stmt, 1, repoID.uuidString)
        bindText(stmt, 2, key)
        guard try stepRow(stmt) else { return nil }
        return columnText(stmt, 0)
    }

    /// Writing `nil` removes the row, so "unset" and "set to empty" stay
    /// different answers (`explicit-over-implicit`).
    public func setSetting(repoID: UUID, key: String, value: String?) throws {
        guard let value else {
            try executeBound("DELETE FROM project_setting WHERE repo_id = ? AND key = ?") { stmt in
                bindText(stmt, 1, repoID.uuidString)
                bindText(stmt, 2, key)
            }
            return
        }
        try executeBound("""
            INSERT INTO project_setting (repo_id, key, value) VALUES (?, ?, ?)
            ON CONFLICT(repo_id, key) DO UPDATE SET value = excluded.value
        """) { stmt in
            bindText(stmt, 1, repoID.uuidString)
            bindText(stmt, 2, key)
            bindText(stmt, 3, value)
        }
    }

    // MARK: - SQL helpers

    @_spi(ProjectDatabaseStorage)
    public var lastErrorMessage: String {
        if let database { return String(cString: sqlite3_errmsg(database)) }
        return "Database not open"
    }

    @discardableResult
    @_spi(ProjectDatabaseStorage)
    public func execute(_ sql: String) throws -> Int32 {
        var errorMessage: UnsafeMutablePointer<CChar>?
        let result = sqlite3_exec(database, sql, nil, nil, &errorMessage)
        if result != SQLITE_OK {
            let message = errorMessage.map { String(cString: $0) } ?? "Unknown error"
            sqlite3_free(errorMessage)
            throw ProjectDatabaseError.executionFailed(message)
        }
        return result
    }

    /// Prepares `sql`, lets `bind` populate parameters, then steps once.
    @_spi(ProjectDatabaseStorage)
    public func executeBound(_ sql: String, bind: (OpaquePointer?) -> Void) throws {
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw ProjectDatabaseError.prepareFailed(lastErrorMessage)
        }
        bind(stmt)
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw ProjectDatabaseError.executionFailed(lastErrorMessage)
        }
    }

    /// Steps `stmt` to exhaustion, calling `row` once per result row.
    ///
    /// The obvious `while sqlite3_step(stmt) == SQLITE_ROW` ends on anything
    /// that is not a row, and `SQLITE_BUSY` is not a row: a locked database
    /// would end the loop early and be indistinguishable from a short answer.
    /// Every caller here writes back what it read, so a truncated read becomes
    /// a truncated table. Anything but ROW or DONE is raised (`fail-fast`).
    @_spi(ProjectDatabaseStorage)
    public func forEachRow(_ stmt: OpaquePointer?, _ row: () throws -> Void) throws {
        while true {
            let status = sqlite3_step(stmt)
            if status == SQLITE_DONE { return }
            guard status == SQLITE_ROW else {
                throw ProjectDatabaseError.executionFailed(lastErrorMessage)
            }
            try row()
        }
    }

    /// Steps once, keeping "there is no such row" and "the read failed" apart.
    @discardableResult
    @_spi(ProjectDatabaseStorage)
    public func stepRow(_ stmt: OpaquePointer?) throws -> Bool {
        let status = sqlite3_step(stmt)
        if status == SQLITE_ROW { return true }
        guard status == SQLITE_DONE else {
            throw ProjectDatabaseError.executionFailed(lastErrorMessage)
        }
        return false
    }

    /// SQLite keeps the pointer, so the string has to outlive the bind call —
    /// which is what `SQLITE_TRANSIENT` asks it to copy. Every text bind in
    /// this file goes through here so none of them can forget.
    @_spi(ProjectDatabaseStorage)
    public func bindText(_ stmt: OpaquePointer?, _ index: Int32, _ value: String) {
        sqlite3_bind_text(stmt, index, value, -1, Self.sqliteTransient)
    }

    @_spi(ProjectDatabaseStorage)
    public func bindOptionalText(_ stmt: OpaquePointer?, _ index: Int32, _ value: String?) {
        if let value { bindText(stmt, index, value) } else { sqlite3_bind_null(stmt, index) }
    }

    @_spi(ProjectDatabaseStorage)
    public func bindOptionalDate(_ stmt: OpaquePointer?, _ index: Int32, _ value: Date?) {
        if let value {
            sqlite3_bind_double(stmt, index, value.timeIntervalSince1970)
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    @_spi(ProjectDatabaseStorage)
    public func columnText(_ stmt: OpaquePointer?, _ index: Int32) -> String? {
        sqlite3_column_text(stmt, index).map { String(cString: $0) }
    }

    @_spi(ProjectDatabaseStorage)
    public func columnDate(_ stmt: OpaquePointer?, _ index: Int32) -> Date? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL else { return nil }
        return Date(timeIntervalSince1970: sqlite3_column_double(stmt, index))
    }

    @_spi(ProjectDatabaseStorage)
    public func queryScalarString(_ sql: String, bind: ((OpaquePointer?) -> Void)? = nil) throws -> String? {
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(database, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw ProjectDatabaseError.prepareFailed(lastErrorMessage)
        }
        bind?(stmt)
        guard try stepRow(stmt) else { return nil }
        return columnText(stmt, 0)
    }

    @_spi(ProjectDatabaseStorage)
    public static let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
}

#endif
