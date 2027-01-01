import AgenticDeveloperHubSDK
@testable import AgenticDeveloperHubSDKClaudeAccounts
import Foundation

/// A Mac with Claude Code on it, in memory: `~/.claude.json`, Claude Code's
/// keychain item and the saved records. The real sync and the real switch run
/// over it. Claude Code writes the first two apart, and a test says when:
/// between two reads (`afterItemRead`) or while the engine waits (`whileSettling`).
final class FakeMachine: @unchecked Sendable {
    let vault: FakeVault
    let refresher = FakeRefresher()

    private let lock = NSLock()
    private var named: ClaudeLoginIdentity
    private var bytes: Data?
    private var waits = 0
    private var replaced = 0

    /// What happens during each wait, in order; a wait past the last changes nothing.
    var whileSettling: [@Sendable (FakeMachine) -> Void] = []
    /// What happens right after each read of the item, in order.
    var afterItemRead: [@Sendable (FakeMachine) -> Void] = []
    /// When set, `~/.claude.json` can't be written.
    var installFailure: (any Error)?

    /// `names` is the account the file names and `holds` the login in the item.
    init(names email: String, holds login: ClaudeOAuthCredential?, saved: [ClaudeSavedAccount]) {
        named = Self.identity(email)
        bytes = login.map(Self.item)
        vault = FakeVault(saved, log: FakeLog())
    }

    static func identity(_ email: String) -> ClaudeLoginIdentity {
        email.isEmpty ? ClaudeLoginIdentity() : ClaudeLoginIdentity(email: email, uuid: "uuid-\(email)")
    }

    /// The item as Claude Code keeps it, with an MCP server's login beside its own.
    private static func item(_ login: ClaudeOAuthCredential) -> Data {
        // swiftlint:disable:next force_try
        var blob = try! ClaudeCredentialBlob(data: Data(#"{"mcpOAuth":{"server":"kept"}}"#.utf8))
        // swiftlint:disable:next force_try
        try! blob.setOAuth(login)
        // swiftlint:disable:next force_try
        return try! blob.serialized()
    }

    // MARK: - What a test looks at

    var file: String { lock.withLock { named.email } }
    var login: ClaudeOAuthCredential? {
        lock.withLock { bytes }.flatMap { try? ClaudeCredentialBlob(data: $0).oauth() }
    }
    var keepsTheOtherLogins: Bool {
        lock.withLock { bytes }.flatMap { String(bytes: $0, encoding: .utf8) }?.contains(#""server":"kept""#) == true
    }
    var timesWaited: Int { lock.withLock { waits } }
    var timesReplaced: Int { lock.withLock { replaced } }
    var writes: [String] { vault.log?.all.filter { $0.hasPrefix("write") } ?? [] }
    func saved(_ name: String) -> ClaudeOAuthCredential? { vault.account("oauth:\(name)")?.oauth }

    // MARK: - Claude Code's own writes

    func name(_ email: String) { lock.withLock { named = Self.identity(email) } }
    func hold(_ login: ClaudeOAuthCredential) { lock.withLock { bytes = Self.item(login) } }
    /// A logout takes the login and leaves the name.
    func logOut() { lock.withLock { bytes = nil } }

    // MARK: - What the code under test is given

    var access: ClaudeLiveLoginAccess {
        ClaudeLiveLoginAccess(
            profile: { [self] in
                lock.withLock { ClaudeLoginProfile(identity: named, accountBlock: named.isEmpty ? nil : named.email) }
            },
            item: { [self] in
                let read = lock.withLock { bytes }
                if !afterItemRead.isEmpty { afterItemRead.removeFirst()(self) }
                return read
            },
            replaceItem: { [self] new in lock.withLock { bytes = new; replaced += 1 } },
            installAccountBlock: { [self] block in
                if let installFailure { throw installFailure }
                name(block)
            },
            vault: vault, settle: settle)
    }

    var settle: @Sendable () async throws -> Void {
        { [self] in
            lock.withLock { waits += 1 }
            if !whileSettling.isEmpty { whileSettling.removeFirst()(self) }
        }
    }

    var engine: ClaudeAccountEngine {
        FakeAccounts.engine(
            vault: vault, live: ClaudeMachineLogin(access: access), refresher: refresher, settle: settle)
    }

    /// One round's sync: who the file names, then every record, then the sync.
    func sync() async throws -> ClaudeSavedAccount? {
        try await syncReporting().saved?.account
    }

    func syncReporting() async throws -> ClaudeLiveLoginSync {
        let identity = try await access.profile().identity
        return try await ClaudeAccountKeychainStore.syncLiveLogin(
            identity, in: try await vault.all(), through: access)
    }
}
