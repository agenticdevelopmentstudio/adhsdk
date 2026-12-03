import AgenticDeveloperHubAuth
import Foundation

/// The browser sign-in round trip: open the backend's sign-in page in a
/// browser, take the exchange code it hands back, and redeem the code for a
/// session on `client`.
///
/// ``SessionController`` runs it against its environment's client. An app
/// that keeps its own `ADHClient` (one whose transport is an in-process
/// daemon, say) runs it directly, so the round trip, the `User-Agent`
/// forwarding and the retry rule live in one place.
public enum BrowserSignIn {
    /// Where the browser starts.
    public enum Destination: Sendable, Equatable {
        /// A hub sign-in provider's own page (`/oauth/signin/start`).
        case provider(SocialProvider)
        /// The hub's hosted login page (`/oauth/signin/authorize`), which
        /// offers every sign-in method.
        case hostedLogin
    }

    /// Runs the round trip and redeems the code it yields; the session lands
    /// in `client`'s session store.
    ///
    /// The `userAgent` that comes back with the code is not decoration: the
    /// backend binds the code to whoever received it, so the exchange must
    /// present the *browser's* header rather than the app's (see
    /// ``SignInConfiguration`` and ``LoopbackAuthServer``).
    ///
    /// The exchange is retried once, and only when
    /// ``shouldRetryExchange(after:)`` says the backend can't have taken the
    /// code: the code is single-use even when it is refused.
    ///
    /// - Throws: `CancellationError` when the person closed the browser or the
    ///   calling task was cancelled before the code was redeemed; otherwise
    ///   what `browser` or `ADHClient.exchangeOAuthCode` throws.
    public static func signIn(
        to destination: Destination,
        configuration: SignInConfiguration,
        using browser: any SocialSignInProvider,
        client: ADHClient
    ) async throws -> Components.Schemas.User {
        let result = try await browser.authenticate(
            SocialSignInRequest(
                makeStartURL: { returnURL in
                    switch destination {
                    case .provider(let provider):
                        configuration.socialStartURL(provider: provider, returnURL: returnURL)
                    case .hostedLogin:
                        configuration.webSignInStartURL(returnURL: returnURL)
                    }
                },
                callbackScheme: configuration.callbackScheme,
                dismissURL: configuration.callbackURL
            )
        )
        // A code that lands after the caller gave up must not sign in.
        try Task.checkCancellation()
        do {
            return try await client.exchangeOAuthCode(result.code, userAgent: result.userAgent)
        } catch where shouldRetryExchange(after: error) {
            try Task.checkCancellation()
            return try await client.exchangeOAuthCode(result.code, userAgent: result.userAgent)
        }
    }

    /// Whether a failed exchange may be sent again with the same code. Only a
    /// failure that never reached the backend qualifies, so the code is still
    /// unused:
    ///
    /// - a `SessionError` means the backend answered, and the code is spent;
    /// - a `DecodingError` means it answered 200 with a body that did not
    ///   decode, so the code is spent too;
    /// - a cancellation (`CancellationError`, `URLError.cancelled`) is the
    ///   caller giving up, not a failure to recover from.
    ///
    /// Everything else is the transport failing before an answer.
    public static func shouldRetryExchange(after error: any Error) -> Bool {
        switch error {
        case is SessionError, is DecodingError, is CancellationError:
            false
        case let error as URLError where error.code == .cancelled:
            false
        default:
            true
        }
    }
}
