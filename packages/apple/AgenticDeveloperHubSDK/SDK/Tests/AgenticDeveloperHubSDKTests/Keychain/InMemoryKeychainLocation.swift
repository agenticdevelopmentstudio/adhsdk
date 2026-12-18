import Foundation
import Security
@testable import AgenticDeveloperHubSDK

/// A Keychain location in memory, counting its writes, so a test of the
/// recovery never reaches the real Keychain.
final class InMemoryKeychainLocation: SecretKeychainLocation, @unchecked Sendable {

    private let lock = NSLock()
    private var items: [String: String]
    private var writeCount = 0
    private var reads = 0
    private var readsFail = false

    init(_ items: [String: String] = [:]) {
        self.items = items
    }

    /// How many times `set` was called.
    var writes: Int { lock.withLock { writeCount } }

    /// How many times `read` (or `value`) was called.
    var readCount: Int { lock.withLock { reads } }

    /// When true, `read` throws (a locked keychain) and `value` reads nil.
    var failsReads: Bool {
        get { lock.withLock { readsFail } }
        set { lock.withLock { readsFail = newValue } }
    }

    func value(forAccount account: String) -> String? {
        try? read(forAccount: account)
    }

    func read(forAccount account: String) throws -> String? {
        try lock.withLock {
            reads += 1
            if readsFail { throw KeychainReadError(status: errSecInteractionNotAllowed) }
            return items[account]
        }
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
