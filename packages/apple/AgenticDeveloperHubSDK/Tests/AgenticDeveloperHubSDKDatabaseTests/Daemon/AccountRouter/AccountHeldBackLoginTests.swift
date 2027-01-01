import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKDatabase
import XCTest

/// The login Claude Code is using, or may be, as the daemon holds it: the
/// router stops using its token when it expires, nothing refreshes it, and it
/// stays a login whose token is not handed to a terminal.
final class AccountHeldBackLoginTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_785_000_000)
    private let itemKey = "oauth:a@x.com"

    private func heldBack(expiresIn seconds: Double?) -> Sessions.ClaudeCredentialDTO {
        Sessions.ClaudeCredentialDTO(
            account: "a@x.com", credentialKind: "oauth", token: "access", itemKey: itemKey,
            expiresAt: seconds.map { now.timeIntervalSince1970 + $0 })
    }

    private func whole(expiresIn seconds: Double?) -> Sessions.ClaudeCredentialDTO {
        Sessions.ClaudeCredentialDTO(
            account: "a@x.com", credentialKind: "oauth", token: "access", itemKey: itemKey,
            oauth: ClaudeOAuthCredential(
                accessToken: "access", refreshToken: "refresh",
                expiresAt: seconds.map { (now.timeIntervalSince1970 + $0) * 1000 }))
    }

    private func probe(
        over store: InMemoryAccountCredentialStore = InMemoryAccountCredentialStore()
    ) -> AccountQuotaProbe {
        AccountQuotaProbe(credentials: store, prober: { _ in [:] })
    }

    private func chosen(from probe: AccountQuotaProbe) -> String? {
        let time = now.timeIntervalSince1970
        let pool = AccountPool(source: probe, clock: { time })
        let settings = AccountRouterSettings(enabled: true, accounts: [itemKey], fiveHourCeiling: 0.95)
        return pool.decide(sessionId: nil, settings: settings).choice?.token
    }

    func testAnExpiredHeldBackLoginIsNotRoutedTo() async {
        let probe = probe()
        let reply = await probe.takeCredentials([heldBack(expiresIn: -60)], now: now)
        XCTAssertTrue(reply.rotated.isEmpty, "never refreshed")
        XCTAssertNil(chosen(from: probe))
        XCTAssertTrue(probe.holds(token: "access"), "still held, and still the router's to recognise")
    }

    func testAHeldBackLoginWithTimeLeftIsRoutedTo() async {
        let probe = probe()
        _ = await probe.takeCredentials([heldBack(expiresIn: 3600)], now: now)
        XCTAssertEqual(chosen(from: probe), "access")
    }

    func testAKnownExpiryDoesNotMakeAHeldBackLoginJudged() async throws {
        let probe = probe()
        for seconds in [3600.0, -60, nil] {
            _ = await probe.takeCredentials([heldBack(expiresIn: seconds)], refreshing: false, now: now)
            let held = try XCTUnwrap(probe.heldToken(itemKey: itemKey))
            XCTAssertEqual(held.expiresAt, seconds.map { now.timeIntervalSince1970 + $0 })
            XCTAssertEqual(held.state, .unknown)
            XCTAssertTrue(held.isUnjudgedLogin)
        }
    }

    func testAnEvaluatedLoginIsJudgedUnlessItGivesNoExpiry() async throws {
        let probe = probe()
        _ = await probe.takeCredentials([whole(expiresIn: 3600)], refreshing: false, now: now)
        XCTAssertFalse(try XCTUnwrap(probe.heldToken(itemKey: itemKey)).isUnjudgedLogin)
        _ = await probe.takeCredentials([whole(expiresIn: nil)], refreshing: false, now: now)
        XCTAssertTrue(try XCTUnwrap(probe.heldToken(itemKey: itemKey)).isUnjudgedLogin)
    }

    func testASetupTokenIsNeverAnUnjudgedLogin() {
        for state in [nil, Sessions.ClaudeTokenState.unknown] {
            let held = AccountQuotaProbe.HeldToken(
                token: "t", expiresAt: nil, credentialKind: "long-lived", state: state)
            XCTAssertFalse(held.isUnjudgedLogin)
        }
    }

    /// The store keeps the expiry and no judgment, so after a restart the
    /// router knows when each login dies, and none is handed out until the
    /// client's next push says which one Claude Code is using.
    func testAfterARestartTheExpiryIsKnownAndEveryLoginIsUnjudged() async throws {
        for (credential, routed) in [
            (heldBack(expiresIn: 3600), "access"), (whole(expiresIn: 3600), "access"),
            (heldBack(expiresIn: 200), nil), (whole(expiresIn: 400), "access")
        ] {
            let store = InMemoryAccountCredentialStore()
            _ = await probe(over: store).takeCredentials([credential], refreshing: false, now: now)
            let restarted = probe(over: store)
            let held = try XCTUnwrap(restarted.heldToken(itemKey: itemKey))
            XCTAssertNotNil(held.expiresAt)
            XCTAssertNil(held.state)
            XCTAssertTrue(held.isUnjudgedLogin)
            XCTAssertEqual(chosen(from: restarted), routed)
        }
    }

    /// `setCredentials(_:)` judges nothing, so nothing it is given may pass for
    /// judged, a login held whole a moment ago least of all.
    func testALoginJudgedWholeAndThenHeldBackIsUnjudged() async throws {
        for seconds in [3600.0, 7200] {
            let probe = probe()
            _ = await probe.takeCredentials([whole(expiresIn: 3600)], refreshing: false, now: now)
            probe.setCredentials([heldBack(expiresIn: seconds)])
            XCTAssertTrue(try XCTUnwrap(probe.heldToken(itemKey: itemKey)).isUnjudgedLogin)
            XCTAssertTrue(probe.accounts(now: now).tokens.isEmpty)
        }
    }

    /// A set saved before the field existed, pushed again by a newer client.
    func testAnExpiryLearnedForATokenAlreadyHeldIsSaved() throws {
        let store = InMemoryAccountCredentialStore([heldBack(expiresIn: nil)])
        let probe = probe(over: store)
        XCTAssertTrue(probe.setCredentials([heldBack(expiresIn: 3600)]))
        XCTAssertFalse(probe.setCredentials([heldBack(expiresIn: 3600)]))
        XCTAssertEqual(try store.load().first?.expiresAt, now.timeIntervalSince1970 + 3600)
    }
}
