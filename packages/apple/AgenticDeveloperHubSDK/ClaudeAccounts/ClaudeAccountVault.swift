import AgenticDeveloperHubSDK
import Foundation

/// Where saved accounts are kept. The engine reaches the keychain only through
/// this, so a test hands it a dictionary and never touches a real item.
public protocol ClaudeAccountVault: Sendable {
    /// Every saved credential, with where it is kept.
    func all() async throws -> [ClaudeAccountKeychainStore.Located]
    /// Every saved credential that could be read, and what could not be. The
    /// default is ``all()``, for a vault that is read whole or not at all.
    func contents() async throws -> ClaudeVaultContents
    /// Stores `account` under its item key, replacing whatever was there.
    @discardableResult
    func save(_ account: ClaudeSavedAccount) async throws -> ClaudeKeychainLocation
    /// Removes one saved credential.
    func delete(itemKey: String) async throws
    /// Removes `record` from the place it was read from and nowhere else: an item
    /// of the same key in iCloud Keychain may be another Mac's login. The default
    /// is ``delete(itemKey:)``, for a vault with one place.
    func delete(_ record: ClaudeAccountKeychainStore.Located) async throws
}

extension ClaudeAccountVault {
    public func contents() async throws -> ClaudeVaultContents {
        ClaudeVaultContents(records: try await all())
    }

    public func delete(_ record: ClaudeAccountKeychainStore.Located) async throws {
        try await delete(itemKey: record.itemKey)
    }
}

/// One read of the saved credentials, which may have missed a part of them.
///
/// A record that is here is there to use. One that isn't here is known to be
/// missing only when nothing failed, so whoever concludes something from an
/// absence, or changes a record, asks for ``complete()``.
public struct ClaudeVaultContents: Sendable {
    public let records: [ClaudeAccountKeychainStore.Located]
    /// Why a part was not read, nil when every part was.
    public let failure: (any Error)?

    public init(records: [ClaudeAccountKeychainStore.Located], failure: (any Error)? = nil) {
        self.records = records
        self.failure = failure
    }

    /// The records, when they are all of them; the failure otherwise.
    public func complete() throws -> [ClaudeAccountKeychainStore.Located] {
        if let failure { throw failure }
        return records
    }

    /// The first record `matches` picks. When none does and a part was not
    /// read, the failure, because the record may be in that part.
    public func first(
        where matches: (ClaudeAccountKeychainStore.Located) -> Bool
    ) throws -> ClaudeAccountKeychainStore.Located? {
        if let record = records.first(where: matches) { return record }
        return try complete().first(where: matches)
    }
}

/// The keychain itself: `ClaudeAccountKeychainStore`, the store the app has
/// always used.
public struct ClaudeKeychainVault: ClaudeAccountVault {
    public init() {}

    public func all() async throws -> [ClaudeAccountKeychainStore.Located] {
        try await ClaudeAccountKeychainStore.all()
    }

    public func contents() async throws -> ClaudeVaultContents {
        await ClaudeAccountKeychainStore.contents()
    }

    @discardableResult
    public func save(_ account: ClaudeSavedAccount) async throws -> ClaudeKeychainLocation {
        try await ClaudeAccountKeychainStore.save(account)
    }

    public func delete(itemKey: String) async throws {
        try await ClaudeAccountKeychainStore.delete(itemKey: itemKey)
    }

    public func delete(_ record: ClaudeAccountKeychainStore.Located) async throws {
        try await ClaudeKeychain.delete(
            service: ClaudeKeychain.savedAccountsService, account: record.itemKey, location: record.location)
    }
}

/// What a sync of Claude Code's login with the saved records did to them.
///
/// The sync deletes a second copy of a login it finds under no account's name. A
/// caller that goes on with the records it read takes ``applied(to:)`` first: a
/// deleted login pushed on, or a rotation stored back under it, makes the second
/// copy again.
public struct ClaudeLiveLoginSync: Sendable {
    /// The record of the account logged in, as now stored. Nil when there is no
    /// live login, no record to update, or doubt.
    public let saved: ClaudeAccountKeychainStore.Located?
    /// The records that were deleted.
    public let removed: [ClaudeAccountKeychainStore.Located]

    public init(
        saved: ClaudeAccountKeychainStore.Located?, removed: [ClaudeAccountKeychainStore.Located] = []
    ) {
        self.saved = saved
        self.removed = removed
    }

    /// `located`, the records the sync was given, without the deleted ones and
    /// with ``saved`` in its place: the record of its name and kind, since an item
    /// under a bare name can hold a login and a setup token at one address.
    public func applied(
        to located: [ClaudeAccountKeychainStore.Located]
    ) -> [ClaudeAccountKeychainStore.Located] {
        located
            .filter { record in
                !removed.contains { $0.itemKey == record.itemKey && $0.location == record.location }
            }
            .map { record in
                guard let saved, saved.account.itemKey == record.account.itemKey else { return record }
                return saved
            }
    }
}

