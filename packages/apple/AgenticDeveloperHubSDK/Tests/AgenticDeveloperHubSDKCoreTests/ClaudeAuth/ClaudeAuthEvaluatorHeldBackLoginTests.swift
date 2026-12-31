@testable import AgenticDeveloperHubSDKCore
import XCTest

/// A login pushed without its `oauth`, because Claude Code is using it or may
/// be: its expiry is reported, and nothing is ever refreshed for it.
final class ClaudeAuthEvaluatorHeldBackLoginTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func heldBack(expiresIn seconds: Double?) -> Sessions.ClaudeCredentialDTO {
        Sessions.ClaudeCredentialDTO(
            account: "a@x.com", credentialKind: "oauth", token: "access", itemKey: "oauth:a@x.com",
            expiresAt: seconds.map { now.timeIntervalSince1970 + $0 })
    }

    private func login(expiresIn seconds: Double) -> ClaudeOAuthCredential {
        ClaudeOAuthCredential(
            accessToken: "access", refreshToken: "refresh",
            expiresAt: (now.timeIntervalSince1970 + seconds) * 1000)
    }

    private actor Calls {
        private(set) var count = 0
        func add() { count += 1 }
    }

    func testAnExpiredHeldBackLoginIsReportedAndNeverRefreshed() async {
        let calls = Calls()
        let credential = heldBack(expiresIn: -60)

        let outcome = await ClaudeAuthEvaluator.evaluate([credential], now: now) { login in
            await calls.add()
            return login
        }

        let refreshes = await calls.count
        XCTAssertEqual(refreshes, 0)
        XCTAssertTrue(outcome.rotated.isEmpty)
        XCTAssertEqual(outcome.statuses.map(\.tokenState), [.unknown])
        XCTAssertEqual(outcome.statuses.first?.expiresAt, now.timeIntervalSince1970 - 60)
        XCTAssertEqual(outcome.statuses.first?.secondsRemaining, -60)
        XCTAssertEqual(outcome.probeable.map(\.expiresAt), [now.timeIntervalSince1970 - 60])
    }

    func testAHeldBackLoginWithNoKnownExpiryReportsNone() async {
        let outcome = await ClaudeAuthEvaluator.evaluate([heldBack(expiresIn: nil)], now: now, refresh: nil)
        XCTAssertEqual(outcome.statuses.map(\.tokenState), [.unknown])
        XCTAssertNil(outcome.statuses.first?.expiresAt)
        XCTAssertNil(outcome.statuses.first?.secondsRemaining)
    }

    func testTheProbeHalfKeepsTheExpiryAndNotTheLogin() {
        let whole = Sessions.ClaudeCredentialDTO(
            account: "a@x.com", credentialKind: "oauth", token: "access", itemKey: "oauth:a@x.com",
            oauth: login(expiresIn: 3600), refreshWithin: 1800)
        XCTAssertNil(whole.expiresAt, "the login beside it carries the expiry")
        XCTAssertNil(whole.probeOnly.oauth)
        XCTAssertEqual(whole.probeOnly.expiresAt, now.timeIntervalSince1970 + 3600)
        XCTAssertEqual(heldBack(expiresIn: 3600).probeOnly.expiresAt, now.timeIntervalSince1970 + 3600)
        XCTAssertNil(whole.carrying(login(expiresIn: 7200)).expiresAt)
    }

    // MARK: - The wire, both ways

    /// `ClaudeCredentialDTO` as a peer built before `expiresAt` declares it.
    private struct OlderCredential: Codable {
        var account: String
        var credentialKind: String?
        var token: String
        var itemKey: String?
        var oauth: ClaudeOAuthCredential?
        var refreshWithin: Double?
    }

    func testAnOlderPeerReadsANewCredential() throws {
        let data = try StenographerWire.encoder().encode([heldBack(expiresIn: 3600)])
        let read = try StenographerWire.decoder().decode([OlderCredential].self, from: data)
        XCTAssertEqual(read.map(\.token), ["access"])
        XCTAssertEqual(read.map(\.itemKey), ["oauth:a@x.com"])
        XCTAssertNil(read.first?.oauth)
    }

    func testAnOlderPeersCredentialIsReadWithNoExpiry() throws {
        let older = OlderCredential(account: "a@x.com", credentialKind: "oauth", token: "access")
        let data = try StenographerWire.encoder().encode([older])
        let read = try StenographerWire.decoder().decode([Sessions.ClaudeCredentialDTO].self, from: data)
        XCTAssertEqual(read.map(\.token), ["access"])
        XCTAssertNil(read.first?.expiresAt)
    }

    func testTheExpirySurvivesTheWireAndTheStoresCoder() throws {
        let credential = heldBack(expiresIn: 3600)
        let wire = try StenographerWire.decoder().decode(
            Sessions.ClaudeCredentialDTO.self, from: StenographerWire.encoder().encode(credential))
        XCTAssertEqual(wire.expiresAt, credential.expiresAt)
        let stored = try JSONDecoder().decode(
            Sessions.ClaudeCredentialDTO.self, from: JSONEncoder().encode(credential))
        XCTAssertEqual(stored.expiresAt, credential.expiresAt)
    }
}
