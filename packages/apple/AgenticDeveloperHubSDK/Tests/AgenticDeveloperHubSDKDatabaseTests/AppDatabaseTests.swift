import XCTest
import GRDB
import os
@testable import AgenticDeveloperHubSDKDatabase

/// One app, one file: every store opened over the same `AppDatabase`
/// migrates, keeps its own history, and finds its data again after a reopen;
/// a file written while each store had a file of its own carries over.
final class AppDatabaseTests: XCTestCase {

    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AppDatabaseTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private var fileURL: URL { directory.appendingPathComponent("App.db") }

    private func key(_ projectID: UUID, branch: String = "main") -> NotationKey {
        NotationKey(
            projectID: projectID, projectName: "demo", projectPath: "/tmp/demo", branch: branch, forkPoint: "abc")
    }

    /// Runs `sql` against `url` on a connection of its own.
    private func execute(_ sql: String, at url: URL) throws {
        let queue = try DatabaseQueue(path: url.path)
        try queue.write { try $0.execute(sql: sql) }
    }

    private func int(_ sql: String, at url: URL) throws -> Int? {
        let queue = try DatabaseQueue(path: url.path)
        return try queue.read { try Int.fetchOne($0, sql: sql) }
    }

    private func strings(_ sql: String, at url: URL) throws -> [String] {
        let queue = try DatabaseQueue(path: url.path)
        return try queue.read { try String.fetchAll($0, sql: sql) }
    }

    // MARK: - The file

    func test_createsTheFileOwnerOnly_withItsSidecars() throws {
        let app = try AppDatabase(url: fileURL)
        let history = try BrowserHistoryStore(database: app.pool)
        _ = try history.record(URL(string: "https://example.com/")!, title: "Example")

        XCTAssertEqual(app.path, fileURL.path)
        XCTAssertEqual(app.directory.standardizedFileURL, directory.standardizedFileURL)
        for suffix in ["", "-wal", "-shm"] {
            let path = fileURL.path + suffix
            guard FileManager.default.fileExists(atPath: path) else {
                XCTAssertNotEqual(suffix, "", "the database file itself must exist")
                continue
            }
            let mode = try XCTUnwrap(
                FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? NSNumber)
            XCTAssertEqual(mode.intValue & 0o777, AppDatabase.ownerOnly, "\(path) is not owner-only")
        }
    }

    func test_createOwnerOnlyFile_createsAnEmptyOwnerOnlyFile() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try AppDatabase.createOwnerOnlyFileIfAbsent(atPath: fileURL.path)

