import Foundation

extension ClaudeAccountsWire {

    /// What `steno claude` can ask of the daemon about saved Claude accounts.
    ///
    /// Two kinds of operation share one envelope. The daemon answers the ones it
    /// can from what it already holds — `usage` and `token` — so they work with the
    /// menu-bar app shut. Everything that has to touch a keychain item is relayed
    /// to the app, which keeps custody of those items and runs the very code its
    /// own menus run.
    public enum ClaudeAccountOperation: String, Codable, Sendable {
        /// Token states and quota readings for every saved account. Daemon.
        case usage
        /// One saved credential's bearer token, with at least `minimumLifetime`
        /// seconds left. Daemon; asks the app to refresh first when it must.
        case token
        /// Every saved account as the app's Claude Authentication panel lists it —
        /// never mints, so listing cannot spend a refresh token. App.
        case saved
        /// Install a saved login as the machine-wide Claude Code login. App.
        case switchLogin = "switch"
        /// Save a `claude setup-token` token under `account`. App.
        case saveToken = "save_token"
        /// Capture the machine-wide login into the saved store. App.
        case saveLogin = "save_login"
        /// Drop one saved credential. App.
        case forget
        /// Re-push the saved set now, refreshing `itemKey` if it has less than
        /// `minimumLifetime` left. App — the daemon sends this itself on `token`.
        case refresh
    }

    /// One request from `steno claude`, and — for a relayed operation — what the
    /// daemon forwards to the app unchanged.
    public struct ClaudeAccountRequestDTO: Codable, Sendable, Equatable {
        public let operation: ClaudeAccountOperation
        /// The account name (an email) the operation names, where it names one.
        public let account: String?
        /// ``ClaudeCredentialKind``'s raw value, when the account has both kinds
        /// saved and the operation must pick one.
        public let credentialKind: String?
        /// The keychain item addressed (`"<kind>:<account>"`), for `token`/`refresh`.
        public let itemKey: String?
        /// The token to store, for `saveToken` only.
        public let token: String?
        /// Seconds of life the handed-out token must still have, for `token` and
        /// `refresh`.
        public let minimumLifetime: Double?
        /// For `usage`: re-probe every account now instead of serving the cache.
        public let remeasure: Bool?
        /// For `token` and `switch`: refuse unless the record used is marked for
        /// unattended use. It only narrows a request; nothing in a request can
        /// set a mark. An answerer older than the field ignores it, so it is
        /// sent only to one in this process.
        public let requiresMark: Bool?

        public init(
            operation: ClaudeAccountOperation, account: String? = nil, credentialKind: String? = nil,
            itemKey: String? = nil, token: String? = nil, minimumLifetime: Double? = nil,
            remeasure: Bool? = nil, requiresMark: Bool? = nil
        ) {
            self.operation = operation
            self.account = account
            self.credentialKind = credentialKind
            self.itemKey = itemKey
            self.token = token
            self.minimumLifetime = minimumLifetime
            self.remeasure = remeasure
            self.requiresMark = requiresMark
        }
    }

    /// One saved credential as the app lists it — no secret, only what a table of
    /// accounts shows.
    public struct ClaudeSavedAccountSummaryDTO: Codable, Sendable, Equatable {
        public let name: String
        /// ``ClaudeCredentialKind``'s raw value.
        public let credentialKind: String
        public let itemKey: String
        /// Epoch seconds it was saved.
        public let addedAt: Double?
        /// Access-token expiry, epoch seconds — logins only.
        public let expiresAt: Double?
        /// Refresh-token expiry, epoch seconds — logins only.
        public let refreshExpiresAt: Double?
        /// This saved login IS the machine-wide login.
        public let isCurrentLogin: Bool
        /// Which keychain holds it (`login` or `shared`).
        public let location: String
        /// The owner marked this record for use with nobody at a terminal.
        public let unattended: Bool

        public init(
            name: String, credentialKind: String, itemKey: String, addedAt: Double?,
            expiresAt: Double?, refreshExpiresAt: Double?, isCurrentLogin: Bool, location: String,
            unattended: Bool
        ) {
            self.name = name
            self.credentialKind = credentialKind
            self.itemKey = itemKey
            self.addedAt = addedAt
            self.expiresAt = expiresAt
            self.refreshExpiresAt = refreshExpiresAt
            self.isCurrentLogin = isCurrentLogin
            self.location = location
            self.unattended = unattended
        }

        /// Hand-written for `unattended`: a sender older than the mark leaves it
        /// out, and its silence is a no.
        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            name = try container.decode(String.self, forKey: .name)
            credentialKind = try container.decode(String.self, forKey: .credentialKind)
            itemKey = try container.decode(String.self, forKey: .itemKey)
            addedAt = try container.decodeIfPresent(Double.self, forKey: .addedAt)
            expiresAt = try container.decodeIfPresent(Double.self, forKey: .expiresAt)
            refreshExpiresAt = try container.decodeIfPresent(Double.self, forKey: .refreshExpiresAt)
            isCurrentLogin = try container.decode(Bool.self, forKey: .isCurrentLogin)
            location = try container.decode(String.self, forKey: .location)
            unattended = try container.decodeIfPresent(Bool.self, forKey: .unattended) ?? false
        }
    }

    /// The answer to a ``ClaudeAccountRequestDTO``. Each operation fills the
    /// fields it is about and leaves the rest nil; a refusal never gets here — it
    /// travels as the reply's reason string instead (`XPCReply` convention).
    public struct ClaudeAccountResponseDTO: Codable, Sendable {
        /// For `usage`.
        public var accounts: ClaudeAccountsDTO?
        /// For `saved`.
        public var saved: [ClaudeSavedAccountSummaryDTO]?
        /// For `token`.
        public var token: String?
        /// Whether the app is connected to answer relayed operations. On every reply
        /// the daemon itself writes.
        public var custodianConnected: Bool?
        /// `XPCCallerTrust` verdict label for the caller, for `steno claude doctor`.
        public var callerTrust: String?
        /// A one-line confirmation for a write. Beside a `token`, something the
        /// user must know about the login it came from; the command prints it to stderr.
        /// Beside `saved`, why it could not be read which login is the current one.
        public var message: String?

        public init(
            accounts: ClaudeAccountsDTO? = nil, saved: [ClaudeSavedAccountSummaryDTO]? = nil,
            token: String? = nil,
            custodianConnected: Bool? = nil, callerTrust: String? = nil, message: String? = nil
        ) {
            self.accounts = accounts
            self.saved = saved
            self.token = token
            self.custodianConnected = custodianConnected
            self.callerTrust = callerTrust
            self.message = message
        }
    }
}
