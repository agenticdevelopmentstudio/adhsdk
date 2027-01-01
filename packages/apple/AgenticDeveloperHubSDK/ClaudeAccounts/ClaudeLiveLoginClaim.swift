import AgenticDeveloperHubSDK
import Foundation

/// Whose login Claude Code's keychain item holds, as far as this Mac can tell.
///
/// **Everything that files that login under an account, or writes over it, asks
/// here first:** the sync, a switch and saving the login. Claude Code writes its
/// item and `~/.claude.json` apart, so during a `/login`, or after a crash
/// between the two, the file names one account while the item holds another's
/// login. A login filed under the wrong name replaces a refresh token that
/// exists nowhere else.
///
/// The name is believed when a saved record of that account holds the login's
/// token. Otherwise it is believed only when a second look, after a wait, finds
/// the same account and the same login. That second look is for a login being
/// written. It can't see a wrong name that outlasts the wait while the item holds
/// a token no record knows: only Anthropic could say whose that is.
struct ClaudeLiveLoginClaim: Sendable {

    /// Claude Code's login, with the bytes it came from for a caller that will
    /// edit them.
    struct Item: Sendable {
        let login: ClaudeOAuthCredential
        var bytes = Data()
    }

    /// Who the saved records say the login belongs to.
    enum Owner: Sendable {
        /// The account the file names: a record of its own holds the token.
        case named
        /// Another account, whose record this is.
        case another(ClaudeSavedAccount)
        /// No record that names an account holds the token, and the file goes on
        /// naming this one.
        case unrecorded
    }

    /// How a claim is read, and how it waits.
    struct Source: Sendable {
        let profile: @Sendable () async throws -> ClaudeLoginProfile
        /// Nil when Claude Code has no login.
        let item: @Sendable () async throws -> Item?
        let settle: @Sendable () async throws -> Void
    }

    let profile: ClaudeLoginProfile
    let item: Item
    let owner: Owner

    var login: ClaudeOAuthCredential { item.login }

    /// How often the pair is looked at before giving up on it holding still: the
    /// first look, the one that shows a change, and the one that confirms it.
    private static let looks = 3

    /// The claim on `first`, just read from Claude Code's item.
    ///
    /// `records` must be every saved record, never a part of them: the one that
    /// was not read may be the one that says whose the login is.
    ///
    /// A caller that already acted on who is logged in passes that as `expected`,
    /// and anyone else being named then ends it. A login another record holds is
    /// waited on too unless `waitsForAnother` is false, since the file may be the
    /// half of a `/login` that was written first.
    init(
        on first: Item, naming expected: ClaudeLoginIdentity? = nil,
        among records: [ClaudeAccountKeychainStore.Located], from source: Source, waitsForAnother: Bool = true
    ) async throws {
        var item: Item? = first
        var last: (identity: ClaudeLoginIdentity, login: ClaudeOAuthCredential)?
        for look in 1...Self.looks {
            if look > 1 {
                try await source.settle()
                item = try await source.item()
            }
            // After the item, so that a file written since it was read is seen.
            let profile = try await source.profile()
            if let expected, profile.identity != expected { throw ClaudeLiveLoginError.changing }
            guard let item else {
                last = nil
                continue
            }
            let owner = Self.owner(of: item.login, naming: profile.identity, among: records)
            let isSettled = last.map { $0.identity == profile.identity && $0.login == item.login } ?? false
            let isShown = switch owner {
            case .named: true
            case .another: !waitsForAnother
            case .unrecorded: false
            }
            if isShown || isSettled {
                self.profile = profile
                self.item = item
                self.owner = owner
                return
            }
            last = (profile.identity, item.login)
        }
        throw ClaudeLiveLoginError.changing
    }

    private static func owner(
        of login: ClaudeOAuthCredential, naming identity: ClaudeLoginIdentity,
        among records: [ClaudeAccountKeychainStore.Located]
    ) -> Owner {
        let holders = records.map(\.account).filter { $0.oauth?.sharesToken(with: login) == true }
        // With nobody named, the login is saved under this Mac's user name.
        let isNamed = holders.contains {
            identity.isEmpty ? $0.name == NSUserName() : $0.isLogin(of: identity)
        }
        if isNamed { return .named }
        // A record saved while nobody was named says nothing about whose it is.
        return holders.first { !$0.namesNoAccount }.map(Owner.another) ?? .unrecorded
    }