/// The machine-wide Claude Code login: who `~/.claude.json` names, the
/// credential in Claude Code's own keychain item, and the switch that replaces
/// both together.
public protocol ClaudeLiveLogin: Sendable {
    /// The identity `~/.claude.json` names right now.
    func identity() -> ClaudeLoginIdentity
    /// The login in Claude Code's keychain item, nil when there is none.
    func credential() async throws -> ClaudeOAuthCredential?
    /// The profile block `~/.claude.json` holds for the current account.
    func accountBlock() -> String?
    /// Both of those from one read, for a caller about to act on them. Throws
    /// when `~/.claude.json` is there and can't be read: that is not the same as
    /// nobody being logged in. The default pairs the two above.
    func profile() async throws -> ClaudeLoginProfile
    /// Installs `oauth` and `accountBlock` as the machine-wide login, after
    /// filing the outgoing login's current pair into its saved record.
    func switchLogin(
        from outgoing: ClaudeLoginIdentity, in located: [ClaudeAccountKeychainStore.Located],
        to oauth: ClaudeOAuthCredential, accountBlock: String
    ) async throws
    /// ``switchLogin(from:in:to:accountBlock:)`` when Claude Code's item was shown
    /// to hold the login saved as `holder`, another account than the file names. If
    /// it has moved on to one no record holds, it is not to be filed as the named
    /// account's: ``ClaudeLiveLoginError/switchLoginMoved(holder:named:isNamedSaved:)``.
    /// The default looks once and then calls the other.
    func switchLogin(
        from outgoing: ClaudeLoginIdentity, heldBy holder: String?,
        in located: [ClaudeAccountKeychainStore.Located], to oauth: ClaudeOAuthCredential, accountBlock: String
    ) async throws
}

extension ClaudeLiveLogin {
    public func switchLogin(
        from outgoing: ClaudeLoginIdentity, heldBy holder: String?,
        in located: [ClaudeAccountKeychainStore.Located], to oauth: ClaudeOAuthCredential, accountBlock: String
    ) async throws {
        if let holder, let live = try await credential(),
           !located.contains(where: { $0.account.oauth?.sharesToken(with: live) == true }) {
            throw ClaudeLiveLoginError.switchLoginMoved(from: holder, naming: outgoing, among: located)
        }
        try await switchLogin(from: outgoing, in: located, to: oauth, accountBlock: accountBlock)
    }

    public func profile() async throws -> ClaudeLoginProfile {
        ClaudeLoginProfile(identity: identity(), accountBlock: accountBlock())
    }
}

/// This Mac's real Claude Code login.
public struct ClaudeMachineLogin: ClaudeLiveLogin {
    private let access: ClaudeLiveLoginAccess

    public init() { self.init(access: .live) }

    init(access: ClaudeLiveLoginAccess) { self.access = access }

    public func identity() -> ClaudeLoginIdentity { ClaudeLoginIdentity.current() }

    public func credential() async throws -> ClaudeOAuthCredential? {
        try await ClaudeAccountKeychainStore.currentLogin(through: access)
    }

    public func accountBlock() -> String? { ClaudeLoginIdentity.currentAccountBlock() }

    public func profile() async throws -> ClaudeLoginProfile { try await access.profile() }

    public func switchLogin(
        from outgoing: ClaudeLoginIdentity, in located: [ClaudeAccountKeychainStore.Located],
        to oauth: ClaudeOAuthCredential, accountBlock: String
    ) async throws {
        try await switchLogin(
            from: outgoing, heldBy: nil, in: located, to: oauth, accountBlock: accountBlock)
    }

    public func switchLogin(
        from outgoing: ClaudeLoginIdentity, heldBy holder: String?,
        in located: [ClaudeAccountKeychainStore.Located], to oauth: ClaudeOAuthCredential, accountBlock: String
    ) async throws {
        try await ClaudeAccountKeychainStore.switchLiveLogin(
            from: outgoing, heldBy: holder, in: located, to: oauth, accountBlock: accountBlock,
            through: access)
    }
}

/// Exchanges a saved login's refresh token for a fresh pair. A test counts the
/// calls instead of spending a real token.
public protocol ClaudeCredentialRefresher: Sendable {
    /// Throws `ClaudeOAuthRefreshError` the way `ClaudeTokenRefresher` does.
    func refresh(_ credential: ClaudeOAuthCredential, now: Date) async throws -> ClaudeOAuthCredential
}

/// Anthropic's token endpoint, through `ClaudeTokenRefresher`.
public struct ClaudeOAuthRefresher: ClaudeCredentialRefresher {
    public init() {}

    public func refresh(_ credential: ClaudeOAuthCredential, now: Date) async throws -> ClaudeOAuthCredential {
        try await ClaudeTokenRefresher.refresh(credential, now: now)
    }
}
