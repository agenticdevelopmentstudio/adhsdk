import Foundation
import os

/// A Keychain location that finds a secret filed where an older build kept
/// it: `current` first, then each of `retired`, newest first. A secret found
/// in a retired location is stored again in `current` and returned; the
/// retired item is left where it is, for any older build that still reads it.
///
/// The one recovery a renamed app needs, wherever its secrets live: the
/// suite's shared secure settings (AI provider keys, the hub session) and an
/// app's own service (ADEmail's mail secrets) both wrap their location in it.
///
/// - **Read:** `current`; on a miss, the newest retired location holding the
///   item, copied into `current`. A second read is answered by `current`.
///   Once an account's retired locations have been searched in this process,
///   they are not searched again: a secret absent everywhere costs one sweep,
///   not one per read. A retired location whose read fails (a locked
///   keychain, a refused prompt) is not a search: the account is searched
///   again on the next read, so a secret is not lost to a passing failure.
/// - **Accounts that go together** (`accountGroups`, such as the hub
///   session's token, its kind and its refresh token) are recovered together,
///   all from the same retired location, and never while `current` already
///   holds one of them, so a session is never pieced together from two.
/// - **Write:** `current` only.
/// - **Delete:** `current` and every retired location (a location other
///   apps still use, wrapped in ``ReadOnlyKeychainLocation``, keeps its
///   item), and the account is marked cleared in `clearedAccounts`, so a
///   secret the user cleared is not recovered again, in this process or,
///   with a persistent ledger, in a later one.
public final class RecoveringKeychainLocation: SecretKeychainLocation, @unchecked Sendable {

    /// Where secrets are kept now.
    public let current: any SecretKeychainLocation

    /// Where they were kept before, newest first.
    public let retired: [any SecretKeychainLocation]

    /// Accounts recovered together.
    public let accountGroups: [[String]]

    /// Accounts the user cleared, never recovered again; nil: only this
    /// process remembers a delete.
    public let clearedAccounts: (any KeychainRecoveryLedger)?

    private let lock = NSLock()
    /// Accounts whose retired locations have been searched.
    private var searched: Set<String> = []

    public init(
        current: any SecretKeychainLocation,
        retired: [any SecretKeychainLocation],
        accountGroups: [[String]] = [],
        clearedAccounts: (any KeychainRecoveryLedger)? = nil
    ) {
        self.current = current
        self.retired = retired
        self.accountGroups = accountGroups
        self.clearedAccounts = clearedAccounts
    }

    public func value(forAccount account: String) -> String? {
        if let value = current.value(forAccount: account) { return value }
        return recover(account)
    }

    public func read(forAccount account: String) throws -> String? {
        if let value = try current.read(forAccount: account) { return value }
        return recover(account)
    }

    @discardableResult
    public func set(_ value: String, forAccount account: String) -> Bool {
        current.set(value, forAccount: account)
    }

    @discardableResult
    public func delete(forAccount account: String) -> Bool {
        var deleted = current.delete(forAccount: account)
        for location in retired {
            deleted = location.delete(forAccount: account) && deleted
        }
        markSearched([account])
        clearedAccounts?.markCleared(account)
        return deleted
    }

    public func exists(forAccount account: String) -> Bool {
        if current.exists(forAccount: account) { return true }
        guard mayRecover(account) else { return false }
        return retired.contains { $0.exists(forAccount: account) }
    }

    // MARK: - Recovery

    /// The accounts recovered with `account`, itself included.
    private func group(of account: String) -> [String] {
        accountGroups.first { $0.contains(account) } ?? [account]
    }

    /// Whether a retired location may still answer for `account`: not yet
    /// searched, never cleared, and no account of its group already in
    /// `current`.
    private func mayRecover(_ account: String) -> Bool {
        guard !lock.withLock({ searched.contains(account) }) else { return false }
        guard clearedAccounts?.isCleared(account) != true else { return false }
        return !group(of: account).contains { $0 != account && current.exists(forAccount: $0) }
    }

    private func markSearched(_ accounts: [String]) {
        lock.withLock { searched.formUnion(accounts) }
    }

    /// Finds `account`'s group in the newest retired location holding any of
    /// it, stores what it holds in `current`, and returns `account`'s value.
    /// A location where any of the group's reads fails is passed over whole
    /// (never half a group from it), and a search that then finds nothing
    /// leaves the account unmarked, so the next read searches again.
    private func recover(_ account: String) -> String? {
        let accounts = group(of: account)
        guard mayRecover(account) else { return nil }
        var readFailed = false
        for location in retired {
            var found: [(String, String)] = []
            var locationFailed = false
            for name in accounts {
                do {
                    if let value = try location.read(forAccount: name) { found.append((name, value)) }
                } catch {
                    locationFailed = true
                    Self.logger.error("""
                        Could not read '\(name, privacy: .public)' in a retired Keychain location: \
                        \(error.localizedDescription, privacy: .public)
                        """)
                }
            }
            if locationFailed {
                readFailed = true
                continue
            }
            guard !found.isEmpty else { continue }
            var stored = true
            for (name, value) in found {
                stored = current.set(value, forAccount: name) && stored
            }
            if stored {
                markSearched(accounts)
                Self.logger.info("Recovered '\(account, privacy: .public)' from a retired Keychain location")
            } else {
                // Not marked searched, so the next read tries again.
                Self.logger.error("Recovered '\(account, privacy: .public)' but could not store it again")
            }
            return found.first { $0.0 == account }?.1
        }
        if !readFailed {
            markSearched(accounts)
        }
        return nil
    }
}

extension RecoveringKeychainLocation: Loggable {
    public static nonisolated let logger = makeLogger()
}
