#if canImport(AgenticDeveloperHubSDKCore)
import Foundation

extension Notification.Name {
    /// Posted by every ``BrowserDownloadsStoring``, with the store as its
    /// object, after each write it committed.
    public static let browserDownloadsDidChange = Notification.Name("BrowserDownloadsStore.didChange")
}

/// The download history as its consumers see it: the download manager that
/// writes each download's entry as it runs and ends, and the Downloads
/// window that lists, searches and removes them.
///
/// A host that keeps no download history hands its panes no store, and
/// nothing is recorded (the Kitchen). Every method is async because the
/// store answers off the caller's thread. After every committed write a
/// conformer posts `Notification.Name.browserDownloadsDidChange` with itself
/// as the object, and ``changes`` yields once for each. It posts on the
/// thread that wrote, which is not the main thread, so an observer never
/// passes `queue: .main` (that makes the write wait on the main thread);
/// it observes with `queue: nil` and hops to the main actor itself.
public protocol BrowserDownloadsStoring: AnyObject, Sendable {
    /// Records `entry`, or replaces the entry with its id.
    func save(_ entry: BrowserDownloadEntry) async throws
    /// Drops one entry; the file stays on disk.
    func remove(id: UUID) async throws
    /// Drops every entry that is not running; the files stay on disk.
    func removeEnded() async throws
    func entry(id: UUID) async throws -> BrowserDownloadEntry?
    /// The latest entries, newest first.
    func recent(limit: Int) async throws -> [BrowserDownloadEntry]
    /// Entries whose file name or source address contains `text`, ignoring
    /// case, newest first.
    func search(_ text: String, limit: Int) async throws -> [BrowserDownloadEntry]
    /// The process that owns each `running` entry, by id, for the entries
    /// that record one: how the Downloads window tells a download another
    /// live copy of the app is running from one nothing will ever finish. An
    /// entry absent from the answer is shown as stored.
    func runningOwners() async throws -> [UUID: Int32]
    /// One element per committed write, for as long as it is iterated.
    var changes: AsyncStream<Void> { get }
}

extension BrowserDownloadsStoring {
    public var changes: AsyncStream<Void> {
        BrowserStoreChanges.stream(of: .browserDownloadsDidChange, from: self)
    }

    /// A store that records no owners: every running entry is shown as
    /// stored.
    public func runningOwners() async throws -> [UUID: Int32] { [:] }
}
#endif
