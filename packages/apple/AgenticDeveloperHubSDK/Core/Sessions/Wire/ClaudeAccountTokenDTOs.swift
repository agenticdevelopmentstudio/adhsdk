import Foundation

extension Sessions {

    // Moved to AgenticDeveloperHubSDK's `ClaudeAccountsWire` with the account
    // engine; the `Sessions.` names stay for every caller.
    public typealias ClaudeTokenState = ClaudeAccountsWire.ClaudeTokenState
    public typealias ClaudeAccountTokenStatusDTO = ClaudeAccountsWire.ClaudeAccountTokenStatusDTO
    public typealias ClaudeAccountsDTO = ClaudeAccountsWire.ClaudeAccountsDTO

    /// A login the daemon just rotated, on its way back to the process that can
    /// store it.
    ///
    /// **A refresh token is single-use**, so the pair in here is the only copy of
    /// that login that still works: the one it replaced was voided the instant the
    /// token endpoint answered. It goes back down the very connection that supplied
    /// it, in the reply to the call that asked for the evaluation, because that is
    /// the one path guaranteed to reach the process holding the keychain item — and
    /// the one path that hands it to nobody else.
    public struct ClaudeRotatedCredentialDTO: Codable, Sendable {
        /// The keychain item to write it into.
        public let itemKey: String
        /// The account name, for logging and for a caller that addresses by name.
        public let account: String
        /// The fresh pair, to be stored before anything else is allowed to fail.
        public let oauth: ClaudeOAuthCredential

        public init(itemKey: String, account: String, oauth: ClaudeOAuthCredential) {
            self.itemKey = itemKey
            self.account = account
            self.oauth = oauth
        }
    }

    /// What the daemon answers when the app hands over its saved credentials.
    ///
    /// `rotated` is the urgent half: it holds logins whose single-use refresh tokens
    /// have already been spent, so the pair in there is the only copy that still
    /// works and the caller MUST store every one of them before doing anything that
    /// can fail. Arriving at all is the acceptance — a reply the app never gets is a
    /// thrown error, not a field.
    ///
    /// The secret-free per-credential summary is deliberately **not** here. It is one
    /// document, served by `GET /accounts` alongside the quota readings it has to be
    /// read with, and a second copy riding back on the push would be a copy nobody
    /// reads and everybody has to keep in step.
    public struct ClaudeCredentialEvaluationDTO: Codable, Sendable {
        /// Whether the set differed from the one already held — which is also when
        /// the quota cache was invalidated, so the next render measures.
        public let changed: Bool
        /// Logins rotated during this evaluation. Store every one of them.
        public let rotated: [ClaudeRotatedCredentialDTO]

        public init(changed: Bool, rotated: [ClaudeRotatedCredentialDTO] = []) {
            self.changed = changed
            self.rotated = rotated
        }
    }

    /// What the daemon made of a request to renew one saved login — the answer to
    /// "is this login still good, and if so, here is a fresh eight hours of it".
    ///
    /// Asked when the app is about to install a saved login as Claude Code's own:
    /// renewing then hands `claude` a full access-token lifetime instead of whatever
    /// was left of the saved one, and it proves the refresh token is alive before it
    /// is installed rather than after — a spent one is the "login expired" `claude`
    /// would otherwise report on its first request.
    ///
    /// **`oauth`, when present, is the only copy of the login that still works.** The
    /// refresh token it replaced was voided when the endpoint answered, so the caller
    /// MUST store it before doing anything else that can fail.
    public struct ClaudeLoginRenewalDTO: Codable, Sendable {
        /// ``ClaudeTokenState``'s raw value: `.refreshed` with `oauth`, or `.spent`,
        /// `.rateLimited` or `.inconclusive` without. A raw string for the same reason
        /// as ``ClaudeAccountTokenStatusDTO/state``.
        public let state: String
        /// The fresh pair, when the renewal worked.
        public let oauth: ClaudeOAuthCredential?
        /// Why, in one line, when it didn't. Never contains a token.
        public let detail: String?
        /// True only when the failed renewal certainly left the refresh token
        /// unspent — a rate limit, or a request that never left the Mac. A timeout,
        /// a 5xx or an unreadable reply may have rotated the pair server-side and
        /// lost the answer, so those are `false`, and the saved pair must not be
        /// installed as if it still worked. Absent (an older daemon) reads `false`.
        public let tokenUntouched: Bool?

        public init(
            state: ClaudeTokenState, oauth: ClaudeOAuthCredential? = nil, detail: String? = nil,
            tokenUntouched: Bool = false
        ) {
            self.state = state.rawValue
            self.oauth = oauth
            self.detail = detail
            self.tokenUntouched = tokenUntouched
        }

        /// Whether the saved pair is certainly still the live one after this reply.
        public var leftTokenUntouched: Bool { tokenUntouched ?? false }

        /// The state as this build understands it, or `.inconclusive` for one it
        /// doesn't — never a reason to refuse a login.
        public var tokenState: ClaudeTokenState {
            ClaudeTokenState(rawValue: state) ?? .inconclusive
        }
    }

}
