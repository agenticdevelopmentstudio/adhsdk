import AgenticDeveloperHubSDK
import AgenticDeveloperHubSDKClaudeAccounts
import Foundation

/// Answers every account request from the engine in this process: no daemon,
/// no app. `claude-accounts` runs on it.
///
/// The wording is the custodian's (the app's answer to a relayed request) for
/// the keychain operations and the daemon's for `token`, with the program's
/// name where theirs named the host app's, so the same command reads the same
/// whichever transport it runs on. What it cannot give is what only a daemon
/// measures: `usage` carries no quota readings.
public struct ClaudeInProcessTransport: ClaudeAccountsTransport {
    public let engine: ClaudeAccountEngine
    public let program: ClaudeCommandProgram
    /// Renews the target of a `switch` before it is installed; nil renews
    /// through the engine's own refresher (what `claude-accounts` uses).
    /// A host app that renews through its daemon passes that renewal, so a
    /// switch relayed through the app renews as it always has.
    ///
    /// **It must never take the credentials lock.** It runs while the switch
    /// holds that lock; a renewer served by another process that took it would
    /// wait on the switch waiting on it (see ``ClaudeAccountEngine/Renewer``).
    public let renew: ClaudeAccountEngine.Renewer?

    public init(
        engine: ClaudeAccountEngine = ClaudeAccountEngine(), program: ClaudeCommandProgram = .claudeAccounts,
        renew: ClaudeAccountEngine.Renewer? = nil
    ) {
        self.engine = engine
        self.program = program
        self.renew = renew
    }

    /// The caller trust `usage` reports: there is no boundary to judge.
    public static let callerTrust = "in-process"

