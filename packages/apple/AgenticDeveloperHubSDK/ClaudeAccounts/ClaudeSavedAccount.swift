import AgenticDeveloperHubSDK
import Foundation
import os
import Security

/// One credential the app has saved, as it is stored in the Keychain.
///
/// One keychain item per credential, named `"<kind>:<account>"`, holding this as
/// JSON. One-per-item rather than one big store item is what lets the two
/// locations hold different sets without merging logic: a setup token in iCloud
/// Keychain is simply an item a second Mac picks up, without either side ever
/// writing the other's item, while each Mac's logins stay its own.
///
/// A record holds **exactly one** credential, the one its `kind` names. An email
/// with both a login and a setup token is two records, listed separately,
/// measured separately and deleted separately — see `ClaudeCredentialKind`.
public struct ClaudeSavedAccount: Codable, Sendable, Equatable {

    /// The account name, which is the email the account reports.
    public var name: String
    /// Which credential this record holds. Authoritative: it decides which of
    /// the two fields below is meaningful, and which keychain item the record
    /// lives in.
    public var kind: ClaudeCredentialKind
    /// Epoch seconds, set when the app first saved it.
    public var addedAt: Double
    /// The login's own identity label. Empty for a token typed in by hand,
    /// where nothing but the name is known.
    public var identity: String
    public var accountUUID: String
    /// Set only on a `.oauth` record.
    public var oauth: ClaudeOAuthCredential?
    /// Set only on a `.longLived` record.
    public var longLivedToken: String?
    /// `~/.claude.json`'s `oauthAccount` block as it stood when this login was
    /// captured, serialized. Restored verbatim on a switch, so the rotated
    /// account arrives with its own organization, plan and seat rather than the
    /// previous account's.
    public var configAccount: String?
    /// The owner lets this credential be used with nobody at a terminal. Each
    /// record holds its own, in its own keychain item and nowhere else.
    /// `ClaudeAccountEngine.setUnattended` sets it.
    public var unattended: Bool

    public init(
        name: String, kind: ClaudeCredentialKind,
        addedAt: Double = Date().timeIntervalSince1970,
        identity: String = "", accountUUID: String = "",
        oauth: ClaudeOAuthCredential? = nil, longLivedToken: String? = nil,
        configAccount: String? = nil, unattended: Bool = false
    ) {
        self.name = name
        self.kind = kind
        self.addedAt = addedAt
        self.identity = identity
        self.accountUUID = accountUUID
        self.oauth = oauth
        self.longLivedToken = longLivedToken
        self.configAccount = configAccount
        self.unattended = unattended
    }

    /// The keychain item this record lives in.
    public var itemKey: String { kind.key(for: name) }

    /// The secret the eye and copy buttons reveal — this record's own, never the
    /// other kind's.
    public var revealableToken: String? {
        switch kind {
        case .oauth: return oauth?.accessToken
        case .longLived: return longLivedToken
        }
    }

    /// Turns one stored keychain item into the record or records it represents.
    ///
    /// Items written before the split can hold both credentials in one record,
    /// because the store used to merge them under one name. One such item means
    /// two records, and a `Decodable` initializer cannot return two values — so
    /// the split lives here, one level above `Codable`, and every reader goes
    /// through it instead of decoding directly.
    public static func split(storedItem data: Data) -> [ClaudeSavedAccount] {
        guard let stored = try? JSONDecoder().decode(ClaudeSavedAccount.self, from: data)
        else { return [] }
        guard stored.oauth != nil, stored.longLivedToken?.isEmpty == false else {
            return [stored.holdingOnlyItsOwnCredential()]
        }
        // The mark says one credential may be used unattended, and nothing here
        // says which of the two it was set for.
        var login = stored.unmarked()
        login.kind = .oauth
        var token = stored.unmarked()
        token.kind = .longLived
        return [login.holdingOnlyItsOwnCredential(), token.holdingOnlyItsOwnCredential()]
    }

    /// The record with the credential its kind does not name cleared, so a
    /// record's kind and its payload can never disagree.
    private func holdingOnlyItsOwnCredential() -> ClaudeSavedAccount {
        var copy = self
        switch kind {
        case .oauth: copy.longLivedToken = nil
        case .longLived: copy.oauth = nil
        }
        return copy
    }

