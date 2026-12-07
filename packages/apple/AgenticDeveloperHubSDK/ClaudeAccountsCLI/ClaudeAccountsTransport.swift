import AgenticDeveloperHubSDK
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

/// Where the account command sends its requests. One method, so a test can
/// answer them from a table and the command logic runs without a daemon.
public protocol ClaudeAccountsTransport: Sendable {
    func send(
        _ request: ClaudeAccountsWire.ClaudeAccountRequestDTO
    ) async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError>
}
