import AgenticDeveloperHubSDKCore
import Foundation

/// A Keychain location held in memory: what a suite's secure shared settings
/// use under a scratch home (`APP_TEST_HOME`), so a test run never reads or
/// writes the real shared Keychain group. One instance is one location;
/// every holder of the instance sees the same items.
public final class InMemorySuiteSecretKeychain: AIProviderSecretKeychain, @unchecked Sendable {

    private let lock = NSLock()
    private var items: [String: String]

    public init(items: [String: String] = [:]) {
        self.items = items
    }

    public func value(forAccount account: String) -> String? {
        lock.withLock { items[account] }
    }

    @discardableResult
    public func set(_ value: String, forAccount account: String) -> Bool {
        lock.withLock { items[account] = value }
        return true
    }

    @discardableResult
    public func delete(forAccount account: String) -> Bool {
        _ = lock.withLock { items.removeValue(forKey: account) }
        return true
    }

    public func exists(forAccount account: String) -> Bool {
        lock.withLock { items[account] != nil }
    }
}
