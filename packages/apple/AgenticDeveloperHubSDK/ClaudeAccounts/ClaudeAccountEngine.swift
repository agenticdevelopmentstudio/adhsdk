import AgenticDeveloperHubSDK
import Foundation
import os

/// How a switch ended.
public enum ClaudeSwitchOutcome: Sendable, Equatable {
    /// The account asked for was already the machine-wide login; nothing changed.
    case alreadyCurrent
    /// The account asked for is now the machine-wide login.
    case switched
}

/// What ``ClaudeAccountEngine/token(itemKey:minimumLifetime:requiringMark:)`` found.
public enum ClaudeTokenAnswer: Sendable, Equatable {
    /// A bearer token with at least the asked lifetime left.
    case token(String)
    /// The item is the machine-wide login, whose token is never handed out.
    case machineLogin
    /// The item may be the machine-wide login and it can't be told whether it
    /// is, so its token was neither handed out nor refreshed.
    case currentLoginUnknown
    /// The caller asked for a marked record and this one is not marked.
    case notMarked
    /// No saved item has that key.
    case noSuchItem
    /// The item is saved but could not be brought to the asked lifetime: its
    /// refresh failed, or it holds no token.
    case unavailable
    /// The credentials lock was not taken (another process held it past the
    /// deadline, or its file could not be opened), so nothing was read or
    /// refreshed. The message is the lock error's, naming the lock.
    case lockUnavailable(String)
}

/// A token answer, and what its caller has to pass on about it.
public struct ClaudeTokenResult: Sendable, Equatable {
    public let answer: ClaudeTokenAnswer
    /// The token is from a refresh whose new pair could not be stored. The token
    /// works; the saved login no longer does, because its refresh token is spent.
    public let isUnstored: Bool

    public init(answer: ClaudeTokenAnswer, isUnstored: Bool = false) {
        self.answer = answer
        self.isUnstored = isUnstored
    }
}

/// What ``ClaudeAccountEngine/refreshReporting(itemKey:ensuringLifetime:)``
/// did, so a reply can say whether a refresh actually ran.
public enum ClaudeRefreshOutcome: Sendable, Equatable {
    /// The token endpoint was called and returned a fresh pair. `stored` is
    /// false when writing it to the keychain failed (the pair is still
    /// returned: the old refresh token is spent).
    case refreshed(stored: Bool)
    /// The access token already had the asked lifetime: `secondsLeft` of it.
    case alreadyFresh(secondsLeft: TimeInterval)
    /// A login that doesn't record when it expires; nothing was refreshed.
    case unknownExpiry
    /// A `claude setup-token` token, which never needs refreshing.
    case setupToken
}

/// The record saving the machine-wide login wrote, and whether it was there
/// before.
public struct ClaudeSaveLoginResult: Sendable, Equatable {
    public let account: ClaudeSavedAccount
    /// The login already had a saved record, which the save updated.
    public let wasSaved: Bool
}

/// Whether a saved record is the login Claude Code uses on this Mac.
public enum ClaudeMachineLoginMatch: Sendable, Equatable {
    /// `~/.claude.json` names the record's account.
    case named
    /// The record holds the same token as Claude Code's own login, which this is.
    case sameToken(ClaudeOAuthCredential)
    /// It is not the machine-wide login: another account is, or nobody is
    /// logged in, or the record is a setup token.
    case notCurrent
    /// Claude Code may be using this login. Nothing may spend its refresh token.
    case unknown
}

/// The record a refresh left behind, and what the refresh did.
public struct ClaudeRefreshResult: Sendable, Equatable {
    public let account: ClaudeSavedAccount
    public let outcome: ClaudeRefreshOutcome

    public init(account: ClaudeSavedAccount, outcome: ClaudeRefreshOutcome) {
        self.account = account
        self.outcome = outcome
    }
}

/// Saved Claude accounts, for any process: the app, stenographerd, `steno` and
/// `claude-accounts` all run this same code.
///
/// No UI and no main actor. Everything it touches comes in through its init —
/// the keychain (``ClaudeAccountVault``), the machine-wide login
/// (``ClaudeLiveLogin``), the token endpoint (``ClaudeCredentialRefresher``) and
/// the cross-process lock (``ClaudeCredentialLocking``) — so a test runs it
/// against fakes and never reaches a real account.
///
/// **Every operation holds the lock from its read to its write**: a switch, a
/// refresh, saving a token or the login, forgetting, and the reads too, since
/// reading the saved store can move records (see `listing()`). A saved login's
/// refresh token is single use; two processes that each read, refresh and
/// write it back leave one of them holding a spent token. Under the lock a
/// refresh re-reads the record first, so a waiter that finds another process
/// already renewed it uses that renewal instead of spending another.
public struct ClaudeAccountEngine: Sendable {