    /// The records one stored item gives, with the mark believed only where a
    /// program this team did not sign could not have written it.
    ///
    /// The file-based login keychain is such a place: `security(1)` writes to
    /// it. So is an item under a bare account name, which only a build older
    /// than the mark ever wrote.
    static func records(
        storedItem data: Data, itemKey: String, isProtected: Bool
    ) -> [ClaudeSavedAccount] {
        let records = split(storedItem: data)
        guard isProtected, ClaudeCredentialKind.parse(itemKey: itemKey) != nil
        else { return records.map { $0.unmarked() } }
        return records
    }

    /// A stored item's bytes with the mark taken out, for an item about to move
    /// from the file-based keychain into the protected one. Everything else in
    /// it stays as it was, and an item with no mark is returned untouched.
    static func unmarked(storedItem data: Data) -> Data {
        if var fields = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            guard fields.removeValue(forKey: CodingKeys.unattended.rawValue) != nil else { return data }
            if let rewritten = try? JSONSerialization.data(withJSONObject: fields) { return rewritten }
        }
        // Not JSON to that parser, but perhaps to the one that reads records.
        guard let record = try? JSONDecoder().decode(ClaudeSavedAccount.self, from: data), record.unattended,
              let rewritten = try? JSONEncoder().encode(record.unmarked()) else { return data }
        return rewritten
    }

    /// This record brought up to date with a newer pair of the same login: a
    /// refresh, a switch's renewal, a filing. Everything else stays, the mark
    /// included.
    func renewed(with oauth: ClaudeOAuthCredential) -> ClaudeSavedAccount {
        var copy = self
        copy.oauth = oauth
        return copy
    }

    private func unmarked() -> ClaudeSavedAccount {
        var copy = self
        copy.unattended = false
        return copy
    }

    private enum CodingKeys: String, CodingKey {
        case name, kind, addedAt, identity, accountUUID, oauth, longLivedToken, configAccount, unattended
    }

    /// Hand-written for two reasons. `kind` did not exist when the first items
    /// were saved, and an item without it still has to decode: which credential
    /// the record carries is what it always was, so that is what it decodes as.
    /// And a mark that is missing or is not a plain `true` is no mark, never a
    /// record that fails to read and drops out of the list.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        addedAt = try container.decodeIfPresent(Double.self, forKey: .addedAt)
            ?? Date().timeIntervalSince1970
        identity = try container.decodeIfPresent(String.self, forKey: .identity) ?? ""
        accountUUID = try container.decodeIfPresent(String.self, forKey: .accountUUID) ?? ""
        oauth = try container.decodeIfPresent(ClaudeOAuthCredential.self, forKey: .oauth)
        longLivedToken = try container.decodeIfPresent(String.self, forKey: .longLivedToken)
        configAccount = try container.decodeIfPresent(String.self, forKey: .configAccount)
        unattended = (try? container.decode(Bool.self, forKey: .unattended)) ?? false
        let stored = try container.decodeIfPresent(ClaudeCredentialKind.self, forKey: .kind)
        kind = stored ?? (longLivedToken?.isEmpty == false ? .longLived : .oauth)
    }
}

/// The app's own credential store, kept in the Keychain.
///
/// **Where a credential lives is decided by its kind** (`ClaudeKeychainLocation
/// .home(of:)`): logins in this Mac's login keychain, setup tokens in iCloud
/// Keychain. Reads span both, because records saved before that rule may still
/// be in the other one; `all()` moves them, and every record remembers where it
/// actually lives.
public enum ClaudeAccountKeychainStore {

    /// One saved credential, which keychain it came out of, and the item it was
    /// read from.
    ///
    /// `itemKey` is carried rather than re-derived because it is the record's
    /// address: normally `account.itemKey`, but a legacy item whose migration
    /// could not be written is still addressed by its bare account name, and a
    /// delete aimed at the derived key would miss it.
    public struct Located: Sendable {
        public let account: ClaudeSavedAccount
        public let location: ClaudeKeychainLocation
        public let itemKey: String

