import Foundation

/// A Keychain location that is read and never changed: a place other apps
/// still keep their secrets in, searched as a retired location by a
/// ``RecoveringKeychainLocation`` and left as it is. `set` stores nothing and
/// answers false; `delete` removes nothing and answers true, as there is
/// nothing of this reader's to remove there (the recovering location
/// records the clear in its ``KeychainRecoveryLedger`` instead).
public struct ReadOnlyKeychainLocation: SecretKeychainLocation {

    /// The location read.
    public let base: any SecretKeychainLocation

    public init(_ base: any SecretKeychainLocation) {
        self.base = base
    }

    public func value(forAccount account: String) -> String? {
        base.value(forAccount: account)
    }

    public func read(forAccount account: String) throws -> String? {
        try base.read(forAccount: account)
    }

    @discardableResult
    public func set(_ value: String, forAccount account: String) -> Bool {
        false
    }

    @discardableResult
    public func delete(forAccount account: String) -> Bool {
        true
    }

    public func exists(forAccount account: String) -> Bool {
        base.exists(forAccount: account)
    }
}
