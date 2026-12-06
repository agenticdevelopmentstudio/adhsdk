import AgenticDeveloperHubSDKCore
import Foundation

/// What `ClaudeAuthStore` needs from the app that hosts it: its settings, and
/// the two things only the app's own processes can do around a switch.
@MainActor
public protocol ClaudeAuthStoreDelegate: AnyObject {

    /// Whether a new machine-wide login is saved without asking.
    var autoSavesLogins: Bool { get }

    /// Runs `body` with every background credential round held off.
    ///
    /// A switch renews the target login, and a round refreshing that same
    /// login meanwhile would spend its refresh token twice. An app with no
    /// such rounds just runs `body`.
    func holdingCredentialRounds(_ body: () async throws -> Void) async throws

    /// Renews `saved` before a switch installs it — proving its refresh token
    /// is alive, and giving `claude` a full-length access token.
    func renewLogin(_ saved: ClaudeOAuthCredential) async -> ClaudeLoginRenewal
}
