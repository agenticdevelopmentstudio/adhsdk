@testable import AgenticDeveloperHubSDKClaudeAccounts
import AgenticDeveloperHubSDKCore
import Foundation

// Fakes for everything the engine reaches, so no test touches a keychain item,
// the machine-wide login, the token endpoint or the real lock file. Each one
// records what was asked of it, in order, into an optional shared ``FakeLog``
// so a test can check the order of reads, refreshes, writes and lock events
// across fakes.

/// One ordered record of what the fakes saw.
final class FakeLog: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String] = []

    func append(_ entry: String) { lock.withLock { entries.append(entry) } }
    var all: [String] { lock.withLock { entries } }
}

/// A dictionary of saved records by item key.
final class FakeVault: ClaudeAccountVault, @unchecked Sendable {
    private let lock = NSLock()
    private var records: [String: ClaudeAccountKeychainStore.Located] = [:]
    private var order: [String] = []
    let log: FakeLog?
    /// When set, every call throws it.
    var failure: Error?
    /// When set, `save` alone throws it (reads and deletes still work).
    var saveFailure: Error?
    /// When set, the records read are not all of them, and this is why.
    var partialFailure: Error?
    /// How many saves succeed before `saveFailure` applies.
    var savesBeforeFailure = 0
    /// Changes a record on its way in, as a store that loses a field would.
    var rewrite: (@Sendable (ClaudeSavedAccount) -> ClaudeSavedAccount)?
    /// Called at the start of each `all()` with its number, from 1, so a test can
    /// change something between two reads.
    var onRead: (@Sendable (Int) -> Void)?
    private var reads = 0

    init(_ accounts: [ClaudeSavedAccount] = [], log: FakeLog? = nil) {
        self.log = log
        for account in accounts { put(account) }
    }

    private func put(_ account: ClaudeSavedAccount) {
        let key = account.itemKey
        lock.withLock {
            if records[key] == nil { order.append(key) }
            records[key] = .init(
                account: account, location: ClaudeKeychainLocation.home(of: account.kind), itemKey: key)
        }
    }

    var saved: [ClaudeSavedAccount] { lock.withLock { order.compactMap { records[$0]?.account } } }
    func account(_ itemKey: String) -> ClaudeSavedAccount? { lock.withLock { records[itemKey]?.account } }

    func all() async throws -> [ClaudeAccountKeychainStore.Located] {
        log?.append("read")
        onRead?(lock.withLock { reads += 1; return reads })
        if let failure { throw failure }
        return lock.withLock { order.compactMap { records[$0] } }
    }

    func contents() async throws -> ClaudeVaultContents {
        ClaudeVaultContents(records: try await all(), failure: partialFailure)
    }

    @discardableResult
    func save(_ account: ClaudeSavedAccount) async throws -> ClaudeKeychainLocation {
        log?.append("write \(account.itemKey)")
        if let failure { throw failure }
        if let saveFailure {
            guard savesBeforeFailure > 0 else { throw saveFailure }
            savesBeforeFailure -= 1
        }
        put(rewrite?(account) ?? account)
        return ClaudeKeychainLocation.home(of: account.kind)
    }

    func delete(itemKey: String) async throws {
        log?.append("delete \(itemKey)")
        if let failure { throw failure }
        lock.withLock {
            records[itemKey] = nil
            order.removeAll { $0 == itemKey }
        }
    }
}

/// A machine-wide login held in memory. `switchLogin` swaps the identity.
final class FakeLiveLogin: ClaudeLiveLogin, @unchecked Sendable {
    private let lock = NSLock()
    private var current: ClaudeLoginIdentity
    private var login: ClaudeOAuthCredential?
    private var block: String?
    let log: FakeLog?
    private(set) var switches: [(to: ClaudeOAuthCredential, accountBlock: String)] = []
    /// Who each switch filed the outgoing login under.
    private(set) var outgoing: [ClaudeLoginIdentity] = []
    /// When set, `~/.claude.json` is there and can't be read: `profile` throws
    /// it, and the cheap reads answer that nobody is named.
    var profileFailure: Error?
    /// When set, reading the live login's credential throws it.
    var credentialFailure: Error?

    init(
        identity: ClaudeLoginIdentity = ClaudeLoginIdentity(), credential: ClaudeOAuthCredential? = nil,
        accountBlock: String? = nil, log: FakeLog? = nil
    ) {
        current = identity
        login = credential
        block = accountBlock
        self.log = log
    }

    var switchCount: Int { lock.withLock { switches.count } }

    func identity() -> ClaudeLoginIdentity {
        profileFailure == nil ? lock.withLock { current } : ClaudeLoginIdentity()
    }
    func profile() async throws -> ClaudeLoginProfile {
        if let profileFailure { throw profileFailure }
        return ClaudeLoginProfile(identity: identity(), accountBlock: accountBlock())
    }
    func credential() async throws -> ClaudeOAuthCredential? {
        if let credentialFailure { throw credentialFailure }
        return lock.withLock { login }
    }

    /// Another process's switch: this Mac is now logged in as someone else.
    func become(_ identity: ClaudeLoginIdentity, credential: ClaudeOAuthCredential) {
        lock.withLock {
            current = identity
            login = credential
        }
    }
    func accountBlock() -> String? { lock.withLock { block } }

