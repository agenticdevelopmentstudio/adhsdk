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
    private var readFailure: OSStatus?
    private var accountFailures: [String: OSStatus] = [:]

    init(_ items: [String: String] = [:]) {
        self.items = items
    }

    /// How many times `set` was called.
    var writes: Int { lock.withLock { writeCount } }

    /// How many times `read` (or `value`) was called.
    var readCount: Int { lock.withLock { reads } }

    /// When true, `read` throws (a locked keychain,
    /// `errSecInteractionNotAllowed`) and `value` reads nil.
    var failsReads: Bool {
        get { failureStatus == errSecInteractionNotAllowed }
        set { failureStatus = newValue ? errSecInteractionNotAllowed : nil }
    }

    /// The status `read` throws, as a `KeychainReadError`; nil: reads answer.
    var failureStatus: OSStatus? {
        get { lock.withLock { readFailure } }
        set { lock.withLock { readFailure = newValue } }
    }

    /// The status `read` throws for one account, before ``failureStatus``.
    func failRead(ofAccount account: String, status: OSStatus) {
        lock.withLock { accountFailures[account] = status }
    }

    func value(forAccount account: String) -> String? {
        try? read(forAccount: account)
    }

    func read(forAccount account: String) throws -> String? {
        try lock.withLock {
            reads += 1
            if let status = accountFailures[account] ?? readFailure { throw KeychainReadError(status: status) }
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
