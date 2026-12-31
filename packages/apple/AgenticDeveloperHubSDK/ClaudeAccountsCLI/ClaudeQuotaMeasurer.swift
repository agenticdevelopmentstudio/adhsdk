import AgenticDeveloperHubSDK
import AgenticDeveloperHubSDKClaudeAccounts
import Foundation

/// Measures saved credentials' quota in this process, for the standalone tool:
/// no daemon, no app and no file of theirs.
///
/// Every credential is prepared first, one at a time under the credentials
/// lock, then each one with a working token is probed once, all together and
/// with no lock held. A credential that fails either step gets a reading that
/// says why, and the others are unaffected.
struct ClaudeQuotaMeasurer: Sendable {

    /// The network step, so a test can feed any reply and count probes.
    typealias Send = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    /// One round's answer.
    struct Measurement: Sendable {
        /// One per credential, in the order they were given.
        let readings: [ClaudeAccountsWire.AccountQuotaReadingDTO]
        /// The instant every burn rate in `readings` was computed at, epoch
        /// seconds; nil when there was nothing to measure.
        let measuredAt: Double?
        /// The credentials whose login was refreshed and could not be stored, by
        /// item key. What is saved of each holds a spent refresh token.
        let unstored: Set<String>
    }

    /// A token to probe with, and whether getting it left the saved login spent.
    private struct WorkingToken {
        let token: String
        var isUnstored = false
    }

    let engine: ClaudeAccountEngine
    let userAgent: String
    let send: Send

    func measure(_ records: [ClaudeAccountRecord]) async -> Measurement {
        guard !records.isEmpty else { return Measurement(readings: [], measuredAt: nil, unstored: []) }
        var prepared: [Result<WorkingToken, ProbeFailure>] = []
        for record in records { prepared.append(await workingToken(itemKey: record.itemKey)) }
        let outcomes = await probeAll(prepared)
        let instant = engine.now()
        let readings = zip(records, outcomes).map { record, outcome in
            switch outcome {
            case .success(let headers):
                ClaudeAccountsWire.AccountQuotaReadingDTO(
                    account: record.name, credentialKind: record.kind.rawValue, headers: headers, now: instant)
            case .failure(let failure):
                ClaudeAccountsWire.AccountQuotaReadingDTO(
                    account: record.name, credentialKind: record.kind.rawValue, errorText: failure.text)
            }
        }
        let unstored = zip(records, prepared).filter { (try? $0.1.get())?.isUnstored == true }.map(\.0.itemKey)
        return Measurement(
            readings: readings, measuredAt: instant.timeIntervalSince1970, unstored: Set(unstored))
    }

    // MARK: - A token to probe with

    /// Why a credential has no reading, already worded for one.
    private struct ProbeFailure: Error { let text: String }

    private enum TokenError: LocalizedError {
        case noSavedToken
        case currentLoginExpired
        case currentLoginUnknown

        var errorDescription: String? {
            switch self {
            case .noSavedToken: "no saved token"
            case .currentLoginExpired: "login expired; Claude Code renews it when it next runs"
            // Short: a reading's error text is cut at 60 characters.
            case .currentLoginUnknown: "can't tell if Claude Code uses this login; not refreshed"
            }
        }
    }

    private func workingToken(itemKey: String) async -> Result<WorkingToken, ProbeFailure> {
        do {
            return .success(try await token(itemKey: itemKey))
        } catch ClaudeAccountEngineError.currentLoginUnknown {
            return .failure(ProbeFailure(text: TokenError.currentLoginUnknown.localizedDescription))
        } catch let error as ClaudeOAuthRefreshError {
            return .failure(ProbeFailure(text: error.shortText))
        } catch {
            return .failure(ProbeFailure(text: error.localizedDescription.shortened()))
        }
    }

    /// The token to probe `itemKey` with, read under one hold of the lock (it is
    /// re-entrant, so the engine's refresh inside it does not wait on itself).
    ///
    /// Whether the record is the machine-wide login is the engine's answer, asked
    /// here and not taken from the listing, so a switch in between cannot put one account's numbers
    /// under another's name.
    private func token(itemKey: String) async throws -> WorkingToken {
        try await engine.lock.withLock(timeout: engine.lockTimeout) {
            guard let saved = try await engine.vault.contents().first(where: { $0.itemKey == itemKey })?.account else {
                throw ClaudeAccountEngineError.noSuchItem(itemKey)
            }
            guard saved.revealableToken?.isEmpty == false else { throw TokenError.noSavedToken }
            switch await engine.machineLoginMatch(saved) {
            case .named: return WorkingToken(token: try token(of: try await engine.liveLogin.credential()))
            case .sameToken(let live): return WorkingToken(token: try token(of: live))
            case .notCurrent, .unknown: break
            }
            // Refreshes only an expired login, and never one that may be the
            // machine-wide login; a setup token comes back as saved.
            let working = try await engine.refreshReporting(itemKey: itemKey, ensuringLifetime: 0)
            guard let token = working.account.revealableToken, !token.isEmpty else { throw TokenError.noSavedToken }
            return WorkingToken(token: token, isUnstored: working.outcome == .refreshed(stored: false))
        }
    }

    /// The machine-wide login's own access token. Read, never refreshed: its
    /// refresh token is Claude Code's to spend. The saved copy is no substitute,
    /// since it goes stale whenever Claude Code refreshes.
    private func token(of live: ClaudeOAuthCredential?) throws -> String {
        guard let live, !live.accessToken.isEmpty else {
            throw ClaudeCredentialBlobError.noLogin
        }
        if let expiry = live.expirySeconds, expiry < engine.now().timeIntervalSince1970 {
            throw TokenError.currentLoginExpired
        }
        return live.accessToken
    }

    // MARK: - Probing

    private func probeAll(
        _ prepared: [Result<WorkingToken, ProbeFailure>]
    ) async -> [Result<[String: String], ProbeFailure>] {
        await withTaskGroup(of: (Int, Result<[String: String], ProbeFailure>).self) { group in
            for (index, token) in prepared.enumerated() {
                group.addTask {
                    switch token {
                    case .success(let working): (index, await probe(token: working.token))
                    case .failure(let failure): (index, .failure(failure))
                    }
                }
            }
            var outcomes: [Int: Result<[String: String], ProbeFailure>] = [:]
            for await (index, outcome) in group { outcomes[index] = outcome }
            return prepared.indices.compactMap { outcomes[$0] }
        }
    }

    private func probe(token: String) async -> Result<[String: String], ProbeFailure> {
        do {
            let (_, response) = try await send(ClaudeQuotaProbe.request(token: token, userAgent: userAgent))
            return .success(try ClaudeQuotaProbe.headers(from: response, token: token))
        } catch {
            return .failure(ProbeFailure(text: ClaudeQuotaProbe.errorText(for: error, token: token)))
        }
    }
}