    func switchLogin(
        from outgoing: ClaudeLoginIdentity, in located: [ClaudeAccountKeychainStore.Located],
        to oauth: ClaudeOAuthCredential, accountBlock: String
    ) async throws {
        log?.append("switch")
        lock.withLock {
            switches.append((oauth, accountBlock))
            self.outgoing.append(outgoing)
            login = oauth
            block = accountBlock
            // The fake's block is the new account's email, so the identity follows it.
            current = ClaudeLoginIdentity(email: accountBlock, uuid: "")
        }
    }
}

/// Counts refreshes instead of spending a token. Each call returns a fresh
/// pair expiring `lifetime` seconds after `now`, or throws `failure`.
final class FakeRefresher: ClaudeCredentialRefresher, @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    let lifetime: TimeInterval
    let log: FakeLog?
    var failure: Error?
    /// How long each call takes, so a test can hold a refresh open.
    var delay: Duration?
    /// What else happens on this Mac while a call runs.
    var during: (@Sendable () -> Void)?

    init(lifetime: TimeInterval = 8 * 3600, failure: Error? = nil, log: FakeLog? = nil) {
        self.lifetime = lifetime
        self.failure = failure
        self.log = log
    }

    var calls: Int { lock.withLock { count } }

    func refresh(_ credential: ClaudeOAuthCredential, now: Date) async throws -> ClaudeOAuthCredential {
        let call = lock.withLock { count += 1; return count }
        log?.append("refresh")
        if let delay { try await Task.sleep(for: delay) }
        during?()
        if let failure { throw failure }
        return ClaudeOAuthCredential(
            accessToken: "access-\(call)", refreshToken: "refresh-\(call)",
            expiresAt: (now.timeIntervalSince1970 + lifetime) * 1000)
    }
}

/// An in-process lock: one holder at a time, waiters queue, a deadline throws
/// ``ClaudeCredentialLockError/timedOut(path:waited:)``. Logs `lock` and
/// `unlock`, and can be held from outside to make the engine wait. Re-entrant
/// like the real one: a body nested in this task's current hold runs at once
/// (and logs nothing), so an engine operation that calls another under the
/// lock doesn't wait on itself.
final class FakeLock: ClaudeCredentialLocking, @unchecked Sendable {
    static let path = "/fake/credentials.lock"
    private let state = NSLock()
    private var held = false
    private var holder: UUID?
    private var acquisitions = 0
    let log: FakeLog?

    /// The holds the current task is running inside.
    @TaskLocal private static var holds: Set<UUID> = []

    init(log: FakeLog? = nil) { self.log = log }

    var timesTaken: Int { state.withLock { acquisitions } }
    var isHeld: Bool { state.withLock { held } }

    /// Takes the lock for the caller (a stand-in for another process).
    func hold() { state.withLock { held = true; holder = nil } }
    func release() { state.withLock { held = false; holder = nil } }

    func withLock<T: Sendable>(timeout: Duration, _ body: @Sendable () async throws -> T) async throws -> T {
        let holds = Self.holds
        if state.withLock({ held && holder.map(holds.contains) == true }) { return try await body() }
        let token = UUID()
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while !state.withLock({ held ? false : { held = true; holder = token; acquisitions += 1; return true }() }) {
            if ContinuousClock.now >= deadline {
                throw ClaudeCredentialLockError.timedOut(path: Self.path, waited: timeout)
            }
            try await Task.sleep(for: .milliseconds(5))
        }
        log?.append("lock")
        defer {
            log?.append("unlock")
            release()
        }
        return try await Self.$holds.withValue(holds.union([token])) { try await body() }
    }
}

/// Building blocks for saved records.
enum FakeAccounts {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// A saved login whose access token expires `expiresIn` seconds after `now`.
    static func login(
        _ name: String, expiresIn: TimeInterval? = 3600, uuid: String = "", block: String? = nil,
        unattended: Bool = false
    ) -> ClaudeSavedAccount {
        ClaudeSavedAccount(
            name: name, kind: .oauth, addedAt: now.timeIntervalSince1970 - 86_400, identity: name,
            accountUUID: uuid,
            oauth: ClaudeOAuthCredential(
                accessToken: "access-\(name)", refreshToken: "refresh-\(name)",
                expiresAt: expiresIn.map { (now.timeIntervalSince1970 + $0) * 1000 }),
            configAccount: block ?? name, unattended: unattended)
    }

    static func setupToken(
        _ name: String, token: String? = nil, unattended: Bool = false
    ) -> ClaudeSavedAccount {
        ClaudeSavedAccount(
            name: name, kind: .longLived, addedAt: now.timeIntervalSince1970 - 86_400,
            longLivedToken: token ?? "setup-\(name)", unattended: unattended)
    }

    /// An engine over the given fakes, its clock fixed at `now`. Waiting for a
    /// login to settle takes no time.
    static func engine(
        vault: FakeVault, live: any ClaudeLiveLogin = FakeLiveLogin(), refresher: FakeRefresher = FakeRefresher(),
        lock: FakeLock = FakeLock(), lockTimeout: Duration = .seconds(5), now: Date = FakeAccounts.now,
        settle: @escaping @Sendable () async throws -> Void = {}
    ) -> ClaudeAccountEngine {
        ClaudeAccountEngine(
            vault: vault, liveLogin: live, refresher: refresher, lock: lock, lockTimeout: lockTimeout,
            now: { now }, settle: settle)
    }
}
