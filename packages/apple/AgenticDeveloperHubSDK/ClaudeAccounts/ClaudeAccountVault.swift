import AgenticDeveloperHubSDKCore
import Foundation

/// Where saved accounts are kept. The engine reaches the keychain only through
/// this, so a test hands it a dictionary and never touches a real item.
public protocol ClaudeAccountVault: Sendable {
    /// Every saved credential, with where it is kept.
    func all() async throws -> [ClaudeAccountKeychainStore.Located]
    /// Stores `account` under its item key, replacing whatever was there.
    @discardableResult
    func save(_ account: ClaudeSavedAccount) async throws -> ClaudeKeychainLocation
    /// Removes one saved credential.
    func delete(itemKey: String) async throws
}

/// The keychain itself: `ClaudeAccountKeychainStore`, the store the app has
/// always used.
public struct ClaudeKeychainVault: ClaudeAccountVault {
    public init() {}

    public func all() async throws -> [ClaudeAccountKeychainStore.Located] {
        try await ClaudeAccountKeychainStore.all()
    }

    @discardableResult
    public func save(_ account: ClaudeSavedAccount) async throws -> ClaudeKeychainLocation {
        try await ClaudeAccountKeychainStore.save(account)
    }

    public func delete(itemKey: String) async throws {
        try await ClaudeAccountKeychainStore.delete(itemKey: itemKey)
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
    /// Installs `oauth` and `accountBlock` as the machine-wide login, after
    /// filing the outgoing login's current pair into its saved record.
    func switchLogin(
        from outgoing: ClaudeLoginIdentity, in located: [ClaudeAccountKeychainStore.Located],
        to oauth: ClaudeOAuthCredential, accountBlock: String
    ) async throws
}

/// This Mac's real Claude Code login.
public struct ClaudeMachineLogin: ClaudeLiveLogin {
    public init() {}

    public func identity() -> ClaudeLoginIdentity { ClaudeLoginIdentity.current() }

    public func credential() async throws -> ClaudeOAuthCredential? {
        try await ClaudeAccountKeychainStore.currentLogin()
    }

    public func accountBlock() -> String? { ClaudeLoginIdentity.currentAccountBlock() }

    public func switchLogin(
        from outgoing: ClaudeLoginIdentity, in located: [ClaudeAccountKeychainStore.Located],
        to oauth: ClaudeOAuthCredential, accountBlock: String
    ) async throws {
        try await ClaudeAccountKeychainStore.switchLiveLogin(
            from: outgoing, in: located, to: oauth, accountBlock: accountBlock)
    }
}

/// Exchanges a saved login's refresh token for a fresh pair. A test counts the
/// calls instead of spending a real token.
public protocol ClaudeCredentialRefresher: Sendable {
    /// Throws ``ClaudeOAuthRefreshError`` the way ``ClaudeTokenRefresher`` does.
    func refresh(_ credential: ClaudeOAuthCredential, now: Date) async throws -> ClaudeOAuthCredential
}

/// Anthropic's token endpoint, through ``ClaudeTokenRefresher``.
public struct ClaudeOAuthRefresher: ClaudeCredentialRefresher {
    public init() {}

    public func refresh(_ credential: ClaudeOAuthCredential, now: Date) async throws -> ClaudeOAuthCredential {
        try await ClaudeTokenRefresher.refresh(credential, now: now)
    }
}
