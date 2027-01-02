import AgenticDeveloperHubSDK
import AgenticDeveloperHubSDKClaudeAccounts
import Foundation

/// Answers every account request from the engine in this process: no daemon,
/// no app. `claude-accounts` runs on it.
///
/// The wording is the custodian's (the app's answer to a relayed request) for
/// the keychain operations and the daemon's for `token`, with the program's
/// name where theirs named the host app's, so the same command reads the same
/// whichever transport it runs on. `usage` measures the saved accounts' quota
/// every time it is asked (``ClaudeQuotaMeasurer``), and is the one operation
/// that does.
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
    /// wait on the switch waiting on it (see `ClaudeAccountEngine.Renewer`).
    public let renew: ClaudeAccountEngine.Renewer?
    private let measurer: ClaudeQuotaMeasurer

    /// Sends one quota probe. Ephemeral, so nothing of one run is kept for the next.
    public static let liveSend: @Sendable (URLRequest) async throws -> (Data, URLResponse) = {
        try await probeSession.data(for: $0)
    }
    private static let probeSession = URLSession(configuration: .ephemeral)

    /// - Parameter send: the network step of `usage`'s quota probes, so a test
    ///   feeds replies and counts probes.
    public init(
        engine: ClaudeAccountEngine = ClaudeAccountEngine(), program: ClaudeCommandProgram = .claudeAccounts,
        renew: ClaudeAccountEngine.Renewer? = nil,
        send: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse) = ClaudeInProcessTransport.liveSend
    ) {
        self.engine = engine
        self.program = program
        self.renew = renew
        // The program's own name: a probe of `claude-accounts` is not a host app's.
        measurer = ClaudeQuotaMeasurer(engine: engine, userAgent: "\(program.name) (macOS)", send: send)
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
            case .saved:
                let listing = try await engine.completeListing()
                return .success(.init(
                    saved: listing.accounts.map(Self.summary),
                    message: listing.currentLoginFailure?.localizedDescription))
            case .switchLogin: return try await switchLogin(request)
            case .saveToken: return try await saveToken(request)
            case .saveLogin: return try await saveLogin()
            case .forget: return try await forget(request)
            case .token: return await token(request)
            case .usage: return .success(try await usage(account: request.account))
            case .refresh: return try await refresh(request)
            }
        } catch {
            return .failure(.refused(error.localizedDescription))
        }
    }

    /// The saved accounts and their token states from the listing alone: no
    /// probe, no refresh, no read of the live login's token.
    public func accountStates()
        async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        do {
            return .success(accounts(try await engine.completeListing().accounts, quotas: [], measuredAt: nil))
        } catch {
            return .failure(.refused(error.localizedDescription))
        }
    }

    /// The saved account holding `token`, read from the engine's own saved
    /// tokens: no fingerprints file, so `claude-accounts` names a pinned
    /// terminal with no host app beside it. `.unknown` when the saved
    /// accounts could not be read (the lock or the keychain refused), or only
    /// some of them could and none of those holds it.
    public func owner(ofToken token: String) async -> ClaudeTokenOwner {
        do {
            return try await engine.accountName(holdingToken: token).map(ClaudeTokenOwner.account) ?? .unrecognized
        } catch {
            return .unknown
        }
    }

    public func machineLoginIdentity() async throws -> ClaudeLoginIdentity {
        try await engine.liveLogin.profile().identity
    }

    public func setUnattended(
        _ marked: Bool, account: String
    ) async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        do {
            let changed = try await engine.setUnattended(marked, account: account)
            let state = switch (marked, changed) {
            case (true, true): "is now marked"
            case (true, false): "was already marked"
            case (false, true): "is no longer marked"
            case (false, false): "was not marked"
            }
            return .success(.init(message: "\(account) \(state) for unattended use."))
        } catch {
            return .failure(.refused(error.localizedDescription))
        }
    }

    // MARK: - Operations

    private func switchLogin(
        _ request: ClaudeAccountsWire.ClaudeAccountRequestDTO
    ) async throws -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        guard let name = request.account else { return .failure(.refused("No account named.")) }
        // Already current is the same success: the account asked for is the login.
        try await engine.switchTo(
            account: name, requiringMark: request.requiresMark ?? false, renew: renew)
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
        // The saved record's name, not a second read: the login can change after.
        let account = try await engine.saveLogin()
        return .success(.init(message: "Saved \(account.name) OAuth login"))
    }

    private func forget(
        _ request: ClaudeAccountsWire.ClaudeAccountRequestDTO
    ) async throws -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        guard let name = request.account else { return .failure(.refused("No account named.")) }
        // One per item key: the same item in both keychain locations is one
        // account, and forgetting it deletes both copies.
        var seen = Set<String>()
        let matches = try await engine.completeListing().accounts.filter {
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
        let result = await engine.tokenReporting(
            itemKey: itemKey, minimumLifetime: floor, requiringMark: request.requiresMark ?? false)
        switch result.answer {
        case .token(let token):
            let name = ClaudeCredentialKind.parse(itemKey: itemKey)?.name ?? itemKey
            return .success(.init(
                token: token, message: result.isUnstored ? "\(name): \(Self.unstoredDetail(name))" : nil))
        case .machineLogin:
            return .failure(.refused(program.machineLoginReason(itemKey)))
        case .currentLoginUnknown:
            return .failure(.refused(ClaudeAccountEngineError.currentLoginUnknown(itemKey).localizedDescription))
        case .notMarked:
            let name = ClaudeCredentialKind.parse(itemKey: itemKey)?.name ?? itemKey
            return .failure(.refused(ClaudeAccountEngineError.notMarked(name).localizedDescription))
        case .noSuchItem:
            return .failure(.refused(ClaudeAccountEngineError.noSuchItem(itemKey).localizedDescription))
        case .lockUnavailable(let reason):
            return .failure(.refused(reason))
        case .unavailable:
            let minutes = wholeNumber((floor / 60).rounded())
            let shortOf = minutes > 0 ? "no token with \(minutes) minutes of life left" : "no usable token"
            return .failure(.refused("""
                \(itemKey) has \(shortOf), and refreshing it failed — \
                see `\(program.invocation("usage"))` for its state.
                """))
        }
    }

    /// Measures `account`'s saved credentials, or every one when nil.
    private func usage(account: String?) async throws -> ClaudeAccountsWire.ClaudeAccountResponseDTO {
        let records = try await engine.completeListing().accounts.filter { account == nil || $0.name == account }
        let measured = await measurer.measure(records)
        // Measuring refreshes expired logins, so the states come from a second
        // look. It only improves the answer: the readings stand without it.
        let after = (try? await engine.listing().accounts) ?? []
        let current = Dictionary(after.map { ($0.itemKey, $0) }, uniquingKeysWith: { first, _ in first })
        return accounts(
            records.map { current[$0.itemKey] ?? $0 }, quotas: measured.readings, measuredAt: measured.measuredAt,
            unstored: measured.unstored)
    }

    private func accounts(
        _ records: [ClaudeAccountRecord], quotas: [ClaudeAccountsWire.AccountQuotaReadingDTO], measuredAt: Double?,
        unstored: Set<String> = []
    ) -> ClaudeAccountsWire.ClaudeAccountResponseDTO {
        let now = engine.now().timeIntervalSince1970
        return .init(
            accounts: ClaudeAccountsWire.ClaudeAccountsDTO(
                tokens: records.map {
                    unstored.contains($0.itemKey) ? Self.spentStatus($0) : Self.tokenStatus($0, now: now)
                }, quotas: quotas, measuredAt: measuredAt),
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
            let minutes = wholeNumber(secondsLeft / 60)
            return "\(itemKey) already has \(minutes) minutes left; nothing refreshed."
        case .unknownExpiry:
            return "\(itemKey) doesn't say when it expires; nothing refreshed."
        case .setupToken:
            return "\(itemKey) is a setup token, which never needs refreshing; nothing refreshed."
        }
    }

    // MARK: - Shapes

    /// One saved record as the custodian lists it, field for field.
    static func summary(_ record: ClaudeAccountRecord) -> ClaudeAccountsWire.ClaudeSavedAccountSummaryDTO {
        ClaudeAccountsWire.ClaudeSavedAccountSummaryDTO(
            name: record.name, credentialKind: record.kind.rawValue, itemKey: record.itemKey,
            addedAt: record.addedAt, expiresAt: record.expiresAt,
            refreshExpiresAt: record.refreshExpiresAt, isCurrentLogin: record.isCurrentLogin,
            location: record.location.rawValue, unattended: record.unattended)
    }

    /// A login refreshed a moment ago whose new pair could not be stored. The
    /// saved copy's refresh token is spent, so only logging in again helps, and
    /// this reply is the one chance to say so.
    static func spentStatus(_ record: ClaudeAccountRecord) -> ClaudeAccountsWire.ClaudeAccountTokenStatusDTO {
        .init(account: record.name, credentialKind: record.kind.rawValue, itemKey: record.itemKey, state: .spent,
              expiresAt: record.expiresAt, refreshExpiresAt: record.refreshExpiresAt,
              detail: unstoredDetail(record.name))
    }

    /// What `usage`, a start and a token all say about such a login.
    private static func unstoredDetail(_ account: String) -> String {
        "refreshed, but the new login couldn't be stored; log in as \(account) with claude and save it again"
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