        public init(account: ClaudeSavedAccount, location: ClaudeKeychainLocation, itemKey: String) {
            self.account = account
            self.location = location
            self.itemKey = itemKey
        }
    }

    /// One legacy item, as read, plus the records hiding inside it.
    struct LegacyItem {
        let itemKey: String
        let location: ClaudeKeychainLocation
        let records: [ClaudeSavedAccount]
    }

    /// Every credential this app has saved that could be read. It says nothing
    /// about one that could not: a caller that concludes something from a
    /// record's absence asks ``contents()``. Throws only when nothing was read
    /// and a part failed.
    public static func all() async throws -> [Located] {
        let contents = await contents()
        if contents.records.isEmpty, let failure = contents.failure { throw failure }
        return contents.records
    }

    /// Every credential this app has saved, from both keychains, and why some
    /// of them could not be read when they couldn't.
    ///
    /// A location this build can't reach contributes nothing rather than
    /// failing the read: on a the app signed without the Keychain Sharing
    /// entitlement, `.shared` is simply not there, and a listing that threw
    /// would hide the local accounts too.
    ///
    /// Legacy bare-name items are migrated here, as a side effect of reading
    /// them, and so are records in the wrong keychain for their kind
    /// (`Placement`). That is deliberate: with one migration site, every other
    /// verb in this store deals only with kind-keyed items in their kind's
    /// keychain, instead of each one growing a legacy branch of its own.
    public static func contents() async -> ClaudeVaultContents {
        let service = ClaudeKeychain.savedAccountsService
        let left = await outcome { try await ClaudeKeychain.loginItemsLeftToMove(service: service) }
        var reads: [ClaudeKeychainLocation: Result<[Row], any Error>] = [:]
        for location in ClaudeKeychainLocation.allCases {
            reads[location] = await outcome {
                try await ClaudeKeychain.readAll(service: service, location: location)
            }
        }
        let collected = Collected(
            reads, leftBehind: left, protectsLogins: ClaudeAccounts.configuration.keepsLoginsInDataProtectionKeychain)
        let found = collected.found
            + (await migrate(collected.legacy, alreadyStored: Set(collected.found.map(\.account.itemKey))))
        let placement = Placement(
            of: found, sharedReachable: collected.sharedReachable, loginReachable: collected.loginReachable) {
            ClaudeLoginIdentity.current()
        }
        let records = await settle(placement).sorted {
            ($0.account.name, $0.account.kind.title) < ($1.account.name, $1.account.kind.title)
        }
        return ClaudeVaultContents(records: records, failure: collected.failure)
    }

    private static func outcome<T>(_ read: () async throws -> T) async -> Result<T, any Error> {
        do { return .success(try await read()) } catch { return .failure(error) }
    }

    /// One stored item, as `ClaudeKeychain.readAll` gives it.
    typealias Row = (account: String, data: Data)

    /// What the reads of both locations come to: the records, and the first
    /// thing that kept some of them from being read.
    ///
    /// A location this build has no entitlement for is not a failure. It is not
    /// there for this build, and never held anything it wrote.
    struct Collected {
        private(set) var found: [Located] = []
        private(set) var legacy: [LegacyItem] = []
        private(set) var failure: (any Error)?
        private(set) var sharedReachable = true
        /// This Mac's own logins were read, or are not there for this build.
        private(set) var loginReachable = true

        init(
            _ reads: [ClaudeKeychainLocation: Result<[Row], any Error>],
            leftBehind: Result<[String], any Error>, protectsLogins: Bool
        ) {
            for location in ClaudeKeychainLocation.allCases {
                switch reads[location] {
                case .success(let rows):
                    add(rows, from: location, isProtected: location == .shared || protectsLogins)
                case .failure(let error as ClaudeKeychain.KeychainError)
                    where error.status == errSecMissingEntitlement:
                    if location == .shared { sharedReachable = false }
                case .failure(let error):
                    refused(location, error)
                case nil:
                    continue
                }
            }
            switch leftBehind {
            case .success(let names):
                let missing = names.filter { !isStored($0) }
                if !missing.isEmpty { refused(.login, ClaudeKeychain.LoginsLeftBehind(itemKeys: missing)) }
            case .failure(let error):
                refused(.login, error)
            }
        }

