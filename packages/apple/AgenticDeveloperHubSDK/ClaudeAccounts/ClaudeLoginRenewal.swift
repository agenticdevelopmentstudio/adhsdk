import AgenticDeveloperHubSDKCore
import Foundation

/// How an attempt to renew a saved login ended — and, for every failure, what
/// the attempt may have done to the saved refresh token.
public enum ClaudeLoginRenewal: Sendable {
    /// The renewer was never reached, so the saved login is exactly as good as
    /// it was.
    case unreached
    /// The request went out and its answer was lost; the refresh token may have
    /// been rotated server-side. `reason` says where it was lost.
    case lost(reason: String)
    /// Renewed: `credential` is the fresh pair, and the saved one is void.
    case refreshed(ClaudeOAuthCredential?)
    /// The saved refresh token was already spent.
    case spent
    /// Anything else. `leftTokenUntouched` is true only when the attempt
    /// certainly did not spend the refresh token.
    case failed(reason: String, leftTokenUntouched: Bool)
}