    /// Renews a saved login before a switch installs it. The app passes its
    /// host's renewer; nil renews through the engine's own refresher.
    ///
    /// **A renewer must never take the credentials lock.** It runs while the
    /// switch holds that lock, and the caller may be this process or another.
    /// The lock is re-entrant only within the switch's own task tree, so a
    /// renewer served by another process (stenographerd renewing for the app)
    /// that took it would wait on the switch that is waiting on it, until one
    /// of them timed out and the switch failed. Renew without the lock: the
    /// switch already holds it for the whole read-renew-write.
    public typealias Renewer = @Sendable (ClaudeOAuthCredential) async -> ClaudeLoginRenewal

    public let vault: any ClaudeAccountVault
    public let liveLogin: any ClaudeLiveLogin
    public let refresher: any ClaudeCredentialRefresher
    public let lock: any ClaudeCredentialLocking
    public let lockTimeout: Duration
    public let now: @Sendable () -> Date
    /// Waits for a login that is being written to land (``settle()``), so a test
    /// that changes it meanwhile never sleeps.
    let settled: @Sendable () async throws -> Void

    /// How long Claude Code gets to finish writing a login it has half written:
    /// its keychain item and `~/.claude.json` are two writes. Waited out only
    /// for a token no saved record of the named account holds.
    public static func settle() async throws { try await Task.sleep(for: .seconds(2)) }

    public init(
        vault: any ClaudeAccountVault = ClaudeKeychainVault(),
        liveLogin: any ClaudeLiveLogin = ClaudeMachineLogin(),
        refresher: any ClaudeCredentialRefresher = ClaudeOAuthRefresher(),
        lock: any ClaudeCredentialLocking = ClaudeCredentialLock(),
        lockTimeout: Duration = .seconds(30),
        now: @escaping @Sendable () -> Date = { Date() },
        settle: @escaping @Sendable () async throws -> Void = ClaudeAccountEngine.settle
    ) {
        self.vault = vault
        self.liveLogin = liveLogin
        self.refresher = refresher
        self.lock = lock
        self.lockTimeout = lockTimeout
        self.now = now
        settled = settle
    }

    // MARK: - Reading

    // Reads take the lock too. Reading the vault is not a pure read: it settles
    // records into their home keychain location and splits legacy items, both
    // writes. Unlocked, that write can put back a copy read before another
    // process's refresh and overwrite the fresh pair with a spent one. Every
    // read of the vault in the engine therefore runs inside `lock.withLock`.
    //
    // A read can also be partial, when one keychain location refused. A record
    // that was read is used; a record's absence counts, and a record is
    // changed, only when every part was read (`ClaudeVaultContents`).

    /// Every saved account, each marked when it is the machine-wide login.
    /// Never refreshes, so listing cannot spend a refresh token.
    ///
    /// Lists what could be read, and says so in the listing's `readFailure`
    /// when that is not everything: a window draws the accounts it can. When it
    /// could not be read who is logged in, `currentLoginFailure` says that.
    public func listing() async throws -> ClaudeAccountListing {
        try await lock.withLock(timeout: lockTimeout) {
            let contents = try await vault.contents()
            var current = ClaudeLoginIdentity()
            var currentLoginFailure: (any Error)?
            do {
                current = try await liveLogin.profile().identity
            } catch {
                currentLoginFailure = error
            }
            return ClaudeAccountListing(
                accounts: contents.records.map {
                    ClaudeAccountRecord($0, isCurrentLogin: $0.account.isLogin(of: current))
                },
                currentLogin: .init(email: current.email, uuid: current.uuid), readFailure: contents.failure,
                currentLoginFailure: currentLoginFailure)
        }
    }

    /// ``listing()`` when it is every saved account, and the failure when it is
    /// not: for an answer that says something about all of them. Not knowing who
    /// is logged in is no such failure, and stays in `currentLoginFailure`.
    public func completeListing() async throws -> ClaudeAccountListing {
        let listing = try await listing()
        if let failure = listing.readFailure { throw failure }
        return listing
    }