        private mutating func add(_ rows: [Row], from location: ClaudeKeychainLocation, isProtected: Bool) {
            for row in rows {
                let records = ClaudeSavedAccount.records(
                    storedItem: row.data, itemKey: row.account, isProtected: isProtected)
                guard ClaudeCredentialKind.parse(itemKey: row.account) != nil else {
                    legacy.append(LegacyItem(itemKey: row.account, location: location, records: records))
                    continue
                }
                found += records.map { Located(account: $0, location: location, itemKey: row.account) }
            }
        }

        private mutating func refused(_ location: ClaudeKeychainLocation, _ error: any Error) {
            if location == .shared { sharedReachable = false } else { loginReachable = false }
            if failure == nil { failure = error }
        }

        /// Whether the item `itemKey` was read from the place its kind belongs
        /// in. A login in iCloud Keychain may be another Mac's, so it is not
        /// this Mac's copy of one.
        private func isStored(_ itemKey: String) -> Bool {
            found.contains { $0.itemKey == itemKey && ($0.location == .login || $0.account.kind == .longLived) }
        }
    }

    /// What `all()` makes of the records it read: which to list as they are,
    /// which to move to their kind's keychain first, and which to retire.
    ///
    /// Logins in iCloud Keychain are what this rule exists to end, and they are
    /// handled with care: one of them may be another Mac's live login, so it is
    /// never listed here (this Mac would refresh it, signing the other out) and
    /// never deleted (that would take the other Mac's saved copy). The one
    /// exception is a login this Mac is itself logged in as, with no saved copy
    /// of its own yet: that is this Mac's to claim, and it moves here.
    struct Placement {
        /// Already in their kind's keychain, or with nowhere better to go.
        var settled: [Located] = []
        /// To be written to their kind's keychain and deleted from this one.
        var moving: [Located] = []
        /// Local twins of setup tokens already in iCloud Keychain, to delete.
        var redundant: [Located] = []

        /// `liveIdentity` is asked only when iCloud Keychain holds a login:
        /// `~/.claude.json` is most of a megabyte, and a listing with nothing to
        /// claim has no reason to parse it.
        ///
        /// `loginReachable` is false when this Mac's own logins could not be
        /// read: whether one is already saved here is then unknown, and a claim
        /// could write an older login over it, so nothing is claimed.
        init(
            of found: [Located], sharedReachable: Bool, loginReachable: Bool = true,
            liveIdentity: () -> ClaudeLoginIdentity
        ) {
            let sharedLogins = found.filter { $0.location == .shared && $0.account.kind == .oauth }
            var claimed: String?
            if loginReachable, !sharedLogins.isEmpty {
                let live = liveIdentity()
                let savedHere = found.contains {
                    $0.location == .login && $0.account.isLogin(of: live)
                }
                if !savedHere {
                    claimed = ClaudeAccountKeychainStore.savedLogin(for: live, in: sharedLogins)?.itemKey
                }
            }
            for record in found {
                // A legacy item still addressed by its bare name may hold two
                // records, and deleting it to move one would lose the other.
                guard record.itemKey == record.account.itemKey else {
                    settled.append(record)
                    continue
                }
                switch (record.account.kind, record.location) {
                case (.oauth, .login), (.longLived, .shared):
                    settled.append(record)
                case (.oauth, .shared):
                    if record.itemKey == claimed { moving.append(record) }
                case (.longLived, .login):
                    let twinShared = found.contains {
                        $0.location == .shared && $0.itemKey == record.itemKey
                    }
                    if !sharedReachable {
                        settled.append(record)
                    } else if twinShared {
                        redundant.append(record)
                    } else {
                        moving.append(record)
                    }
                }
            }
        }
    }

