import Foundation

/// A ``KeychainRecoveryLedger`` kept as one array of account names under
/// `key` in a defaults domain, such as a suite's shared preferences, so every
/// app of the suite sees a secret one of them cleared. Holds names only,
/// never a secret.
public final class DefaultsKeychainRecoveryLedger: KeychainRecoveryLedger, @unchecked Sendable {

    /// The key a suite's ledger is kept under.
    public static let defaultKey = "keychain_recovery.cleared_accounts"

    private let defaults: UserDefaults
    private let key: String
    private let lock = NSLock()

    public init(defaults: UserDefaults, key: String = DefaultsKeychainRecoveryLedger.defaultKey) {
        self.defaults = defaults
        self.key = key
    }

    public func isCleared(_ account: String) -> Bool {
        lock.withLock { accounts.contains(account) }
    }

    public func markCleared(_ account: String) {
        lock.withLock {
            var cleared = accounts
            guard !cleared.contains(account) else { return }
            cleared.append(account)
            defaults.set(cleared, forKey: key)
        }
    }

    private var accounts: [String] {
        defaults.stringArray(forKey: key) ?? []
    }
}