    /// The token one saved item holds, for someone who asked to see it.
    public func revealToken(itemKey: String) async throws -> String? {
        try await lock.withLock(timeout: lockTimeout) {
            try await vault.contents().first { $0.itemKey == itemKey }?.account.revealableToken
        }
    }

    /// The name of the saved account whose own token is `token`, or nil when
    /// none holds it: a login's current access token or a setup token. A
    /// login's earlier access tokens are not kept, so one handed out before
    /// its last refresh is no longer recognized.
    ///
    /// Compares the tokens themselves, in this process: a fingerprints file
    /// exists only so a process that cannot read the keychain can ask.
    public func accountName(holdingToken token: String) async throws -> String? {
        guard !token.isEmpty else { return nil }
        return try await lock.withLock(timeout: lockTimeout) {
            try await vault.contents().first { $0.account.revealableToken == token }?.account.name
        }
    }

    // MARK: - The machine-wide login

    /// Whether `account` is the login Claude Code uses on this Mac.
    ///
    /// **The one answer to that question for anything that would spend or hand
    /// out a saved login.** The two can hold the same single-use refresh token,
    /// and whoever spends it second is signed out. The name alone is not enough:
    /// `~/.claude.json` can name nobody, or be half written, while Claude Code is
    /// logged in, and a record saved then carries no account to compare. So the
    /// tokens are compared too, and doubt is `.unknown`, never `.notCurrent`.
    ///
    /// Reads Claude Code's item, one run of `security`, so nothing that draws
    /// asks this. Ask it under the same hold of the lock as what you do next.
    public func machineLoginMatch(_ account: ClaudeSavedAccount) async -> ClaudeMachineLoginMatch {
        guard account.kind == .oauth else { return .notCurrent }
        return await machineLoginMatch(account, identity: (try? await liveLogin.profile())?.identity)
    }

    /// The same, for a caller that has read who is logged in; nil when that
    /// could not be read.
    private func machineLoginMatch(
        _ account: ClaudeSavedAccount, identity: ClaudeLoginIdentity?
    ) async -> ClaudeMachineLoginMatch {
        let named = identity ?? ClaudeLoginIdentity()
        if account.isLogin(of: named) { return .named }
        do {
            guard let live = try await liveLogin.credential() else { return .notCurrent }
            if account.oauth?.sharesToken(with: live) == true { return .sameToken(live) }
            return named.isEmpty ? .unknown : .notCurrent
        } catch {
            Self.logger.error("""
                accounts: couldn't read Claude Code's login to compare with \(account.itemKey, privacy: .public): \
                \(error.localizedDescription, privacy: .public)
                """)
            // Whoever the file names: it may be the half of a login that was
            // written last, and the token that would show it can't be read.
            return .unknown
        }
    }

    /// Whose the login in Claude Code's item is, for an operation about to file
    /// it or write over it. `records` must be every saved record.
    private func claim(
        on login: ClaudeOAuthCredential, naming expected: ClaudeLoginIdentity? = nil,
        among records: [ClaudeAccountKeychainStore.Located]
    ) async throws -> ClaudeLiveLoginClaim {
        try await ClaudeLiveLoginClaim(
            on: .init(login: login), naming: expected, among: records,
            from: .init(
                profile: liveLogin.profile,
                item: { [liveLogin] in try await liveLogin.credential().map { .init(login: $0) } },
                settle: settled))
    }

    // MARK: - Writing

    /// Stores a `claude setup-token` token under `name`, replacing a setup token
    /// already saved for it. A login saved under the same name is a separate
    /// record and stays as it was.
    ///
    /// Another token clears the record's mark: anything can call this, and the
    /// owner marked the token that was there.
    @discardableResult
    public func saveToken(name: String, token: String) async throws -> ClaudeSavedAccount {
        try await lock.withLock(timeout: lockTimeout) {
            let current = liveLogin.identity()
            var account = try await vault.contents().complete()
                .first { $0.account.name == name && $0.account.kind == .longLived }?.account
                ?? ClaudeSavedAccount(name: name, kind: .longLived)
            if account.longLivedToken != token { account.unattended = false }
            account.longLivedToken = token
            if account.identity.isEmpty, current.displayName == name {
                account.identity = current.email
                account.accountUUID = current.uuid
            }
            try await vault.save(account)
            return account
        }
    }