    /// Carries out `placement` and returns what to list. Best-effort, like the
    /// legacy migration: a record whose move fails is listed from where it is,
    /// and the next read tries again.
    private static func settle(_ placement: Placement) async -> [Located] {
        var listed = placement.settled
        for record in placement.moving {
            let home = ClaudeKeychainLocation.home(of: record.account.kind)
            do {
                try await write(record.account, to: home)
                try? await ClaudeKeychain.delete(
                    service: ClaudeKeychain.savedAccountsService, account: record.itemKey,
                    location: record.location)
                listed.append(Located(account: record.account, location: home, itemKey: record.itemKey))
            } catch {
                logger.error("""
                    accounts: couldn't move \(record.itemKey, privacy: .public) to \
                    \(home.rawValue, privacy: .public): \(error.localizedDescription, privacy: .public)
                    """)
                listed.append(record)
            }
        }
        for twin in placement.redundant {
            try? await ClaudeKeychain.delete(
                service: ClaudeKeychain.savedAccountsService, account: twin.itemKey,
                location: twin.location)
        }
        return listed
    }

    /// Rewrites legacy bare-name items as one item per credential kind, then
    /// deletes the bare item once every record in it has somewhere else to live.
    ///
    /// Best-effort by design: this runs inside a plain listing, so a keychain
    /// that refuses the write must still yield a readable list. A record whose
    /// write failed is returned addressed by the bare item it is still in.
    ///
    /// A record whose canonical key was already found in this same read is
    /// skipped, never written: the kind-keyed item is what the current code
    /// wrote, and the legacy copy is by definition the older of the two.
    private static func migrate(
        _ legacy: [LegacyItem], alreadyStored: Set<String>
    ) async -> [Located] {
        var migrated: [Located] = []
        var stored = alreadyStored
        for item in legacy {
            var allPlaced = true
            for record in item.records where !stored.contains(record.itemKey) {
                do {
                    try await write(record, to: item.location)
                    stored.insert(record.itemKey)
                    migrated.append(Located(
                        account: record, location: item.location, itemKey: record.itemKey))
                } catch {
                    allPlaced = false
                    migrated.append(Located(
                        account: record, location: item.location, itemKey: item.itemKey))
                }
            }
            guard allPlaced else { continue }
            try? await ClaudeKeychain.delete(
                service: ClaudeKeychain.savedAccountsService, account: item.itemKey,
                location: item.location)
        }
        return migrated
    }

    /// Stores `account` in its kind's keychain (`ClaudeKeychainLocation
    /// .home(of:)`), replacing the record of that name *and kind* there — the
    /// other kind under the same name is untouched — and returns where it went.
    ///
    /// A setup token's copy on this Mac is deleted once it is in iCloud
    /// Keychain, so the list never draws it twice. A login's copy in iCloud
    /// Keychain is NOT deleted: it may be another Mac's saved login, and the
    /// listing already leaves it out (`Placement`).
    ///
    /// A build without the Keychain Sharing entitlement can't reach iCloud
    /// Keychain at all, and a setup token kept on this Mac still works here, so
    /// that is where it goes.
    @discardableResult
    public static func save(_ account: ClaudeSavedAccount) async throws -> ClaudeKeychainLocation {
        let home = ClaudeKeychainLocation.home(of: account.kind)
        do {
            try await write(account, to: home)
        } catch let error as ClaudeKeychain.KeychainError
                    where error.status == errSecMissingEntitlement && home == .shared {
            try await write(account, to: .login)
            return .login
        }
        if home == .shared {
            try? await ClaudeKeychain.delete(
                service: ClaudeKeychain.savedAccountsService, account: account.itemKey,
                location: .login)
        }
        return home
    }

    /// The one place a record becomes keychain bytes, shared by `save` and the
    /// migration so the two cannot drift on key or label.
    private static func write(
        _ account: ClaudeSavedAccount, to location: ClaudeKeychainLocation
    ) async throws {
        try await ClaudeKeychain.write(
            service: ClaudeKeychain.savedAccountsService, account: account.itemKey,
            location: location, label: ClaudeAccounts.configuration.itemLabel(name: account.name, kind: account.kind),
            data: try JSONEncoder().encode(account))
    }

