import AgenticDeveloperHubSDK
import AgenticDeveloperHubSDKClaudeAccounts
import Foundation

/// Why a request got no answer.
public enum ClaudeAccountsTransportError: Error, LocalizedError, Equatable {
    /// Whoever answers was never reached — not running, or not this protocol.
    /// `service` names it (a host app's daemon, say).
    case unreachable(String, service: String)
    /// It answered no, and said why.
    case refused(String)

    public var message: String {
        switch self {
        case .unreachable(let reason, let service): "cannot reach \(service): \(reason)"
        case .refused(let reason): reason
        }
    }

    public var errorDescription: String? { message }
}

/// Whose saved credential a token is, as far as a lookup could tell.
public enum ClaudeTokenOwner: Sendable, Equatable {
    /// A saved account holds this token.
    case account(String)
    /// Every saved account was read and none holds it.
    case unrecognized
    /// No lookup could run (nothing to look in, or the store didn't answer), or
    /// some saved accounts could not be read and none of the others holds it.
    /// Saying the token is unrecognized then would be a claim nobody checked.
    case unknown
}

/// Where the account command sends its requests. A test answers them from a
/// table, so the command logic runs without a daemon.
public protocol ClaudeAccountsTransport: Sendable {
    func send(
        _ request: ClaudeAccountsWire.ClaudeAccountRequestDTO
    ) async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError>

    /// The `usage` reply for a command that needs the saved accounts and their
    /// token states, not a measurement. The default sends a plain `usage`
    /// request, which a daemon answers from its cache; a transport that would
    /// measure to answer `usage` answers this one without measuring.
    func accountStates() async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError>

    /// Which saved account holds `token`, asked of the store this transport
    /// reaches. A transport that reads the saved tokens answers `.account` or
    /// `.unrecognized`; one that never sees them (a daemon that relays to an
    /// app) answers `.unknown`, the default, and the command names the token
    /// from the terminal's fingerprints file alone.
    func owner(ofToken token: String) async -> ClaudeTokenOwner

    /// Who `~/.claude.json` names, for a command that is about to say nobody is
    /// logged in. Empty when it names no account; throws when it is there and
    /// can't be read, which is not the same. The default reads this Mac's file.
    func machineLoginIdentity() async throws -> ClaudeLoginIdentity

    /// Marks `account` for unattended use, or unmarks it.
    ///
    /// Not a request, so nothing that relays requests can carry it: only the
    /// command, run at a terminal, reaches a transport that does this. The
    /// default refuses.
    func setUnattended(
        _ marked: Bool, account: String
    ) async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError>
}

extension ClaudeAccountsTransport {
    public func accountStates()
        async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        await send(ClaudeAccountsWire.ClaudeAccountRequestDTO(operation: .usage))
    }

    public func owner(ofToken token: String) async -> ClaudeTokenOwner { .unknown }

    public func machineLoginIdentity() async throws -> ClaudeLoginIdentity {
        try await ClaudeLoginIdentity.profile().identity
    }

    public func setUnattended(
        _ marked: Bool, account: String
    ) async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        .failure(.refused("Accounts can be marked only with \(ClaudeCommandProgram.claudeAccounts.name)."))
    }
}