    /// Copies the machine-wide login into the saved store, under the name the
    /// account itself reports. A setup token under the same name stays as it was.
    ///
    /// Holds the lock from reading Claude Code's login to the write, so a
    /// switch in another process can't change the login between the identity
    /// read and the credential read and have one account's pair filed under
    /// another's record.
    ///
    /// `holder` is for a caller trying one save again: the saved account an
    /// earlier try showed the login to be (`anotherAccounts`).
    @discardableResult
    public func saveLogin(heldBy holder: String? = nil) async throws -> ClaudeSavedAccount {
        try await saveLoginReporting(heldBy: holder).account
    }

    /// ``saveLogin()``, saying whether the login was saved before. Decided from
    /// the read the write is based on, under the one hold of the lock; a setup
    /// token under the same name is another credential and doesn't count.
    ///
    /// The record keeps its mark only when the login is shown to be the same
    /// account's, by an equal uuid. Either uuid missing shows nothing.
    ///
    /// The record is filed under this Mac's user name only when
    /// `~/.claude.json` names nobody. A file that can't be read fails the save.
    ///
    /// Whose the login is comes from ``ClaudeLiveLoginClaim``. One that another
    /// record holds is refused, and so is one that would replace a login it is
    /// not shown to follow: a newer one, or any when nobody is named
    /// (``ClaudeLiveLoginError``). A login that lands while this looks is the one
    /// saved, under its own name, so an autosave set off by the first of Claude
    /// Code's two writes gets both.
    ///
    /// So is one whose name another account's login is saved under, by uuid
    /// (`savedForAnotherAccount`): a name has room for one login, and that one's
    /// refresh token may exist nowhere else. A copy saved while nobody was named
    /// is deleted once the login is stored under its account.
    ///
    /// With `holder`, the account an earlier try showed the login to be, one that
    /// no record holds any more is refused (`anothersLoginMoved`): that account's
    /// login was refreshed, or a new one came in, and nothing says which.
    public func saveLoginReporting(heldBy holder: String? = nil) async throws -> ClaudeSaveLoginResult {
        try await lock.withLock(timeout: lockTimeout) {
            let records = try await vault.contents().complete()
            guard let live = try await liveLogin.credential() else { throw ClaudeCredentialBlobError.noLogin }
            let claim = try await claim(on: live, among: records)
            let profile = claim.profile
            let current = profile.identity
            if case .another(let holder) = claim.owner {
                throw claim.anotherAccounts(holder)
            }
            try claim.requireNotMoved(from: holder)
            let name = current.displayName.isEmpty ? NSUserName() : current.displayName
            let existing = records.first { $0.account.name == name && $0.account.kind == .oauth }?.account
            var oauth = claim.login
            if let existing, existing.oauth != nil, !existing.accountUUID.isEmpty, !current.uuid.isEmpty,
               existing.accountUUID != current.uuid {
                throw ClaudeLiveLoginError.savedForAnotherAccount(name)
            }
            if let held = existing?.oauth, held != oauth {
                let isSameLogin = held.sharesToken(with: oauth)
                guard isSameLogin || !current.isEmpty else { throw ClaudeLiveLoginError.nobodyNamed(name) }
                if held.isNewer(than: oauth) {
                    guard isSameLogin else { throw ClaudeLiveLoginError.savedCopyNewer(name) }
                    oauth = held
                }
            }
            var account = existing ?? ClaudeSavedAccount(name: name, kind: .oauth)
            if current.uuid.isEmpty || account.accountUUID != current.uuid { account.unattended = false }
            account.oauth = oauth
            account.identity = current.email
            account.accountUUID = current.uuid
            account.configAccount = profile.accountBlock
            let location = try await vault.save(account)
            _ = await vault.droppingUnnamedCopies(among: records.replacing(
                .init(account: account, location: location, itemKey: account.itemKey)))
            return ClaudeSaveLoginResult(account: account, wasSaved: existing != nil)
        }
    }

    /// Drops one saved credential. Never touches Claude Code's own login.
    /// Under the lock, so a refresh in another process that already read the
    /// item can't write the forgotten credential back after it is gone.
    public func forget(itemKey: String) async throws {
        try await lock.withLock(timeout: lockTimeout) {
            try await vault.delete(itemKey: itemKey)
        }
    }

