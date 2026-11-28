import Foundation
import os

/// An app's one SQLite file — `~/Library/Application Support/<Name>/<Name>.db`
/// (``AppStorageLocation/databaseURL``) — and the pool its GRDB stores share.
///
/// Every store an app opens keeps its tables here:
/// - the GRDB stores (`MarkdownStore`, `BrowserHistoryStore`,
///   `BrowserHiddenItemsStore`, `SharedSettingsStore`) open over ``pool``,
///   one `DatabasePool` for all of them;
/// - the raw-sqlite stores (`ProjectDatabase`, `NotationsStore`,
///   `PartnerStore`) open a connection of their own to ``path``. SQLite runs
///   any number of WAL connections to one file; each store's schema history
///   is a table of its own (`SchemaHistory`, `grdb_migrations` ids named for
///   their store), so no store reads another's version as its own.
///
/// **Permissions are set here, once.** The file is created owner-only (0600)
/// before SQLite first opens it, and SQLite gives the `-wal` and `-shm` files
/// the mode of the database they belong to, so the sidecars are owner-only
/// from birth too; ``restrictPermissions(ofDatabaseAt:)`` re-asserts all
/// three after the open, for a file an earlier build made with the default
/// mode. A store opened over an `AppDatabase` never touches the file's mode.
public final class AppDatabase: @unchecked Sendable {

    /// The file.
    public let url: URL

    /// The pool the GRDB stores share. WAL, like every `BoundedDatabase`.
    public let pool: BoundedDatabase

    /// `url.path`, for the raw-sqlite stores, which open their own connection.
    public var path: String { url.path }

    /// The folder holding the file: the app's support folder, where the
    /// app's other files (the Coding Partner's, the Safari extension
    /// library, the Chromium profile, the project caches) sit beside it.
    public var directory: URL { url.deletingLastPathComponent() }

    /// Opens (creating if needed) the database at `url`, and the folder it is in.
    public init(url: URL) throws {
        self.url = url
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.createOwnerOnlyFileIfAbsent(atPath: url.path)
        pool = try BoundedDatabase(path: url.path)
        Self.restrictPermissionsBestEffort(ofDatabaseAt: url.path)
    }

    /// The running app's database, ``AppStorageLocation/databaseURL``
    /// (following `APP_TEST_HOME`).
    public convenience init() throws {
        try self.init(url: AppStorageLocation.databaseURL)
    }

    static let ownerOnly = 0o600

    /// Creates an empty owner-only file at `path` unless one is already there.
    ///
    /// Owner-only from the first byte: SQLite would otherwise create the file
    /// with the default mode, and the sidecars inherit whichever mode the
    /// database has. One atomic `open(O_CREAT | O_EXCL)`, never a check and
    /// then a create: two processes launching at once would both see no file,
    /// and `FileManager.createFile` replaces an existing one, so the second
    /// could truncate the database the first had just begun writing. Here the
    /// loser gets `EEXIST`, which means the file is there, and leaves it alone.
    static func createOwnerOnlyFileIfAbsent(atPath path: String) throws {
        let descriptor = open(path, O_CREAT | O_EXCL | O_WRONLY, mode_t(ownerOnly))
        if descriptor >= 0 {
            close(descriptor)
            return
        }
        let code = errno
        if code == EEXIST { return }
        throw NSError(
            domain: NSPOSIXErrorDomain, code: Int(code),
            userInfo: [NSFilePathErrorKey: path, NSLocalizedDescriptionKey: String(cString: strerror(code))])
    }

    /// Sets the database file and its `-wal`/`-shm` sidecars, those that
    /// exist, to owner-only. The one statement of the rule: an
    /// ``AppDatabase`` applies it to the app's file, and a raw-sqlite store
    /// that still opens a legacy file of its own (`Notations.db`,
    /// `Partner.db`) applies it to that one.
    public static func restrictPermissions(ofDatabaseAt path: String) throws {
        for suffix in ["", "-wal", "-shm"] {
            let file = path + suffix
            guard FileManager.default.fileExists(atPath: file) else { continue }
            try FileManager.default.setAttributes([.posixPermissions: ownerOnly], ofItemAtPath: file)
        }
    }

    /// ``restrictPermissions(ofDatabaseAt:)`` as the open applies it: best
    /// effort, like every store's own re-assertion. The pool is already open
    /// and usable, so a `chmod` that fails (a file another user owns, a
    /// read-only volume) is logged rather than failing the whole open and
    /// taking every store down with it. Returns whether it succeeded.
    @discardableResult
    static func restrictPermissionsBestEffort(
        ofDatabaseAt path: String,
        restrict: (String) throws -> Void = { try restrictPermissions(ofDatabaseAt: $0) }
    ) -> Bool {
        do {
            try restrict(path)
            return true
        } catch {
            logger.error(
                "could not make \(path, privacy: .public) owner-only: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "adhsdk", category: "AppDatabase")
}
