import SQLite3
import XCTest
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKDatabase

/// The `NotationsStoring` contract, exercised through the protocol so that any
/// other store (adhd's, over its client library) can be held to the same tests.
/// `NotationsStore` is the conformer here.
final class NotationsStoringConformanceTests: XCTestCase {

    private var tempRoot: URL!
    private var store: (any NotationsStoring)!

    private let projectID = UUID()
    private let created = Date(timeIntervalSince1970: 1_000)
    private let edited = Date(timeIntervalSince1970: 2_000)
    private let archivedAt = Date(timeIntervalSince1970: 3_000)

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("notations-store-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        store = try NotationsStore(path: tempRoot.appendingPathComponent("Notations.db").path)
    }

    override func tearDownWithError() throws {
        store = nil
        try? FileManager.default.removeItem(at: tempRoot)
        try super.tearDownWithError()
    }

    // MARK: - Saving

    func testASavedNotationIsReadBackWhole() async throws {
        let key = makeKey(branch: "feature")
        let saved = try await store.save(id: nil, key: key, content: "# Plan", at: created)

        let found = try await store.notation(id: saved.id)
        XCTAssertEqual(found, saved)
        XCTAssertEqual(found?.projectID, projectID)
        XCTAssertEqual(found?.projectName, key.projectName)
        XCTAssertEqual(found?.projectPath, key.projectPath)
        XCTAssertEqual(found?.branch, "feature")
        XCTAssertEqual(found?.forkPoint, key.forkPoint)
        XCTAssertEqual(found?.content, "# Plan")
        XCTAssertEqual(found?.state, .active)
        XCTAssertEqual(found?.createdAt, created)
        XCTAssertEqual(found?.modifiedAt, created)
        XCTAssertNil(found?.archivedAt)
    }

    func testAMissingNotationIsNil() async throws {
        let found = try await store.notation(id: UUID())
        XCTAssertNil(found)
    }

    /// One active notation per branch: a second save for the same key, with no
    /// id, lands on the notation already there.
    func testASecondSaveForTheSameKeyReusesTheActiveNotation() async throws {
        let key = makeKey(branch: "feature")
        let first = try await store.save(id: nil, key: key, content: "one", at: created)
        let second = try await store.save(id: nil, key: key, content: "two", at: edited)

        XCTAssertEqual(second.id, first.id)
        XCTAssertEqual(second.content, "two")
        let active = try await store.activeNotations(projectID: projectID, branch: "feature")
        XCTAssertEqual(active.map(\.id), [first.id])
        XCTAssertEqual(active.first?.modifiedAt, edited)
        XCTAssertEqual(active.first?.createdAt, created)
    }

    func testUpdateContentRewritesTheContentAndTheModifiedDate() async throws {
        let saved = try await store.save(id: nil, key: makeKey(branch: "feature"), content: "old", at: created)
        let updated = try await store.updateContent(id: saved.id, content: "new", at: edited)
        XCTAssertTrue(updated)

        let found = try await store.notation(id: saved.id)
        XCTAssertEqual(found?.content, "new")
        XCTAssertEqual(found?.modifiedAt, edited)
    }

    func testUpdateContentOfAMissingNotationReportsFalse() async throws {
        let updated = try await store.updateContent(id: UUID(), content: "nothing", at: edited)
        XCTAssertFalse(updated)
    }

    func testRecordTipStoresAndClearsTheLastTip() async throws {
        let saved = try await store.save(id: nil, key: makeKey(branch: "feature"), content: "x", at: created)
        try await store.recordTip(id: saved.id, tip: "abc123")
        let withTip = try await store.notation(id: saved.id)
        XCTAssertEqual(withTip?.lastTip, "abc123")

        try await store.recordTip(id: saved.id, tip: nil)
        let cleared = try await store.notation(id: saved.id)
        XCTAssertNil(cleared?.lastTip)
    }

    // MARK: - Archiving and deleting

    func testArchiveIsOnceOnly() async throws {
        let saved = try await store.save(id: nil, key: makeKey(branch: "feature"), content: "x", at: created)
        let first = try await store.archive(id: saved.id, at: archivedAt)
        let second = try await store.archive(id: saved.id, at: edited)
        XCTAssertTrue(first)
        XCTAssertFalse(second)

        let found = try await store.notation(id: saved.id)
        XCTAssertEqual(found?.state, .archived)
        XCTAssertEqual(found?.archivedAt, archivedAt)
    }