    /// Removes one credential from wherever it is. Both locations are asked, so
    /// a delete cannot leave behind a copy saved before credentials were kept
    /// by kind — which the next read would otherwise move back into the list.
    ///
    /// Takes the item key, not a name: a name is two possible records, and
    /// deleting the login when the user selected the setup token is exactly the
    /// conflation this store no longer makes.
    public static func delete(itemKey: String) async throws {
        var firstFailure: Error?
        for location in ClaudeKeychainLocation.allCases {
            do {
                try await ClaudeKeychain.delete(
                    service: ClaudeKeychain.savedAccountsService, account: itemKey,
                    location: location)
            } catch let error as ClaudeKeychain.KeychainError
                        where error.status == errSecMissingEntitlement {
                continue
            } catch {
                if firstFailure == nil { firstFailure = error }
            }
        }
        if let firstFailure { throw firstFailure }
    }

    /// One saved credential by the item it lives in, with its location.
    public static func find(itemKey: String) async throws -> Located? {
        try await all().first { $0.itemKey == itemKey }
    }

    /// One saved credential by account name and kind.
    public static func find(name: String, kind: ClaudeCredentialKind) async throws -> Located? {
        try await all().first { $0.account.name == name && $0.account.kind == kind }
    }

    // MARK: - Claude Code's own login

    /// The login Claude Code is using right now.
    ///
    /// Always the login keychain: this is Claude Code's item, not the app's,
    /// and where it lives is Claude Code's decision. Read through `security(1)`,
    /// the way `claude` reads it, so it never raises a prompt — see
    /// `ClaudeCodeKeychainItem`.
    public static func currentLogin() async throws -> ClaudeOAuthCredential? {
        try await currentLogin(through: .live)
    }

    static func currentLogin(through access: ClaudeLiveLoginAccess) async throws -> ClaudeOAuthCredential? {
        guard let data = try await access.item() else { return nil }
        return try ClaudeCredentialBlob(data: data).oauth()
    }

    /// The saved login record for `identity`.
    ///
    /// The same rule the account list uses to mark the current login
    /// (`ClaudeSavedAccount.isLogin(of:)`), so the record a round syncs is always
    /// the one the user sees checked: uuid first, then name or captured email,
    /// ignoring case. A uuid match is preferred over a name match, because a
    /// renamed login and a stale one can share a name.
    public static func savedLogin(
        for identity: ClaudeLoginIdentity, in located: [Located]
    ) -> Located? {
        let logins = located.filter { $0.account.isLogin(of: identity) }
        return logins.first { !$0.account.accountUUID.isEmpty } ?? logins.first
    }

    /// Brings Claude Code's live login and the saved record for the account it is
    /// logged in as into agreement, and returns that record as now stored.
    ///
    /// **Why this exists: a refresh token is single-use, and the live login and
    /// its saved copy start out holding the same one.** Claude Code refreshes its
    /// own login every eight hours or so, and each refresh voids the token it
    /// spent — so a saved copy taken once and never updated is dead the first time
    /// Claude Code refreshes, and switching back to it installs a login that
    /// answers "login expired". This keeps the saved copy on the live one's
    /// current pair.
    ///
    /// **Nothing is filed under a name alone**: ``ClaudeLiveLoginClaim`` says
    /// whose the live login is, from every saved record, read again here because
    /// `located` may be only those that could be read. In any doubt both sides
    /// stay as they are, the reason is logged, and the next round tries again.
    /// Two equal pairs end it before any of that.
    ///
    /// The newer pair wins, and a saved copy that is newer is never replaced. It
    /// goes the other way, into Claude Code's item, only when it holds the same
    /// refresh token. That direction was made for logins several Macs shared
    /// through iCloud Keychain, where another Mac's refresh voided this one's
    /// pair. Logins stay on one Mac now, so an earlier pair with other tokens is
    /// as likely to be another account's, saved nowhere.
    ///
    /// Only an EXISTING record is updated. Whether an account is saved at all is
    /// autosave's decision (or the user's), not a side effect of reading it.
    /// Returns nil when there is no live login, no record to update, or doubt.
    ///
    /// It can also delete a record (``syncLiveLogin(_:in:)``, which says which). A
    /// caller that goes on using `located` needs that one.
    @discardableResult
    public static func syncSavedCopyOfLiveLogin(
        _ identity: ClaudeLoginIdentity, in located: [Located]
    ) async throws -> Located? {
        try await syncLiveLogin(identity, in: located).saved
    }

