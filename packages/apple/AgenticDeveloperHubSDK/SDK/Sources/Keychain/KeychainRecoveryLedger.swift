import Foundation

/// The accounts whose secret the user cleared, so a
/// ``RecoveringKeychainLocation`` never recovers them again from a retired
/// location, above all from one it does not delete from
/// (``ReadOnlyKeychainLocation``). Persistent, so the record outlives the
/// process; a protocol so a test can keep it in memory.
public protocol KeychainRecoveryLedger: Sendable {
    /// Whether `account` was cleared.
    func isCleared(_ account: String) -> Bool
    /// Records that `account` was cleared.
    func markCleared(_ account: String)
}