    /// Restore through the protocol reaches the store's own restore, never the
    /// protocol extension's refusing default.
    func testRestoreMakesAnArchivedNotationActiveAgain() async throws {
        let saved = try await store.save(id: nil, key: makeKey(branch: "feature"), content: "x", at: created)
        try await store.archive(id: saved.id, at: archivedAt)
        let restored = try await store.restore(id: saved.id, at: edited)
        let again = try await store.restore(id: saved.id, at: edited)
        XCTAssertTrue(restored)
        XCTAssertFalse(again)

        let found = try await store.notation(id: saved.id)
        XCTAssertEqual(found?.state, .active)
        XCTAssertNil(found?.archivedAt)
    }

    /// Archiving frees the branch: the next save for the same key is a new
    /// notation, and the archived one stays as it was.
    func testASaveAfterArchivingStartsANewNotation() async throws {
        let key = makeKey(branch: "feature")
        let first = try await store.save(id: nil, key: key, content: "one", at: created)
        try await store.archive(id: first.id, at: archivedAt)
        let second = try await store.save(id: nil, key: key, content: "two", at: edited)

        XCTAssertNotEqual(second.id, first.id)
        let kept = try await store.notation(id: first.id)
        XCTAssertEqual(kept?.content, "one")
    }

    func testDeletingAnActiveNotationIsRefused() async throws {
        let saved = try await store.save(id: nil, key: makeKey(branch: "feature"), content: "x", at: created)
        do {
            try await store.deleteArchived(id: saved.id)
            XCTFail("an active notation was deleted")
        } catch let error as NotationsStoreError {
            XCTAssertEqual(error, .notArchived(saved.id))
        }
        let found = try await store.notation(id: saved.id)
        XCTAssertNotNil(found)
    }

    func testDeletingAMissingNotationReportsFalse() async throws {
        let deleted = try await store.deleteArchived(id: UUID())
        XCTAssertFalse(deleted)
    }

    func testAnArchivedNotationCanBeDeleted() async throws {
        let saved = try await store.save(id: nil, key: makeKey(branch: "feature"), content: "x", at: created)
        try await store.archive(id: saved.id, at: archivedAt)
        let deleted = try await store.deleteArchived(id: saved.id)
        XCTAssertTrue(deleted)

        let found = try await store.notation(id: saved.id)
        XCTAssertNil(found)
    }

    // MARK: - Queries

    func testActiveNotationForAKeyIgnoresArchivedOnesAndOtherBranches() async throws {
        let key = makeKey(branch: "feature")
        let archived = try await store.save(id: nil, key: key, content: "old", at: created)
        try await store.archive(id: archived.id, at: archivedAt)
        try await store.save(id: nil, key: makeKey(branch: "other"), content: "other", at: created)
        let missing = try await store.activeNotation(for: key)
        XCTAssertNil(missing)

        let active = try await store.save(id: nil, key: key, content: "new", at: edited)
        let found = try await store.activeNotation(for: key)
        XCTAssertEqual(found?.id, active.id)
    }

    func testAllFiltersByState() async throws {
        let kept = try await store.save(id: nil, key: makeKey(branch: "kept"), content: "k", at: created)
        let gone = try await store.save(id: nil, key: makeKey(branch: "gone"), content: "g", at: created)
        try await store.archive(id: gone.id, at: archivedAt)

        let everything = try await store.all(state: nil)
        let active = try await store.all(state: .active)
        let archived = try await store.all(state: .archived)
        XCTAssertEqual(Set(everything.map(\.id)), [kept.id, gone.id])
        XCTAssertEqual(active.map(\.id), [kept.id])
        XCTAssertEqual(archived.map(\.id), [gone.id])
    }

    // MARK: - Changes

    func testChangesYieldAfterAWrite() async throws {
        var iterator = store.changes.makeAsyncIterator()
        try await store.save(id: nil, key: makeKey(branch: "feature"), content: "x", at: created)
        let change: Void? = await iterator.next()
        XCTAssertNotNil(change)
    }