    /// The record to store before the item is written over: the named account's,
    /// with this login in it. Nil when nothing is lost without that, because the
    /// login is already saved, or because the account never was (whether an
    /// account is saved is not decided here).
    ///
    /// Throws when a saved login is newer and nothing shows the two are one
    /// account's: this one may then be another account's only copy.
    func recordToFile(among records: [ClaudeAccountKeychainStore.Located]) throws -> ClaudeSavedAccount? {
        if case .another(let holder) = owner {
            guard login.refreshToken.isEmpty || holder.oauth?.refreshToken == login.refreshToken else {
                throw anotherAccounts(holder)
            }
            return nil
        }
        guard let saved = ClaudeAccountKeychainStore.savedLogin(for: profile.identity, in: records)?.account,
              saved.oauth != login else { return nil }
        guard let held = saved.oauth, held.isNewer(than: login) else { return saved.renewed(with: login) }
        guard case .named = owner else { throw ClaudeLiveLoginError.savedCopyNewer(saved.name) }
        return nil
    }

    /// Refuses to save a login that was shown to be `holder`'s and that no record holds any
    /// more. It may be `holder`'s, refreshed, and the wait can't tell that from the
    /// named account's. Only the caller that saw it knows: nothing is kept, because
    /// a new login of the named account's looks the same.
    func requireNotMoved(from holder: String?) throws {
        guard let holder, case .unrecorded = owner else { return }
        throw ClaudeLiveLoginError.anothersLoginMoved(holder: holder, named: profile.identity.displayName)
    }

    /// The refusal of a login `holder`'s record holds.
    func anotherAccounts(_ holder: ClaudeSavedAccount) -> ClaudeLiveLoginError {
        .anotherAccounts(
            holder: holder.name, named: profile.identity.displayName, canSwitch: holder.configAccount != nil)
    }
}

extension ClaudeLiveLoginError {
    /// A switch's refusal of a login that was shown to be `holder`'s and that no
    /// record holds any more, while the file names `identity`.
    static func switchLoginMoved(
        from holder: String, naming identity: ClaudeLoginIdentity,
        among records: [ClaudeAccountKeychainStore.Located]
    ) -> Self {
        .switchLoginMoved(
            holder: holder, named: identity.displayName,
            isNamedSaved: ClaudeAccountKeychainStore.savedLogin(for: identity, in: records) != nil)
    }
}

extension ClaudeSavedAccount {
    /// Whether this is a login saved while `~/.claude.json` named nobody: under
    /// this Mac's user name, with no email and no uuid. It proves nothing about
    /// whose login it holds.
    var namesNoAccount: Bool {
        kind == .oauth && identity.isEmpty && accountUUID.isEmpty && !name.contains("@")
    }
}

extension ClaudeAccountVault {
    /// Deletes each record that names no account and holds the login a record that
    /// does name one also holds, and returns the rest and the deleted. A refresh token is single
    /// use, so the first of two copies to be refreshed would leave the other dead.
    ///
    /// Call it once the named record is stored. A copy that can't be deleted is
    /// logged and left for the next time. One in an item under a bare name stays:
    /// that item may hold a second record.
    func droppingUnnamedCopies(
        among records: [ClaudeAccountKeychainStore.Located]
    ) async -> (kept: [ClaudeAccountKeychainStore.Located], removed: [ClaudeAccountKeychainStore.Located]) {
        let named = records.compactMap { $0.account.namesNoAccount ? nil : $0.account.oauth }
        var kept: [ClaudeAccountKeychainStore.Located] = [], removed = kept
        for record in records {
            guard record.account.namesNoAccount, record.itemKey == record.account.itemKey,
                  let copy = record.account.oauth,
                  named.contains(where: { $0.sharesToken(with: copy) && !copy.isNewer(than: $0) })
            else {
                kept.append(record)
                continue
            }
            do {
                try await delete(record)
                removed.append(record)
            } catch {
                ClaudeAccountEngine.logger.error("""
                    accounts: couldn't delete \(record.itemKey, privacy: .public), a second copy of a login saved \
                    under its account: \(error.localizedDescription, privacy: .public)
                    """)
                kept.append(record)
            }
        }
        return (kept, removed)
    }
}

extension ClaudeOAuthCredential {
    /// Whether this pair was issued after `other`, by access-token expiry: every
    /// refresh mints a later one. An unknown expiry on either side says nothing.
    func isNewer(than other: ClaudeOAuthCredential) -> Bool {
        guard let mine = expirySeconds, let theirs = other.expirySeconds else { return false }
        return mine > theirs
    }
}
