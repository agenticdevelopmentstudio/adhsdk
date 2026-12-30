import Foundation

/// The one request that measures a saved Claude credential's quota, and the one
/// reading of its reply.
///
/// Anthropic reports a subscription's 5-hour and 7-day usage only in the
/// `anthropic-ratelimit-unified-*` headers of a real completion, so the probe
/// asks the cheapest model for one token of output and reads the headers. No
/// metadata endpoint carries them.
///
/// The daemon's quota cache and `claude-accounts usage` both call this, and
/// neither has a copy. The send itself is each caller's own. Nothing here logs,
/// and the reply's body is never looked at.
public enum ClaudeQuotaProbe {

    private static let url = URL(string: "https://api.anthropic.com/v1/messages")!
    private static let timeout: TimeInterval = 15
    private static let version = "2023-06-01"
    private static let body = Data(
        #"{"model":"claude-haiku-4-5","max_tokens":1,"messages":[{"role":"user","content":"."}]}"#.utf8)

    private static let errorDomain = "AccountQuota"
    private static let refusalStatuses: Set<Int> = [401, 403]
    /// What an error text shows where the token stood.
    private static let redaction = "[token]"

    /// The probe for the credential `token` belongs to.
    ///
    /// `userAgent` has no default on purpose: Cloudflare sits in front of the
    /// API and answers a default client signature with 403 before the API reads
    /// the request, so every caller names its product.
    public static func request(token: String, userAgent: String) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(version, forHTTPHeaderField: "anthropic-version")
        request.setValue(ClaudeTokenRefresher.beta, forHTTPHeaderField: "anthropic-beta")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.httpBody = body
        return request
    }

    /// The reply's headers with lower-cased names, for
    /// ``ClaudeAccountsWire/AccountQuotaReadingDTO``'s header initializer.
    ///
    /// Throws for a 401 or 403 (see ``isRefusal(_:)``) and for a reply that is
    /// not HTTP. Every other status is read by its headers: a 429 is the account
    /// being out of quota, which is a reading. A header that echoes the token is
    /// left out.
    public static func headers(from response: URLResponse, token: String) throws -> [String: String] {
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if refusalStatuses.contains(http.statusCode) {
            throw NSError(
                domain: errorDomain, code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "token invalid or expired"])
        }
        var headers: [String: String] = [:]
        for (key, value) in http.allHeaderFields {
            guard let name = key as? String, let text = value as? String,
                  token.isEmpty || !text.contains(token) else { continue }
            headers[name.lowercased()] = text
        }
        return headers
    }

    /// Whether `error` is the API refusing the credential (a 401 or 403), as
    /// ``headers(from:token:)`` throws it, and not a failure to reach the API.
    public static func isRefusal(_ error: Error) -> Bool {
        let failure = error as NSError
        return failure.domain == errorDomain && refusalStatuses.contains(failure.code)
    }

    /// What to say about a failed probe, in a reading or a log: the error's own
    /// description without the token, cut to one line. The token goes before the
    /// cut, so a cut can never leave part of it.
    public static func errorText(for error: Error, token: String) -> String {
        error.localizedDescription.replacingOccurrences(of: token, with: redaction).shortened()
    }
}
