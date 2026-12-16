import Foundation
@testable import AgenticDeveloperHubSDK

/// A Keychain location in memory, counting its writes, so a test of the
/// recovery never reaches the real Keychain.
final class InMemoryKeychainLocation: SecretKeychainLocation, @unchecked Sendable {

    private let lock = NSLock()
    private var items: [String: String]
    private var writeCount = 0

    init(_ items: [String: String] = [:]) {
        self.items = items
    }

    /// How many times `set` was called.
    var writes: Int { lock.withLock { writeCount } }

    func value(forAccount account: String) -> String? {
        lock.withLock { items[account] }
    }

    @discardableResult
    func set(_ value: String, forAccount account: String) -> Bool {
        lock.withLock {
            items[account] = value
            writeCount += 1
        }
        return true
    }

    @discardableResult
    func delete(forAccount account: String) -> Bool {
        _ = lock.withLock { items.removeValue(forKey: account) }
        return true
    }

    func exists(forAccount account: String) -> Bool {
        lock.withLock { items[account] != nil }
    }
}
