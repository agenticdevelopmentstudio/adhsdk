import AgenticDeveloperHubAuth
import Foundation
import OpenAPIRuntime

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
    /// Nothing else is told. A ``SessionController`` reading the same store
    /// keeps its state, its cached user and its `onChange` as they were until
    /// its next `restore()`, so sign in through the controller when one is
    /// live, and call this only with a client whose store no controller
    /// watches (an app that keeps its own session, as the phone persona apps
    /// do).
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
    ///   what `browser` or `ADHClient.exchangeOAuthCode` throws. The
    ///   backend's own verdict on the code (a `SessionError`) is thrown as
    ///   itself even when the task was cancelled while it was on its way.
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
            do {
                return try await client.exchangeOAuthCode(result.code, userAgent: result.userAgent)
            } catch where shouldRetryExchange(after: error) {
                try Task.checkCancellation()
                return try await client.exchangeOAuthCode(result.code, userAgent: result.userAgent)
            }
        } catch where isCancellation(error) {
            // URLSession reports a cancelled request as `URLError.cancelled`;
            // the caller is promised `CancellationError` either way.
            throw CancellationError()
        }
    }

    /// Whether `error` is the exchange giving way to a cancellation: the
    /// task's own, or the request's.
    ///
    /// The error's own type decides first. A `CancellationError` or a
    /// cancelled request always counts. The backend's answer never counts:
    /// a `SessionError` such as a refused code, or a `DecodingError` from a
    /// body that did not decode, so a cancellation that lands while the
    /// backend is refusing the code does not hide the refusal. Any other
    /// failure counts when the calling task was cancelled, since that is what
    /// cut it short. That includes transport errors that are not `URLError`s
    /// (a `POSIXError`, a custom transport's or middleware's own error),
    /// because a client may run over a transport other than URLSession.
    /// A `ClientError` is looked through to the error it wraps.
    static func isCancellation(_ error: any Error) -> Bool {
        switch unwrapped(error) {
        case is CancellationError: return true
        case let error as URLError where error.code == .cancelled: return true
        case is SessionError, is DecodingError: return false
        default: return Task.isCancelled
        }
    }

    /// Whether a failed exchange may be sent again with the same code. Only a
    /// connection that failed before the request went out qualifies (no
    /// network, a host that could not be found or reached, a TLS handshake
    /// that failed), because only then is the code certainly unused.
    ///
    /// Everything else is not retried: an answer of any kind (a
    /// `SessionError`, a body that did not decode), a cancellation, and a
    /// failure after the request may have been sent (a timeout, a connection
    /// lost mid-answer), since the backend may already have redeemed the
    /// single-use code and a second try could only be refused.
    /// A `ClientError` is looked through to the error it wraps.
    public static func shouldRetryExchange(after error: any Error) -> Bool {
        guard let error = unwrapped(error) as? URLError else { return false }
        return preSendFailures.contains(error.code)
    }

    /// A `ClientError` is the generated client's envelope, not a failure in
    /// its own right: the error worth classifying is always the one it wraps,
    /// however many layers deep.
    static func unwrapped(_ error: any Error) -> any Error {
        guard let clientError = error as? ClientError else { return error }
        return unwrapped(clientError.underlyingError)
    }

    /// The `URLError` codes that mean the request never left the device.
    private static let preSendFailures: Set<URLError.Code> = [
        .notConnectedToInternet, .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost,
        .secureConnectionFailed, .dataNotAllowed, .internationalRoamingOff, .callIsActive
    ]
}
