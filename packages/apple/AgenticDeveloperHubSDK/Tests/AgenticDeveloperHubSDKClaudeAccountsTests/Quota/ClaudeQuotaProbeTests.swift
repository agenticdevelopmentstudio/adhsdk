import AgenticDeveloperHubSDK
import XCTest

/// ``ClaudeQuotaProbe``: the request, what each reply means, and the text of a
/// failure. Stand-in tokens only; nothing is sent.
final class ClaudeQuotaProbeTests: XCTestCase {

    private let token = "stand-in-token"

    private func headers(status: Int, _ fields: [String: String] = [:]) throws -> [String: String] {
        try ClaudeQuotaProbe.headers(from: StandInProbe.response(status: status, headers: fields), token: token)
    }

    // MARK: - Request

    func testTheRequestIsOneTokenOfTheCheapestModelInTheCallersName() throws {
        let request = ClaudeQuotaProbe.request(token: token, userAgent: "claude-accounts (macOS)")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(request.timeoutInterval, 15)
        XCTAssertEqual(request.allHTTPHeaderFields, [
            "Authorization": "Bearer stand-in-token", "anthropic-version": "2023-06-01",
            "anthropic-beta": "oauth-2025-04-20", "Content-Type": "application/json",
            "User-Agent": "claude-accounts (macOS)"
        ])
        let body = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        XCTAssertEqual(Set(body.keys), ["model", "max_tokens", "messages"])
        XCTAssertEqual(body["model"] as? String, "claude-haiku-4-5")
        XCTAssertEqual(body["max_tokens"] as? Int, 1)
        XCTAssertEqual(body["messages"] as? [[String: String]], [["role": "user", "content": "."]])
    }

    // MARK: - Reply

    func testOnly401And403AreRefusals() throws {
        for status in [401, 403] {
            XCTAssertThrowsError(try headers(status: status, StandInProbe.windows())) { error in
                XCTAssertEqual((error as NSError).domain, "AccountQuota")
                XCTAssertEqual((error as NSError).code, status)
                XCTAssertTrue(ClaudeQuotaProbe.isRefusal(error))
                XCTAssertEqual(ClaudeQuotaProbe.errorText(for: error, token: token), "token invalid or expired")
            }
        }
        for status in [200, 400, 429, 500, 529] {
            XCTAssertNoThrow(try headers(status: status), "\(status)")
        }
        XCTAssertFalse(ClaudeQuotaProbe.isRefusal(URLError(.timedOut)))
        XCTAssertFalse(ClaudeQuotaProbe.isRefusal(NSError(domain: "Other", code: 401)))
    }

    func testHeaderNamesAreLowerCased() throws {
        let read = try headers(status: 200, ["Anthropic-Ratelimit-Unified-5h-Utilization": "0.5"])
        XCTAssertEqual(read["anthropic-ratelimit-unified-5h-utilization"], "0.5")
    }

    func testAReplyThatIsNotHTTPIsABadServerResponse() throws {
        let plain = URLResponse(
            url: try XCTUnwrap(URL(string: "https://stand-in.example")), mimeType: nil, expectedContentLength: 0,
            textEncodingName: nil)
        XCTAssertThrowsError(try ClaudeQuotaProbe.headers(from: plain, token: token)) { error in
            XCTAssertEqual((error as? URLError)?.code, .badServerResponse)
        }
    }

    // MARK: - Secrecy

    func testAHeaderThatEchoesTheTokenIsLeftOut() throws {
        let read = try headers(status: 200, ["x-echo": "you sent stand-in-token", "x-other": "kept"])
        XCTAssertNil(read["x-echo"])
        XCTAssertEqual(read["x-other"], "kept")
    }

    func testAnErrorTextNamesNoToken() {
        let error = NSError(
            domain: "Stand-in", code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Sent stand-in-token twice: stand-in-token"])
        XCTAssertEqual(ClaudeQuotaProbe.errorText(for: error, token: token), "Sent [token] twice: [token]")
    }

    /// The token straddles the 60-character cut, so cutting first would leave
    /// its first characters behind.
    func testTheTokenIsRemovedBeforeTheTextIsCut() {
        let description = String(repeating: "x", count: 50) + token + String(repeating: "y", count: 40)
        let error = NSError(domain: "Stand-in", code: 1, userInfo: [NSLocalizedDescriptionKey: description])
        let text = ClaudeQuotaProbe.errorText(for: error, token: token)
        XCTAssertLessThanOrEqual(text.count, 60)
        XCTAssertFalse(text.contains("stand"), text)
    }
}
