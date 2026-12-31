import Foundation

extension ClaudeAccountsWire {

    /// What the daemon makes of one saved credential's token, right now.
    ///
    /// The states are what a caller can *act* on, which is why `.spent` and
    /// `.expired` are not one case: an expired access token is a routine refresh the
    /// next round performs by itself, and a spent refresh token is a dead account
    /// that no amount of retrying will revive — it needs a browser login. Telling
    /// them apart is the difference between a status line that stays quiet and one
    /// that sends the user somewhere useful.
    public enum ClaudeTokenState: String, Codable, Sendable, CaseIterable {
        /// Good to send, with time to spare.
        case usable
        /// Was expired (or near enough); the daemon minted a fresh pair this round.
        case refreshed
        /// Expired, and no refresh has been attempted yet — the app hasn't offered a
        /// refresh token, or this is a long-lived token that simply ran out.
        case expired
        /// The refresh token is void: this account logged in or refreshed somewhere
        /// else. Nothing recovers it but a fresh login.
        case spent
        /// Anthropic rate-limited the refresh. The credential is untouched and must
        /// not be reported dead.
        case rateLimited = "rate_limited"
        /// A refresh that neither worked nor proved anything — offline, a 5xx, an
        /// unreadable reply. Try again later.
        case inconclusive
        /// A credential the daemon does not judge: a `claude setup-token` token, a
        /// login stored without an expiry, or the login Claude Code is using (or may
        /// be), which it refreshes itself and which can carry an expiry all the same.
        /// Sent as-is; a 401 from the probe is what actually answers the question.
        case unknown

        /// What a quota card or a CLI line says when it has room for three words.
        public var title: String {
            switch self {
            case .usable: return "Usable"
            case .refreshed: return "Refreshed"
            case .expired: return "Expired"
            case .spent: return "Spent elsewhere"
            case .rateLimited: return "Rate limited"
            case .inconclusive: return "Unknown — retry"
            case .unknown: return "No expiry"
            }
        }

        /// Whether this credential is worth sending to the API at all. A `.spent`
        /// login's access token may still be within its eight hours, so this is not
        /// the same question as "is the account healthy".
        public var isProbeable: Bool {
            switch self {
            case .usable, .refreshed, .unknown, .rateLimited, .inconclusive: return true
            case .expired, .spent: return false
            }
        }
    }

    /// One saved credential's token state, **with no secret in it**.
    ///
    /// This is the read surface the CLI, the status line and the Usage window get:
    /// everything the daemon knows about a credential except the credential. It is
    /// deliberately separate from `ClaudeCredentialDTO`, which carries the token
    /// and travels only inward — a single type used for both would be one field
    /// rename away from serving a refresh token over HTTP.
    public struct ClaudeAccountTokenStatusDTO: Codable, Sendable, Equatable {
        /// The account name (an email).
        public let account: String
        /// ``ClaudeCredentialKind``'s raw value, or nil for a credential whose kind
        /// the pushing client never named.
        public let credentialKind: String?
        /// The keychain item it lives in — the same address a rotation is written
        /// back to, so a caller can tell two records of the same email apart.
        public let itemKey: String?
        /// ``ClaudeTokenState``'s raw value. A raw string rather than the enum so a
        /// client older than a state this daemon knows about still decodes the rest.
        public let state: String
        /// Epoch seconds the access token dies, when it says.
        public let expiresAt: Double?
        /// Epoch seconds the *refresh* token dies, when it says. Worth surfacing on
        /// its own: an account whose refresh token has expired is one the user has to
        /// log into again, which no timer is going to fix.
        public let refreshExpiresAt: Double?
        /// Seconds until `expiresAt`, negative once it's past. Computed daemon-side so
        /// every client agrees on "now" — a status line and a menu drawn a second
        /// apart shouldn't disagree about whether a token is alive.
        public let secondsRemaining: Double?
        /// Why, in one line, when the state is anything but `.usable`. Never contains
        /// a token.
        public let detail: String?

        public init(
            account: String, credentialKind: String? = nil, itemKey: String? = nil,
            state: ClaudeTokenState, expiresAt: Double? = nil, refreshExpiresAt: Double? = nil,
            secondsRemaining: Double? = nil, detail: String? = nil
        ) {
            self.account = account
            self.credentialKind = credentialKind
            self.itemKey = itemKey
            self.state = state.rawValue
            self.expiresAt = expiresAt
            self.refreshExpiresAt = refreshExpiresAt
            self.secondsRemaining = secondsRemaining
            self.detail = detail
        }

        /// The state as this build understands it, or `.unknown` for one it doesn't.
        public var tokenState: ClaudeTokenState {
            ClaudeTokenState(rawValue: state) ?? .unknown
        }

        /// The same status with `secondsRemaining` counted against `now`.
        ///
        /// A status is decided once, when the app pushes, and then read for as long
        /// as five minutes — so a countdown frozen at decision time would tell a
        /// caller a token has four hours left when it has three and a half. Everything
        /// else here is a judgment that only a new evaluation can change; this one
        /// field is arithmetic, so it is redone whenever somebody reads.
        public func counting(from now: Date) -> ClaudeAccountTokenStatusDTO {
            ClaudeAccountTokenStatusDTO(
                account: account,
                credentialKind: credentialKind,
                itemKey: itemKey,
                state: tokenState,
                expiresAt: expiresAt,
                refreshExpiresAt: refreshExpiresAt,
                secondsRemaining: expiresAt.map { $0 - now.timeIntervalSince1970 },
                detail: detail
            )
        }
    }

    /// The whole account picture the CLI reads: what the daemon makes of each saved
    /// credential's token, and the quota it last measured with it.
    ///
    /// One document rather than two endpoints because the two answers are read
    /// together — "why is this account at 0%" is answered by the quota row *or* by
    /// the token being spent, and a caller that had to correlate two fetches would
    /// get that wrong on the one round where they disagree.
    public struct ClaudeAccountsDTO: Codable, Sendable {
        public let tokens: [ClaudeAccountTokenStatusDTO]
        public let quotas: [AccountQuotaReadingDTO]
        /// Epoch seconds of the last completed probe round, or nil if none has run.
        public let measuredAt: Double?

        public init(
            tokens: [ClaudeAccountTokenStatusDTO], quotas: [AccountQuotaReadingDTO],
            measuredAt: Double? = nil
        ) {
            self.tokens = tokens
            self.quotas = quotas
            self.measuredAt = measuredAt
        }
    }
}