    // MARK: - The unattended mark

    /// Whether `record` may be used with nobody at a terminal: its own mark
    /// says so. The other record under the same name has no say. The listing,
    /// a switch and a token all ask this, so they cannot disagree.
    static func countsAsMarked(_ record: ClaudeAccountKeychainStore.Located) -> Bool {
        record.account.unattended
    }

    /// Marks every record saved under `account` right now, or unmarks them, and
    /// says whether that changed anything. A record added later is unmarked.
    ///
    /// Only the mark changes: nothing is refreshed, and every other field is
    /// written back as it was read under this same hold of the lock. The
    /// records are then read again, because a store that drops the mark (the
    /// file-based keychain, whose marks are never believed) must not answer
    /// that it is set, or worse, that it is gone.
    @discardableResult
    public func setUnattended(_ marked: Bool, account name: String) async throws -> Bool {
        try await lock.withLock(timeout: lockTimeout) {
            let records = try await vault.contents().complete().filter { $0.account.name == name }
            guard !records.isEmpty else { throw ClaudeAccountEngineError.noSuchAccount(name) }
            let changing = records.filter { Self.countsAsMarked($0) != marked }
            guard !changing.isEmpty else { return false }
            for record in changing {
                var account = record.account
                account.unattended = marked
                try await vault.save(account)
            }
            let written = Set(changing.map(\.account.itemKey))
            let stored = try await vault.contents().complete().filter { written.contains($0.account.itemKey) }
            guard Set(stored.map(\.account.itemKey)) == written,
                  stored.allSatisfy({ Self.countsAsMarked($0) == marked })
            else { throw ClaudeAccountEngineError.markNotStored(name) }
            return true
        }
    }

    // MARK: - Switch

    /// Installs saved login `name` as the machine-wide login, holding the lock
    /// from reading the saved records to writing Claude Code's item.
    ///
    /// The target is renewed first (`renew`, or the engine's refresher when nil),
    /// which proves its refresh token alive before anything is overwritten. The
    /// outgoing login is filed into its saved record from the same read of
    /// Claude Code's item the switch then edits.
    ///
    /// `renew` runs while this switch holds the credentials lock, and must
    /// never take that lock itself, in this process or another (see
    /// ``Renewer``).
    ///
    /// `requiringMark` refuses a login that is not marked, from the read the
    /// switch acts on and before anything is renewed. Off, any saved login is
    /// taken: when to ask is the caller's rule.
    ///
    /// A target that already holds Claude Code's own token, while
    /// `~/.claude.json` names someone else or nobody, is installed as Claude
    /// Code has it: renewing it would spend the token in use. One that may hold
    /// it is refused.
    ///
    /// A target `~/.claude.json` already names is current only when Claude Code's
    /// item holds its login too. After a crash between the two writes of a switch
    /// it can hold another saved account's, and the target is then installed.
    ///
    /// Refused too is any switch while it can't be shown whose login would be written
    /// over (``ClaudeLiveLoginClaim``): Claude Code's login stays as it was.
    @discardableResult
    public func switchTo(
        account name: String, requiringMark: Bool = false, renew: Renewer? = nil
    ) async throws -> ClaudeSwitchOutcome {
        try await lock.withLock(timeout: lockTimeout) {
            let located = try await vault.contents().complete()
            guard let target = located.first(where: { $0.account.name == name && $0.account.kind == .oauth }),
                  target.account.oauth != nil
            else { throw ClaudeAuthStoreError.noSavedLogin(name) }
            let outgoing = try await liveLogin.profile().identity
            var holder: String?
            if target.account.isLogin(of: outgoing) {
                holder = try await otherHolder(insteadOf: target, naming: outgoing, among: located)
                if holder == nil { return .alreadyCurrent }
            }
            guard !requiringMark || Self.countsAsMarked(target) else {
                throw ClaudeAccountEngineError.notMarked(name)
            }
            guard let block = target.account.configAccount else { throw ClaudeAuthStoreError.noSavedProfile(name) }
            switch await machineLoginMatch(target.account, identity: outgoing) {
            case .named:
                // In name only (`otherHolder`): the login in the item is another
                // account's and saved there, so there is nothing to file.
                let oauth = try await renewed(target, renew: renew)
                try await liveLogin.switchLogin(
                    from: outgoing, heldBy: holder, in: located, to: oauth, accountBlock: block)
            case .sameToken(let live):
                // Nobody is going out: the login in use is the target's own, so
                // it must not be filed under the account the file names.
                try await liveLogin.switchLogin(
                    from: ClaudeLoginIdentity(), in: located, to: live, accountBlock: block)
            case .unknown:
                throw ClaudeAccountEngineError.currentLoginUnknown(target.itemKey)
            case .notCurrent:
                let filed = try await filingLogin(of: outgoing, among: located)
                let oauth = try await renewed(target, renew: renew)
                try await liveLogin.switchLogin(
                    from: outgoing, heldBy: filed.holder, in: filed.records, to: oauth, accountBlock: block)
            }
            return .switched
        }
    }

