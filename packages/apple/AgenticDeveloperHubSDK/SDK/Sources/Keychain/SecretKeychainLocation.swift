import Foundation

/// One place in the Keychain that keeps secrets by account: a service, in an
/// access group or the login keychain. Get, set, delete and probe one item.
///
/// A protocol so a caller can be handed a location from outside (a test an
/// in-memory one) and so one location can stand for several
/// (``RecoveringKeychainLocation``).
public protocol SecretKeychainLocation: Sendable {
    /// The item for `account`, or nil when there is none (or it cannot be read).
    func value(forAccount account: String) -> String?
    /// Like ``value(forAccount:)``, but a Keychain failure other than "not
    /// found" (a locked keychain, a refused prompt) throws instead of reading
    /// as an absent secret.
    func read(forAccount account: String) throws -> String?
    /// Stores `value` for `account`, replacing any value there.
    @discardableResult func set(_ value: String, forAccount account: String) -> Bool
    /// Removes the item for `account`; true when it is gone (or was never there).
    @discardableResult func delete(forAccount account: String) -> Bool
    /// Whether an item for `account` is stored. Reads no secret.
    func exists(forAccount account: String) -> Bool
}

extension SecretKeychainLocation {
    /// A location that cannot tell a failure from an absence reads through
    /// ``value(forAccount:)``.
    public func read(forAccount account: String) throws -> String? {
        value(forAccount: account)
    }
}
