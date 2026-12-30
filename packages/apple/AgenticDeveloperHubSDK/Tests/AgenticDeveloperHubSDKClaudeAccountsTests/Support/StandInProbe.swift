@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import Foundation

/// Stands in for the quota probe's network step: answers each request from a
/// table keyed by its bearer token and records what was sent, in order. No test
/// that measures ever reaches the network.
final class StandInProbe: @unchecked Sendable {

    struct Reply: Sendable {
        var status = 200
        var headers: [String: String] = [:]
        var body = ""
        /// Thrown instead of answering.
        var error: (any Error)?
        var delay: Duration?
    }

    private let lock = NSLock()
    private var sent: [URLRequest] = []
    private var answered: [String] = []
    private let replies: [String: Reply]
    private let fallback: Reply
    private let log: FakeLog?

    /// - Parameters:
    ///   - fallback: the reply for a token `replies` doesn't name.
    ///   - log: gets a `send` entry per request, beside the other fakes' entries.
    init(
        _ fallback: Reply = Reply(headers: StandInProbe.windows()), replies: [String: Reply] = [:],
        log: FakeLog? = nil
    ) {
        self.fallback = fallback
        self.replies = replies
        self.log = log
    }

    var requests: [URLRequest] { lock.withLock { sent } }
    /// The token of each request sent, sorted: probes run at the same time, so
    /// the order they leave in means nothing.
    var tokens: [String] { requests.map(Self.token).sorted() }
    /// The tokens in the order their replies came back.
    var finished: [String] { lock.withLock { answered } }

    var send: @Sendable (URLRequest) async throws -> (Data, URLResponse) {
        { try await self.answer($0) }
    }

    private func answer(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let token = Self.token(request)
        lock.withLock { sent.append(request) }
        log?.append("send")
        let reply = replies[token] ?? fallback
        if let delay = reply.delay { try await Task.sleep(for: delay) }
        lock.withLock { answered.append(token) }
        if let error = reply.error { throw error }
        return (Data(reply.body.utf8), Self.response(status: reply.status, headers: reply.headers))
    }

    private static func token(_ request: URLRequest) -> String {
        String((request.value(forHTTPHeaderField: "Authorization") ?? "").dropFirst("Bearer ".count))
    }

    static func response(status: Int, headers: [String: String] = [:]) -> URLResponse {
        guard let url = URL(string: "https://stand-in.example"),
              let response = HTTPURLResponse(
                url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)
        else { preconditionFailure("a stand-in reply could not be built") }
        return response
    }

    /// Rate-limit headers with both windows half elapsed at `FakeAccounts.now`.
    /// A nil percentage leaves that window out.
    static func windows(
        fiveHour: Double? = 0.5, sevenDay: Double? = 0.25, status: String = "allowed"
    ) -> [String: String] {
        let now = Int(FakeAccounts.now.timeIntervalSince1970)
        var headers: [String: String] = [:]
        for (name, used, left) in [("5h", fiveHour, 9_000), ("7d", sevenDay, 302_400)] {
            guard let used else { continue }
            headers["anthropic-ratelimit-unified-\(name)-utilization"] = "\(used)"
            headers["anthropic-ratelimit-unified-\(name)-reset"] = "\(now + left)"
            headers["anthropic-ratelimit-unified-\(name)-status"] = status
        }
        return headers
    }
}