    /// The saved account whose record holds the login in Claude Code's item, when
    /// that is not `target`, the account its file names. Nil when `target` is the
    /// login in use.
    ///
    /// The saved pair being the live one answers it at the cost of one read. A
    /// login no record holds is `target`'s own, refreshed since it was saved, once
    /// a second look agrees. With no login at all there is nothing to install over,
    /// so the name stands.
    private func otherHolder(
        insteadOf target: ClaudeAccountKeychainStore.Located, naming outgoing: ClaudeLoginIdentity,
        among records: [ClaudeAccountKeychainStore.Located]
    ) async throws -> String? {
        let live: ClaudeOAuthCredential?
        do {
            live = try await liveLogin.credential()
        } catch {
            Self.logger.error("""
                accounts: couldn't read Claude Code's login to see whether it is \(target.itemKey, privacy: .public): \
                \(error.localizedDescription, privacy: .public)
                """)
            throw ClaudeAccountEngineError.currentLoginUnknown(target.itemKey)
        }
        guard let live, target.account.oauth?.sharesToken(with: live) != true else { return nil }
        let claim = try await claim(on: live, naming: outgoing, among: records)
        guard case .another(let holder) = claim.owner else { return nil }
        // Throws when the other account's record isn't a copy of all of it.
        _ = try claim.recordToFile(among: records)
        return holder.name
    }

    /// `records` with Claude Code's current login stored in `outgoing`'s, and no
    /// second copy of it in a record that names nobody. `holder` is the account
    /// that login is already saved as when that is another, so it was not stored.
    ///
    /// Before the target is renewed, so doubt about whose that login is ends the
    /// switch with no refresh token spent. The switch asks again when it writes,
    /// because a renewal takes seconds; what was filed here is known by then.
    private func filingLogin(
        of outgoing: ClaudeLoginIdentity, among records: [ClaudeAccountKeychainStore.Located]
    ) async throws -> (records: [ClaudeAccountKeychainStore.Located], holder: String?) {
        var records = records, holder: String?
        if let live = try await liveLogin.credential() {
            let claim = try await claim(on: live, naming: outgoing, among: records)
            if case .another(let other) = claim.owner { holder = other.name }
            if let account = try claim.recordToFile(among: records) {
                let location = try await vault.save(account)
                records = records.replacing(.init(account: account, location: location, itemKey: account.itemKey))
            }
        }
        return (await vault.droppingUnnamedCopies(among: records).kept, holder)
    }

    /// `target`'s login renewed and stored back, or the saved login as it is when
    /// the attempt certainly left it untouched — the rule `ClaudeAuthStore` has
    /// always applied to its host's renewal.
    private func renewed(
        _ target: ClaudeAccountKeychainStore.Located, renew: Renewer?
    ) async throws -> ClaudeOAuthCredential {
        let name = target.account.name
        guard let saved = target.account.oauth else { throw ClaudeAuthStoreError.noSavedLogin(name) }
        let outcome: ClaudeLoginRenewal
        if let renew {
            outcome = await renew(saved)
        } else {
            // Always, even when the access token still has hours left: only a
            // refresh proves the refresh token alive, and a login installed
            // with a dead one reports "login expired" as soon as it lapses.
            outcome = await refreshRenewal(saved)
        }
        switch outcome {
        case .unreached:
            Self.logger.error("accounts: renewer unreachable; installing \(name, privacy: .public) as saved")
            return saved
        case .lost(let reason):
            throw ClaudeAuthStoreError.renewalUncertain(name, reason)
        case .refreshed(let fresh):
            guard let fresh else {
                throw ClaudeAuthStoreError.renewalUncertain(name, "the renewal came back with no login")
            }
            do {
                try await vault.save(target.account.renewed(with: fresh))
            } catch {
                Self.logger.error("""
                    accounts: renewed \(name, privacy: .public) but couldn't store it \
                    (\(error.localizedDescription, privacy: .public)); installing it anyway
                    """)
            }
            return fresh
        case .spent:
            throw ClaudeAuthStoreError.savedLoginSpent(name)
        case .failed(let reason, let leftTokenUntouched):
            guard leftTokenUntouched else { throw ClaudeAuthStoreError.renewalUncertain(name, reason) }
            Self.logger.error("""
                accounts: couldn't renew \(name, privacy: .public) \
                (\(reason, privacy: .public)); installing it as saved
                """)
            return saved
        }
    }