    /// ``syncSavedCopyOfLiveLogin(_:in:)``, and which records it deleted: each
    /// second copy of the live login under no account's name
    /// (``ClaudeLiveLoginSync``).
    public static func syncLiveLogin(
        _ identity: ClaudeLoginIdentity, in located: [Located]
    ) async throws -> ClaudeLiveLoginSync {
        try await syncLiveLogin(identity, in: located, through: .live)
    }

    static func syncLiveLogin(
        _ identity: ClaudeLoginIdentity, in located: [Located], through access: ClaudeLiveLoginAccess
    ) async throws -> ClaudeLiveLoginSync {
        let nothing = ClaudeLiveLoginSync(saved: nil)
        guard let seen = savedLogin(for: identity, in: located), let item = try await access.source.item()
        else { return nothing }
        if seen.account.oauth == item.login {
            return .init(saved: seen, removed: await access.vault.droppingUnnamedCopies(among: located).removed)
        }
        let contents = try await access.vault.contents()
        if let failure = contents.failure {
            logger.error("""
                accounts: left \(seen.itemKey, privacy: .public) out of step with Claude Code's login, not every \
                saved account could be read: \(failure.localizedDescription, privacy: .public)
                """)
            return nothing
        }
        do {
            return try await bringIntoStep(identity, item, among: contents.records, through: access)
        } catch let doubt as ClaudeLiveLoginError {
            logger.error("""
                accounts: left \(seen.itemKey, privacy: .public) out of step with Claude Code's login: \
                \(doubt.localizedDescription, privacy: .public)
                """)
            return nothing
        }
    }

    private static func bringIntoStep(
        _ identity: ClaudeLoginIdentity, _ item: ClaudeLiveLoginClaim.Item, among records: [Located],
        through access: ClaudeLiveLoginAccess
    ) async throws -> ClaudeLiveLoginSync {
        let claim = try await ClaudeLiveLoginClaim(
            on: item, naming: identity, among: records, from: access.source, waitsForAnother: false)
        if case .another(let holder) = claim.owner {
            throw claim.anotherAccounts(holder)
        }
        if let account = try claim.recordToFile(among: records) {
            let location = try await access.vault.save(account)
            let filed = Located(account: account, location: location, itemKey: account.itemKey)
            let removed = await access.vault.droppingUnnamedCopies(among: records.replacing(filed)).removed
            return .init(saved: filed, removed: removed)
        }
        guard let saved = savedLogin(for: identity, in: records), let held = saved.account.oauth else {
            return .init(saved: nil)
        }
        if held.isNewer(than: claim.login), held.refreshToken == claim.login.refreshToken {
            var blob = try ClaudeCredentialBlob(data: claim.item.bytes)
            try blob.setOAuth(held)
            try await access.replaceItem(try blob.serialized())
        }
        return .init(saved: saved)
    }

    /// Makes `oauth` the login Claude Code uses and `accountBlock` the account
    /// `~/.claude.json` names — after filing the outgoing login's current pair
    /// into its saved record.
    ///
    /// `located` must be every saved record (`ClaudeVaultContents.complete()`).
    ///
    /// **One read of Claude Code's item for all of it.** The outgoing pair is
    /// taken from the same bytes that are then edited and written back, so
    /// nothing Claude Code does between two reads can slip past the capture.
    ///
    /// **Whose the outgoing login is comes from ``ClaudeLiveLoginClaim``**, and
    /// doubt stops the switch with everything as it was. An outgoing login
    /// another record already holds needs no filing, so a file left naming the
    /// wrong account by a crash doesn't stand in the way of a switch.
    ///
    /// **An item that already holds `oauth` keeps its login**: only the name is
    /// put right, and nobody is going out.
    ///
    /// **A failure to file the outgoing login stops the switch** before anything
    /// is written: Claude Code's item holds the only copy of that account's
    /// current refresh token, and overwriting it uncaptured leaves the saved
    /// login dead ("login expired" on the way back, 2.159.2).
    ///
    /// The blob is **edited, never replaced**: beside the login it holds
    /// `mcpOAuth`, the authorizations for every MCP server the user connected.
    /// And if there is no item to edit, this fails rather than creating one — the
    /// login is Claude Code's to create.
    ///
    /// **The keychain and `~/.claude.json` move together or not at all.** A
    /// credential for one account under the other's identity is what a round
    /// would then file under the wrong record, so a config write that fails puts
    /// the original item bytes back.
    public static func switchLiveLogin(
        from outgoing: ClaudeLoginIdentity, in located: [Located],
        to oauth: ClaudeOAuthCredential, accountBlock: String
    ) async throws {
        try await switchLiveLogin(
            from: outgoing, in: located, to: oauth, accountBlock: accountBlock, through: .live)
    }