    // MARK: - Helpers

    private func makeKey(branch: String) -> NotationKey {
        NotationKey(
            projectID: projectID, projectName: "whippet", projectPath: "/tmp/whippet",
            branch: branch, forkPoint: "0123456789abcdef0123456789abcdef01234567")
    }
}

/// What `NotationsStore` does with its file beyond the `NotationsStoring`
/// contract: how it opens and how it keeps its schema history.
final class NotationsStoreFileTests: XCTestCase {

    private var tempRoot: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("notations-store-file-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempRoot)
        try super.tearDownWithError()
    }

    /// The busy timeout is set before `journal_mode=WAL`, so a store opening
    /// while another connection holds the file waits instead of failing.
    func testOpeningWaitsForAnotherConnectionsLockInsteadOfFailing() throws {
        let path = tempRoot.appendingPathComponent("Busy.db").path
        holdExclusiveLock(at: path, forSeconds: 0.5)
        let store = try NotationsStore(path: path)
        XCTAssertEqual(try store.schemaVersion(), NotationsStore.currentSchemaVersion)
    }

    /// A ledger that cannot be read fails the open with the store's own
    /// error, as every other statement here does, not `SchemaHistoryError`.
    func testAnUnreadableLedgerFailsWithTheNotationsStoresOwnError() throws {
        let path = tempRoot.appendingPathComponent("BadLedger.db").path
        var handle: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path, &handle), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(handle, "CREATE TABLE notations_schema_migrations (x INTEGER)", nil, nil, nil),
                       SQLITE_OK)
        sqlite3_close(handle)

        XCTAssertThrowsError(try NotationsStore(path: path)) { error in
            guard case .executionFailed = error as? NotationsStoreError else {
                return XCTFail("expected NotationsStoreError.executionFailed, got \(error)")
            }
        }
    }

    /// A store that owns `Notations.db` keeps the legacy `schema_migrations`
    /// current too, so an older build reads the file's real version.
    func testItsOwnFileMirrorsEveryVersionIntoTheLegacyLedger() throws {
        let path = tempRoot.appendingPathComponent("Mirror.db").path
        _ = try NotationsStore(path: path)
        XCTAssertEqual(try scalar("SELECT MAX(version) FROM schema_migrations", at: path),
                       Int64(NotationsStore.currentSchemaVersion))
    }

    /// A file a newer build made without the legacy ledger gains it, holding
    /// every version the store's own ledger does, on the next open.
    func testAFileWithoutTheLegacyLedgerGainsItOnOpen() throws {
        let path = tempRoot.appendingPathComponent("NoLegacy.db").path
        do { _ = try NotationsStore(path: path) }
        var handle: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path, &handle), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(handle, "DROP TABLE schema_migrations", nil, nil, nil), SQLITE_OK)
        sqlite3_close(handle)

        _ = try NotationsStore(path: path)
        XCTAssertEqual(try scalar("SELECT MAX(version) FROM schema_migrations", at: path),
                       Int64(NotationsStore.currentSchemaVersion))
    }

    // MARK: - Helpers

    /// The first column of the first row of `sql`, read on a raw connection.
    private func scalar(_ sql: String, at path: String) throws -> Int64 {
        var handle: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path, &handle), SQLITE_OK)
        defer { sqlite3_close(handle) }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        XCTAssertEqual(sqlite3_prepare_v2(handle, sql, -1, &statement, nil), SQLITE_OK, sql)
        XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW, sql)
        return sqlite3_column_int64(statement, 0)
    }

    /// Creates a rollback-journal file at `path`, takes an exclusive lock on
    /// it from another thread, and releases it after `seconds`. Returns once
    /// the lock is held.
    private func holdExclusiveLock(at path: String, forSeconds seconds: Double) {
        let locked = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            var handle: OpaquePointer?
            sqlite3_open(path, &handle)
            sqlite3_exec(handle, "CREATE TABLE holder (x); BEGIN EXCLUSIVE", nil, nil, nil)
            locked.signal()
            Thread.sleep(forTimeInterval: seconds)
            sqlite3_exec(handle, "COMMIT", nil, nil, nil)
            sqlite3_close(handle)
        }
        locked.wait()
    }
}