    /// The engine's own renewal, as a ``ClaudeLoginRenewal``.
    private func refreshRenewal(_ saved: ClaudeOAuthCredential) async -> ClaudeLoginRenewal {
        do {
            return .refreshed(try await refresher.refresh(saved, now: now()))
        } catch ClaudeOAuthRefreshError.spent {
            return .spent
        } catch let error as ClaudeOAuthRefreshError {
            return .failed(reason: error.shortText, leftTokenUntouched: error.leftTokenUntouched)
        } catch {
            return .failed(reason: error.localizedDescription, leftTokenUntouched: false)
        }
    }

    // MARK: - Refresh and token

    /// The saved record for `itemKey` with at least `lifetime` seconds left on
    /// its access token, refreshing it under the lock when it has less.
    ///
    /// The record is re-read after the lock is taken: a process that waited on
    /// another one's refresh finds the renewed pair and makes no call. A long-
    /// lived token, and a login whose expiry is unknown, are returned as they
    /// are. A failed refresh leaves the record unchanged; a fresh pair is stored
    /// before the lock is released. The machine-wide login is never refreshed,
    /// nor is one that may be it (``machineLoginMatch(_:)``).
    ///
    /// A fresh pair is never dropped: the refresh already spent the old refresh
    /// token, so when storing the new pair fails the error is logged and the
    /// fresh pair is returned anyway, as
    /// ``switchTo(account:requiringMark:renew:)`` does.
    @discardableResult
    public func refresh(itemKey: String, ensuringLifetime lifetime: TimeInterval) async throws -> ClaudeSavedAccount {
        try await refreshReporting(itemKey: itemKey, ensuringLifetime: lifetime).account
    }

    /// ``refresh(itemKey:ensuringLifetime:)``, saying what it did: whether the
    /// token endpoint was called, or why it wasn't.
    public func refreshReporting(
        itemKey: String, ensuringLifetime lifetime: TimeInterval
    ) async throws -> ClaudeRefreshResult {
        try await lock.withLock(timeout: lockTimeout) {
            guard let located = try await vault.contents().first(where: { $0.itemKey == itemKey }) else {
                throw ClaudeAccountEngineError.noSuchItem(itemKey)
            }
            var account = located.account
            guard account.kind == .oauth else { return .init(account: account, outcome: .setupToken) }
            guard let oauth = account.oauth else { throw ClaudeAccountEngineError.noLogin(itemKey) }
            guard let expiry = oauth.expirySeconds else { return .init(account: account, outcome: .unknownExpiry) }
            if Self.hasLifetime(oauth, lifetime, now: now()) {
                let left = expiry - now().timeIntervalSince1970
                return .init(account: account, outcome: .alreadyFresh(secondsLeft: left))
            }
            switch await machineLoginMatch(account) {
            case .named, .sameToken: throw ClaudeAccountEngineError.machineLogin(itemKey)
            case .unknown: throw ClaudeAccountEngineError.currentLoginUnknown(itemKey)
            case .notCurrent: break
            }
            account = account.renewed(with: try await refresher.refresh(oauth, now: now()))
            do {
                try await vault.save(account)
            } catch {
                Self.logger.error("""
                    accounts: refreshed \(itemKey, privacy: .public) but couldn't store it \
                    (\(error.localizedDescription, privacy: .public)); returning it anyway
                    """)
                return .init(account: account, outcome: .refreshed(stored: false))
            }
            return .init(account: account, outcome: .refreshed(stored: true))
        }
    }

