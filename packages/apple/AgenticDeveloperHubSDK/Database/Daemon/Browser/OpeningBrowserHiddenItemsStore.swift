#if canImport(AgenticDeveloperHubSDKCore)
import Foundation

/// The hidden items while their store is still opening, has opened, or failed
/// to open: what an app sets as `BrowserHiddenItemsStore.current` when the
/// store's tables live in the app's one database.
///
/// The open runs off the main thread, since its GRDB migrations take the
/// pool's write lock, and the app can set `current` at once, before
/// `WebBrowserWindowsFeature` starts. A `current` that is never nil keeps the
/// feature from opening a file of its own. Every call waits for the open and
/// then forwards, or throws the open's error, so nothing reads the items
/// before they are there and a failed open never falls back to another file.
public final class OpeningBrowserHiddenItemsStore: BrowserHiddenItemsStoring, @unchecked Sendable {
    private let opened: Task<BrowserHiddenItemsStore, any Error>

    /// Starts `open` off the main thread at once.
    public init(opening open: @escaping @Sendable () throws -> BrowserHiddenItemsStore) {
        opened = Task.detached(priority: .userInitiated) { try open() }
    }

    private var store: BrowserHiddenItemsStore {
        get async throws { try await opened.value }
    }

    public func items(list: BrowserHiddenItemList, for url: URL?) async throws -> [BrowserHiddenItem] {
        try await store.items(list: list, for: url)
    }

    public func allItems(list: BrowserHiddenItemList) async throws -> [BrowserHiddenItem] {
        try await store.allItems(list: list)
    }

    public func enabledSelectors(list: BrowserHiddenItemList, for url: URL?) async throws -> [String] {
        try await store.enabledSelectors(list: list, for: url)
    }

    public func isSiteSwitchOn(list: BrowserHiddenItemList, site: String) async throws -> Bool {
        try await store.isSiteSwitchOn(list: list, site: site)
    }

    @discardableResult
    public func add(_ item: BrowserHiddenItem) async throws -> BrowserHiddenItem {
        try await store.add(item)
    }

    public func setEnabled(_ id: Int64, _ isOn: Bool) async throws {
        try await store.setEnabled(id, isOn)
    }

    public func remove(_ id: Int64) async throws {
        try await store.remove(id)
    }

    public func setSiteSwitch(list: BrowserHiddenItemList, site: String, on isOn: Bool) async throws {
        try await store.setSiteSwitch(list: list, site: site, on: isOn)
    }

    /// The opened store's changes; none when it did not open.
    public var changes: AsyncStream<Void> {
        let opened = opened
        return AsyncStream { continuation in
            let relay = Task {
                if let store = try? await opened.value {
                    for await _ in store.changes { continuation.yield() }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in relay.cancel() }
        }
    }
}
#endif