    /// `holder` is the saved account the item's login was shown to be, when that is
    /// another than `outgoing`. Once Claude Code refreshes that login, no record
    /// holds it, and a claim made only now would take it for `outgoing`'s.
    static func switchLiveLogin(
        from outgoing: ClaudeLoginIdentity, heldBy holder: String? = nil,
        in located: [Located], to oauth: ClaudeOAuthCredential, accountBlock: String,
        through access: ClaudeLiveLoginAccess
    ) async throws {
        guard var original = try await access.item() else {
            throw ClaudeCodeKeychainItem.ItemError.failed(
                operation: "switch Claude Code's login",
                message: "it has no saved login on this Mac to replace. "
                    + "Sign in with `claude` once first")
        }
        let live = try ClaudeCredentialBlob(data: original).oauth()
        if let live, live.sharesToken(with: oauth), !oauth.isNewer(than: live) {
            try access.installAccountBlock(accountBlock)
            return
        }
        if let live, !live.sharesToken(with: oauth) {
            // Nobody was going out when the caller looked, and now somebody is.
            guard !outgoing.isEmpty else { throw ClaudeLiveLoginError.changing }
            let claim = try await ClaudeLiveLoginClaim(
                on: .init(login: live, bytes: original), naming: outgoing, among: located, from: access.source)
            // Asked of the claim's own read, the last before the write.
            if let holder, case .unrecorded = claim.owner {
                throw ClaudeLiveLoginError.switchLoginMoved(
                    from: holder, naming: claim.profile.identity, among: located)
            }
            if let account = try claim.recordToFile(among: located) {
                let location = try await access.vault.save(account)
                _ = await access.vault.droppingUnnamedCopies(among: located.replacing(
                    .init(account: account, location: location, itemKey: account.itemKey)))
            }
            original = claim.item.bytes
        }
        var blob = try ClaudeCredentialBlob(data: original)
        try blob.setOAuth(oauth)
        try await access.replaceItem(try blob.serialized())
        do {
            try access.installAccountBlock(accountBlock)
        } catch {
            try? await access.replaceItem(original)
            throw error
        }
    }
}

extension [ClaudeAccountKeychainStore.Located] {
    /// These records with `stored` in place of the one of its name and kind, or
    /// added when there was none.
    func replacing(_ stored: Element) -> Self {
        contains { $0.account.itemKey == stored.account.itemKey }
            ? map { $0.account.itemKey == stored.account.itemKey ? stored : $0 } : self + [stored]
    }
}

extension ClaudeAccountKeychainStore: Loggable {
    public static let logger = makeLogger()
}

extension ClaudeSavedAccount {

    /// Whether this saved record is the login `identity` names.
    ///
    /// Answered from `~/.claude.json`'s identity, not by comparing tokens:
    /// comparing would mean reading Claude Code's keychain item on every redraw.
    /// The uuid is preferred over the email because it survives an email change,
    /// which is the case where a name comparison quietly starts lying; names are
    /// compared ignoring case, because an email is.
    public func isLogin(of identity: ClaudeLoginIdentity) -> Bool {
        guard kind == .oauth, !identity.isEmpty else { return false }
        if !accountUUID.isEmpty, !identity.uuid.isEmpty {
            return accountUUID == identity.uuid
        }
        let current = identity.displayName.lowercased()
        return name.lowercased() == current
            || (!self.identity.isEmpty && self.identity.lowercased() == current)
    }
}