    /// A bearer token from `itemKey` with at least `minimumLifetime` seconds
    /// left, refreshed under the lock when it has less. The machine-wide login's
    /// token is never handed out: a terminal pinned to an access token nobody
    /// will refresh stops working within hours. Nor is the token of a login that
    /// may be the machine-wide one.
    ///
    /// The whole answer runs under one hold of the lock, from the first read to
    /// the refresh's write (the lock is re-entrant, so `refresh` inside it does
    /// not wait on itself).
    ///
    /// `requiringMark` answers `.notMarked` for a record that is not marked,
    /// before any refresh. The mark and the token come from one hold of the
    /// lock, so a mark removed before this ran always stops it.
    public func token(
        itemKey: String, minimumLifetime: TimeInterval, requiringMark: Bool = false
    ) async -> ClaudeTokenAnswer {
        await tokenReporting(
            itemKey: itemKey, minimumLifetime: minimumLifetime, requiringMark: requiringMark).answer
    }

    /// ``token(itemKey:minimumLifetime:requiringMark:)``, saying whether the
    /// refresh behind the token could be stored. When it could not, tell the
    /// user: only logging in again brings the saved login back.
    public func tokenReporting(
        itemKey: String, minimumLifetime: TimeInterval, requiringMark: Bool = false
    ) async -> ClaudeTokenResult {
        do {
            return try await lock.withLock(timeout: lockTimeout) {
                guard let saved = try await vault.contents().first(where: { $0.itemKey == itemKey }) else {
                    return .init(answer: .noSuchItem)
                }
                let match = await machineLoginMatch(saved.account)
                switch match {
                case .named, .sameToken: return .init(answer: .machineLogin)
                case .notCurrent, .unknown: break
                }
                guard !requiringMark || Self.countsAsMarked(saved) else { return .init(answer: .notMarked) }
                if match == .unknown { return .init(answer: .currentLoginUnknown) }
                let refreshed = try await refreshReporting(itemKey: itemKey, ensuringLifetime: minimumLifetime)
                switch refreshed.account.kind {
                case .longLived:
                    return .init(answer: refreshed.account.longLivedToken.map(ClaudeTokenAnswer.token) ?? .unavailable)
                case .oauth:
                    guard let oauth = refreshed.account.oauth, Self.hasLifetime(oauth, minimumLifetime, now: now())
                    else { return .init(answer: .unavailable) }
                    return .init(
                        answer: .token(oauth.accessToken), isUnstored: refreshed.outcome == .refreshed(stored: false))
                }
            }
        } catch ClaudeAccountEngineError.machineLogin {
            return .init(answer: .machineLogin)
        } catch ClaudeAccountEngineError.currentLoginUnknown {
            return .init(answer: .currentLoginUnknown)
        } catch ClaudeAccountEngineError.noSuchItem {
            // Forgotten between the read and the refresh's re-read.
            return .init(answer: .noSuchItem)
        } catch let error as ClaudeCredentialLockError {
            Self.logger.error("""
                accounts: no token for \(itemKey, privacy: .public): \
                \(error.localizedDescription, privacy: .public)
                """)
            return .init(answer: .lockUnavailable(error.localizedDescription))
        } catch {
            Self.logger.error("""
                accounts: no token for \(itemKey, privacy: .public): \
                \(error.localizedDescription, privacy: .public)
                """)
            return .init(answer: .unavailable)
        }
    }

    /// Whether `oauth`'s access token has `lifetime` seconds left. Exactly at
    /// the boundary counts, and so does an unknown expiry: the daemon's rule for
    /// handing out tokens.
    static func hasLifetime(_ oauth: ClaudeOAuthCredential, _ lifetime: TimeInterval, now: Date) -> Bool {
        guard let expiry = oauth.expirySeconds else { return true }
        return expiry - now.timeIntervalSince1970 >= lifetime
    }
}

extension ClaudeOAuthCredential {
    /// Whether the two hold the same refresh token or the same access token.
    /// Either is enough to say they are copies of one login.
    func sharesToken(with other: ClaudeOAuthCredential) -> Bool {
        (!refreshToken.isEmpty && refreshToken == other.refreshToken)
            || (!accessToken.isEmpty && accessToken == other.accessToken)
    }
}

extension ClaudeAccountEngine: Loggable {
    public static let logger = makeLogger()
}