    /// A request still in its wire form, decoded with `decoder` first.
    public func send(
        encoded body: Data, using decoder: JSONDecoder
    ) async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        guard let request = try? decoder.decode(ClaudeAccountsWire.ClaudeAccountRequestDTO.self, from: body) else {
            return .failure(.refused("The request didn't decode — is the caller older or newer than this library?"))
        }
        return await send(request)
    }

    public func send(
        _ request: ClaudeAccountsWire.ClaudeAccountRequestDTO
    ) async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        do {
            switch request.operation {
            case .saved: return .success(.init(saved: try await engine.listing().accounts.map(Self.summary)))
            case .switchLogin: return try await switchLogin(request)
            case .saveToken: return try await saveToken(request)
            case .saveLogin: return try await saveLogin()
            case .forget: return try await forget(request)
            case .token: return await token(request)
            case .usage: return .success(try await usage())
            case .refresh: return try await refresh(request)
            }
        } catch {
            return .failure(.refused(error.localizedDescription))
        }
    }

    /// The saved account holding `token`, read from the engine's own saved
    /// tokens: no fingerprints file, so `claude-accounts` names a pinned
    /// terminal with no host app beside it. `.unknown` when the saved
    /// accounts could not be read (the lock or the keychain refused).
    public func owner(ofToken token: String) async -> ClaudeTokenOwner {
        do {
            return try await engine.accountName(holdingToken: token).map(ClaudeTokenOwner.account) ?? .unrecognized
        } catch {
            return .unknown
        }
    }

    // MARK: - Operations

    private func switchLogin(
        _ request: ClaudeAccountsWire.ClaudeAccountRequestDTO
    ) async throws -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        guard let name = request.account else { return .failure(.refused("No account named.")) }
        // Already current is the same success: the account asked for is the login.
        try await engine.switchTo(account: name, renew: renew)
        return .success(.init(message: "Claude Code is now logged in as \(name)."))
    }

    private func saveToken(
        _ request: ClaudeAccountsWire.ClaudeAccountRequestDTO
    ) async throws -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        guard let name = request.account, let token = request.token, !token.isEmpty else {
            return .failure(.refused("Saving a token needs an account name and a token."))
        }
        try await engine.saveToken(name: name, token: token)
        return .success(.init(message: "Saved a setup token for \(name)."))
    }

    private func saveLogin() async throws
        -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        try await engine.saveLogin()
        let email = engine.liveLogin.identity().email
        return .success(.init(message: "Saved the machine-wide login\(email.isEmpty ? "" : " (\(email))")."))
    }

    private func forget(
        _ request: ClaudeAccountsWire.ClaudeAccountRequestDTO
    ) async throws -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        guard let name = request.account else { return .failure(.refused("No account named.")) }
        // One per item key: the same item in both keychain locations is one
        // account, and forgetting it deletes both copies.
        var seen = Set<String>()
        let matches = try await engine.listing().accounts.filter {
            $0.name == name && (request.credentialKind == nil || $0.kind.rawValue == request.credentialKind)
                && seen.insert($0.itemKey).inserted
        }
        guard let record = matches.first else {
            // The command resolved the name against the saved accounts first,
            // so a name that is gone now was forgotten by an earlier delivery.
            return .success(.init(message: "\(name) is already forgotten."))
        }
        guard matches.count == 1 else {
            return .failure(.refused(
                "\(name) has both a login and a setup token saved — say which: --login or --token."))
        }
        try await engine.forget(itemKey: record.itemKey)
        return .success(.init(message: "Forgot \(record.itemKey)."))
    }

    private func token(
        _ request: ClaudeAccountsWire.ClaudeAccountRequestDTO
    ) async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        guard let itemKey = request.itemKey else { return .failure(.refused("No saved credential named.")) }
        let floor = request.minimumLifetime ?? 0
        switch await engine.token(itemKey: itemKey, minimumLifetime: floor) {
        case .token(let token):
            return .success(.init(token: token))
        case .machineLogin:
            return .failure(.refused(machineLoginReason(itemKey)))
        case .noSuchItem:
            return .failure(.refused(ClaudeAccountEngineError.noSuchItem(itemKey).localizedDescription))
        case .lockUnavailable(let reason):
            return .failure(.refused(reason))
        case .unavailable:
            let minutes = Int((floor / 60).rounded())
            let shortOf = minutes > 0 ? "no token with \(minutes) minutes of life left" : "no usable token"
            return .failure(.refused("""
                \(itemKey) has \(shortOf), and refreshing it failed — \
                see `\(program.invocation("usage"))` for its state.
                """))
        }
    }

    private func usage() async throws -> ClaudeAccountsWire.ClaudeAccountResponseDTO {
        let now = engine.now().timeIntervalSince1970
        let tokens = try await engine.listing().accounts.map { record in
            Self.tokenStatus(record, now: now)
        }
        return .init(
            accounts: ClaudeAccountsWire.ClaudeAccountsDTO(tokens: tokens, quotas: [], measuredAt: nil),
            custodianConnected: true, callerTrust: Self.callerTrust)
    }

    private func refresh(
        _ request: ClaudeAccountsWire.ClaudeAccountRequestDTO
    ) async throws -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        guard let itemKey = request.itemKey else { return .failure(.refused("No saved credential named.")) }
        let result = try await engine.refreshReporting(
            itemKey: itemKey, ensuringLifetime: request.minimumLifetime ?? 0)
        return .success(.init(message: Self.refreshMessage(itemKey, result.outcome)))
    }

    /// What a refresh did, in words: "Refreshed" only when the token endpoint
    /// was actually called.
    static func refreshMessage(_ itemKey: String, _ outcome: ClaudeRefreshOutcome) -> String {
        switch outcome {
        case .refreshed(stored: true):
            return "Refreshed \(itemKey)."
        case .refreshed(stored: false):
            return "Refreshed \(itemKey), but couldn't store the new login in the keychain — "
                + "the saved copy still holds the old one, whose refresh token is now spent."
        case .alreadyFresh(let secondsLeft):
            let minutes = Int(secondsLeft / 60)
            return "\(itemKey) already has \(minutes) minutes left; nothing refreshed."
        case .unknownExpiry:
            return "\(itemKey) doesn't say when it expires; nothing refreshed."
        case .setupToken:
            return "\(itemKey) is a setup token, which never needs refreshing; nothing refreshed."
        }
    }

    // MARK: - Shapes

    /// The daemon's sentence for the machine-wide login, with this program's name.
    func machineLoginReason(_ itemKey: String) -> String {
        """
        \(itemKey) is the machine-wide login — Claude Code refreshes it, so a terminal can't be pinned \
        to it. Every terminal without a pin already uses it; `\(program.invocation("clear"))` removes a pin, \
        or save a setup token for the account (`\(program.invocation("save"))`) to pin that instead.
        """
    }

    /// One saved record as the custodian lists it, field for field.
    static func summary(_ record: ClaudeAccountRecord) -> ClaudeAccountsWire.ClaudeSavedAccountSummaryDTO {
        ClaudeAccountsWire.ClaudeSavedAccountSummaryDTO(
            name: record.name, credentialKind: record.kind.rawValue, itemKey: record.itemKey,
            addedAt: record.addedAt, expiresAt: record.expiresAt,
            refreshExpiresAt: record.refreshExpiresAt, isCurrentLogin: record.isCurrentLogin,
            location: record.location.rawValue)
    }

    /// A saved record's token state, judged from the record alone: a setup
    /// token or an unknown expiry is `unknown`, a past expiry `expired`, the
    /// rest `usable` with the seconds they have left.
    static func tokenStatus(
        _ record: ClaudeAccountRecord, now: Double
    ) -> ClaudeAccountsWire.ClaudeAccountTokenStatusDTO {
        let base = (account: record.name, kind: record.kind.rawValue, itemKey: record.itemKey)
        guard record.kind == .oauth, let expiry = record.expiresAt else {
            return .init(account: base.account, credentialKind: base.kind, itemKey: base.itemKey, state: .unknown,
                         expiresAt: record.expiresAt, refreshExpiresAt: record.refreshExpiresAt)
        }
        let left = expiry - now
        return .init(
            account: base.account, credentialKind: base.kind, itemKey: base.itemKey,
            state: left > 0 ? .usable : .expired, expiresAt: expiry, refreshExpiresAt: record.refreshExpiresAt,
            secondsRemaining: left > 0 ? left : nil)
    }
}