        let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        XCTAssertEqual((attributes[.size] as? NSNumber)?.intValue, 0)
        let mode = try XCTUnwrap(attributes[.posixPermissions] as? NSNumber)
        XCTAssertEqual(mode.intValue & 0o777, AppDatabase.ownerOnly)
    }

    /// The race the create guards against: a second launch finding the file
    /// another process has just made must leave its bytes alone, not replace it.
    func test_createOwnerOnlyFile_leavesAnExistingFileUntouched() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let contents = Data("already written".utf8)
        try contents.write(to: fileURL)

        XCTAssertNoThrow(try AppDatabase.createOwnerOnlyFileIfAbsent(atPath: fileURL.path))
        XCTAssertEqual(try Data(contentsOf: fileURL), contents)
    }

    func test_createOwnerOnlyFile_throwsWhenTheFolderIsMissing() {
        let missing = directory.appendingPathComponent("absent/App.db")
        XCTAssertThrowsError(try AppDatabase.createOwnerOnlyFileIfAbsent(atPath: missing.path)) { error in
            XCTAssertEqual((error as NSError).domain, NSPOSIXErrorDomain)
            XCTAssertEqual((error as NSError).code, Int(ENOENT))
        }
    }

    /// A `chmod` that fails after the pool is open is logged, never thrown:
    /// the database is usable, and the open must not fail over its mode.
    func test_restrictPermissionsBestEffort_swallowsAFailure() {
        struct Refused: Error {}
        var asked: String?
        let succeeded = AppDatabase.restrictPermissionsBestEffort(ofDatabaseAt: fileURL.path) { path in
            asked = path
            throw Refused()
        }
        XCTAssertFalse(succeeded)
        XCTAssertEqual(asked, fileURL.path)
    }

    func test_restrictPermissionsBestEffort_restrictsAnOpenFile() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        FileManager.default.createFile(
            atPath: fileURL.path, contents: nil, attributes: [.posixPermissions: 0o644])

        XCTAssertTrue(AppDatabase.restrictPermissionsBestEffort(ofDatabaseAt: fileURL.path))
        let mode = try XCTUnwrap(
            FileManager.default.attributesOfItem(atPath: fileURL.path)[.posixPermissions] as? NSNumber)
        XCTAssertEqual(mode.intValue & 0o777, AppDatabase.ownerOnly)
    }

    func test_concurrentOpens_keepEveryWrite() throws {
        let page = URL(string: "https://example.com/")!
        do {
            let app = try AppDatabase(url: fileURL)
            _ = try BrowserHistoryStore(database: app.pool).record(page, title: "Example")
        }
        let url = fileURL
        let failures = OSAllocatedUnfairLock(initialState: [String]())
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            do {
                _ = try AppDatabase(url: url)
            } catch {
                failures.withLock { $0.append(String(describing: error)) }
            }
        }
        XCTAssertEqual(failures.withLock { $0 }, [])
        let app = try AppDatabase(url: fileURL)
        XCTAssertEqual(try BrowserHistoryStore(database: app.pool).count(), 1)
    }

    // MARK: - Raw-sqlite stores in one file

    func test_projectsAndNotations_shareOneFile_andKeepTheirDataAcrossAReopen() throws {
        let repo = GitRepo(path: "/tmp/demo", name: "demo")
        let notationID: UUID
        do {
            let app = try AppDatabase(url: fileURL)
            let projects = try ProjectDatabase(database: app)
            let notations = try NotationsStore(database: app)
            try projects.insert(repo)
            notationID = try notations.save(id: nil, key: key(repo.id), content: "remember this").id
        }

        let app = try AppDatabase(url: fileURL)
        let projects = try ProjectDatabase(database: app)
        let notations = try NotationsStore(database: app)
        XCTAssertEqual(try projects.repo(id: repo.id)?.name, "demo")
        XCTAssertEqual(try notations.notation(id: notationID)?.content, "remember this")

        XCTAssertEqual(
            try int("SELECT MAX(version) FROM projects_schema_migrations", at: fileURL),
            ProjectDatabase.currentSchemaVersion)
        XCTAssertEqual(
            try int("SELECT MAX(version) FROM notations_schema_migrations", at: fileURL),
            NotationsStore.currentSchemaVersion)
        XCTAssertEqual(
            try int("SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='schema_migrations'", at: fileURL),
            0, "a store in the shared file must not write the legacy ledger")
    }

    // MARK: - GRDB stores on one pool

    func test_grdbStores_shareOnePool_andKeepTheirDataAcrossAReopen() throws {
        let page = URL(string: "https://example.com/")!
        do {
            let app = try AppDatabase(url: fileURL)
            let history = try BrowserHistoryStore(database: app.pool)
            let hidden = try BrowserHiddenItemsStore.open(database: app.pool)
            let settings = try SharedSettingsStore(database: app.pool)
            _ = try history.record(page, title: "Example")
            _ = try hidden.add(BrowserHiddenItem(
                list: .user, site: "example.com/*", selector: ".ad", scope: .thisItem, label: "ad"))
            _ = try settings.set(Data(#""dark""#.utf8), forKey: "theme")
            XCTAssertEqual(history.databasePath, fileURL.path)
            XCTAssertEqual(settings.databasePath, fileURL.path)
            XCTAssertEqual(hidden.url.path, fileURL.path)
        }

        let app = try AppDatabase(url: fileURL)
        let history = try BrowserHistoryStore(database: app.pool)
        let hidden = try BrowserHiddenItemsStore.open(database: app.pool)
        let settings = try SharedSettingsStore(database: app.pool)
        XCTAssertEqual(try history.count(), 1)
        XCTAssertEqual(try hidden.allItems(list: .user).map(\.selector), [".ad"])
        XCTAssertEqual(try settings.value(forKey: "theme")?.value, Data(#""dark""#.utf8))
    }

    func test_rawAndGRDBStores_shareOneFile() throws {
        let repo = GitRepo(path: "/tmp/both", name: "both")
        do {
            let app = try AppDatabase(url: fileURL)
            let projects = try ProjectDatabase(database: app)
            let settings = try SharedSettingsStore(database: app.pool)
            try projects.insert(repo)
            _ = try settings.set(Data("true".utf8), forKey: "flag")
        }

        let app = try AppDatabase(url: fileURL)
        XCTAssertEqual(try ProjectDatabase(database: app).repo(id: repo.id)?.name, "both")
        XCTAssertEqual(try SharedSettingsStore(database: app.pool).value(forKey: "flag")?.value, Data("true".utf8))
    }

    // MARK: - Legacy files

    /// Turns a store's own history back into the shared ledger every store
    /// wrote while it had a file of its own. A store that owns its file now
    /// mirrors its history into `schema_migrations` as well, so that mirror is
    /// replaced by the ledger an older build wrote, with that build's DDL
    /// (`version` the primary key), and the store's own table dropped.
    private func makeLegacy(ownTable: String, at url: URL) throws {
        try execute(
            """
            DROP TABLE IF EXISTS schema_migrations;
            CREATE TABLE schema_migrations (
                version INTEGER PRIMARY KEY, applied_at TEXT NOT NULL DEFAULT (datetime('now')));
            INSERT INTO schema_migrations (version, applied_at) SELECT version, applied_at FROM \(ownTable);
            DROP TABLE \(ownTable);
            """,
            at: url)
    }

    /// Both ledgers in a reopened legacy file hold each version exactly once,
    /// up to the current one: the store's own the versions it carried over,
    /// the legacy one the rows the older build wrote, never a second copy.
    private func assertOneRowPerVersion(ownTable: String, currentVersion: Int, at url: URL,
                                        file: StaticString = #filePath, line: UInt = #line) throws {
        for table in [ownTable, "schema_migrations"] {
            XCTAssertEqual(try int("SELECT COUNT(*) FROM \(table)", at: url),
                           try int("SELECT COUNT(DISTINCT version) FROM \(table)", at: url),
                           "\(table) holds each version once", file: file, line: line)
            XCTAssertEqual(try int("SELECT MAX(version) FROM \(table)", at: url), currentVersion,
                           "\(table) reaches the current version", file: file, line: line)
        }
        XCTAssertEqual(try int("SELECT COUNT(*) FROM \(ownTable)", at: url),
                       try int("SELECT COUNT(*) FROM schema_migrations", at: url),
                       "every legacy version was carried over", file: file, line: line)
    }

    func test_legacyNotationsFile_carriesItsHistoryOver_andKeepsItsData() throws {
        let legacy = directory.appendingPathComponent("Notations.db")
        let projectID = UUID()
        let notationID: UUID
        do {
            let store = try NotationsStore(path: legacy.path)
            notationID = try store.save(id: nil, key: key(projectID), content: "old note").id
        }
        try makeLegacy(ownTable: NotationsStore.schemaHistory.table, at: legacy)

        let store = try NotationsStore(path: legacy.path)
        XCTAssertEqual(try store.notation(id: notationID)?.content, "old note")
        XCTAssertEqual(try store.schemaVersion(), NotationsStore.currentSchemaVersion)
        XCTAssertEqual(
            try int("SELECT MAX(version) FROM schema_migrations", at: legacy),
            NotationsStore.currentSchemaVersion, "the legacy ledger is left for older builds")
        try assertOneRowPerVersion(ownTable: NotationsStore.schemaHistory.table,
                                   currentVersion: NotationsStore.currentSchemaVersion, at: legacy)
    }

    func test_legacyProjectsFile_carriesItsHistoryOver_andKeepsItsData() throws {
        let legacy = directory.appendingPathComponent("Projects.db")
        let repo = GitRepo(path: "/tmp/legacy", name: "legacy")
        do {
            let projects = try ProjectDatabase(path: legacy.path)
            try projects.insert(repo)
        }
        try makeLegacy(ownTable: ProjectDatabase.schemaHistory.table, at: legacy)

        let projects = try ProjectDatabase(path: legacy.path)
        XCTAssertEqual(try projects.repo(id: repo.id)?.name, "legacy")
        XCTAssertEqual(
            try int("SELECT MAX(version) FROM \(ProjectDatabase.schemaHistory.table)", at: legacy),
            ProjectDatabase.currentSchemaVersion)
        try assertOneRowPerVersion(ownTable: ProjectDatabase.schemaHistory.table,
                                   currentVersion: ProjectDatabase.currentSchemaVersion, at: legacy)
    }

    func test_legacyLedger_isNotCarriedOver_whenNoneOfTheStoresTablesIsInTheFile() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Another store's ledger, at a version this store has never reached.
        try execute(
            """
            CREATE TABLE schema_migrations (
                version INTEGER PRIMARY KEY, applied_at TEXT NOT NULL DEFAULT (datetime('now')));
            INSERT INTO schema_migrations (version) VALUES (1), (99);
            """,
            at: fileURL)

        let app = try AppDatabase(url: fileURL)
        let notations = try NotationsStore(database: app)
        XCTAssertEqual(try notations.schemaVersion(), NotationsStore.currentSchemaVersion)
        XCTAssertEqual(
            try int("SELECT MAX(version) FROM notations_schema_migrations", at: fileURL),
            NotationsStore.currentSchemaVersion)
        XCTAssertEqual(try int("SELECT MAX(version) FROM schema_migrations", at: fileURL), 99)
    }

    func test_appliedHiddenItemsV1_countsAsTheNamespacedMigration() throws {
        let legacy = directory.appendingPathComponent(BrowserHiddenItemsStore.fileName)
        do {
            let store = try BrowserHiddenItemsStore.open(at: legacy)
            _ = try store.add(BrowserHiddenItem(
                list: .agent, site: "example.com/*", selector: "#banner", scope: .allLikeIt, label: "banner"))
        }
        // A file written before the rename: only the legacy `v1` is applied.
        try execute(
            "DELETE FROM grdb_migrations WHERE identifier = '\(BrowserHiddenItemsStore.firstMigrationID)'",
            at: legacy)
        XCTAssertEqual(
            try strings("SELECT identifier FROM grdb_migrations", at: legacy),
            [BrowserHiddenItemsStore.legacyFirstMigrationID])

        let store = try BrowserHiddenItemsStore.open(at: legacy)
        XCTAssertEqual(try store.allItems(list: .agent).map(\.selector), ["#banner"])
        XCTAssertEqual(
            Set(try strings("SELECT identifier FROM grdb_migrations", at: legacy)),
            [BrowserHiddenItemsStore.legacyFirstMigrationID, BrowserHiddenItemsStore.firstMigrationID])
    }

    /// A file of its own created fresh by this build also carries the legacy
    /// `v1`, so an older build opening it does not run `CREATE TABLE
    /// hidden_item` again.
    func test_freshOwnFile_recordsTheLegacyV1ForOlderBuilds() throws {
        let own = directory.appendingPathComponent(BrowserHiddenItemsStore.fileName)
        _ = try BrowserHiddenItemsStore.open(at: own)

        XCTAssertEqual(
            Set(try strings("SELECT identifier FROM grdb_migrations", at: own)),
            [BrowserHiddenItemsStore.legacyFirstMigrationID, BrowserHiddenItemsStore.firstMigrationID])

        // What an older build does: its migrator has only `v1`, and must find
        // nothing to run.
        var older = DatabaseMigrator()
        older.registerMigration(BrowserHiddenItemsStore.legacyFirstMigrationID) { connection in
            try connection.execute(sql: "CREATE TABLE hidden_item (id INTEGER PRIMARY KEY)")
        }
        let queue = try DatabaseQueue(path: own.path)
        XCTAssertNoThrow(try older.migrate(queue))

        // Reopening by this build is unaffected.
        let reopened = try BrowserHiddenItemsStore.open(at: own)
        XCTAssertEqual(try reopened.allItems(list: .user), [])
    }

    /// In the app's shared database the store never writes a bare `v1`: it
    /// would claim another store's first migration.
    func test_sharedDatabase_doesNotRecordTheLegacyV1() throws {
        do {
            let app = try AppDatabase(url: fileURL)
            _ = try BrowserHiddenItemsStore.open(database: app.pool)
        }
        let identifiers = try strings("SELECT identifier FROM grdb_migrations", at: fileURL)
        XCTAssertTrue(identifiers.contains(BrowserHiddenItemsStore.firstMigrationID))
        XCTAssertFalse(identifiers.contains(BrowserHiddenItemsStore.legacyFirstMigrationID))
    }

    func test_anotherStoresV1_isNotTakenForTheHiddenItemsMigration() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try execute(
            """
            CREATE TABLE grdb_migrations (identifier TEXT NOT NULL PRIMARY KEY);
            INSERT INTO grdb_migrations (identifier) VALUES ('v1');
            """,
            at: fileURL)

        let app = try AppDatabase(url: fileURL)
        let store = try BrowserHiddenItemsStore.open(database: app.pool)
        _ = try store.add(BrowserHiddenItem(
            list: .user, site: "example.com/*", selector: ".x", scope: .thisItem, label: "x"))
        XCTAssertEqual(try store.allItems(list: .user).count, 1)
    }
}
