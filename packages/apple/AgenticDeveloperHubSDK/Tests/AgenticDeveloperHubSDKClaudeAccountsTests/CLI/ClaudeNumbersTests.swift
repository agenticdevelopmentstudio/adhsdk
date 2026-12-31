@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDK
import Foundation
import XCTest

/// Numbers the command draws come from headers, a daemon and saved records, so
/// any finite one can turn up. None may stop the command.
final class ClaudeNumbersTests: XCTestCase {

    func testOneAccountsAbsurdPercentageCostsNoOtherAccountItsRow() async throws {
        let probe = StandInProbe(replies: ["setup-odd@x.com": .init(headers: StandInProbe.windows(fiveHour: 1e18))])
        let engine = FakeAccounts.engine(
            vault: FakeVault([FakeAccounts.setupToken("odd@x.com"), FakeAccounts.setupToken("plain@x.com")]))
        let reply = await ClaudeInProcessTransport(engine: engine, send: probe.send).send(.init(operation: .usage))
        let accounts = try XCTUnwrap(try reply.get().accounts)
        XCTAssertEqual(accounts.quotas.first?.fiveHourPct, 1e20)

        let table = ClaudeAccountsPresentation.usageTable(
            accounts, terminalAccount: "", machineLogin: "", now: FakeAccounts.now, program: .claudeAccounts)
        let rows = table.split(separator: "\n")
        XCTAssertTrue(rows.contains { $0.contains("odd@x.com") && $0.contains("25% ↻3d12h") }, table)
        XCTAssertTrue(rows.contains { $0.contains("plain@x.com") && $0.contains("50% ↻2h30m") }, table)
    }

    func testAValueOutsideTheRangeIsTheNearestIntAndTheRestLoseOnlyTheirFraction() {
        for (value, expected) in [
            (0, 0), (41.9, 41), (-41.9, -41), (1e300, Int.max), (-1e300, Int.min), (Double(Int.max), Int.max),
            (.infinity, Int.max), (-.infinity, Int.min), (.nan, 0)
        ] as [(Double, Int)] {
            XCTAssertEqual(wholeNumber(value), expected, "\(value)")
        }
    }

    func testEveryPlaceThatDrawsANumberTakesAHugeOne() {
        let now = FakeAccounts.now
        XCTAssertEqual(ClaudeAccountsPresentation.window(-1e300, nil, error: nil, now: now), "\(Int.min)%")
        XCTAssertTrue(ClaudeAccountsPresentation.window(42.5, .max, error: nil, now: now).hasPrefix("43% ↻"))
        XCTAssertTrue(formatDuration(1e300).hasSuffix("m"))
        XCTAssertTrue(ClaudeInProcessTransport.refreshMessage("oauth:a@x.com", .alreadyFresh(secondsLeft: 1e300))
            .hasPrefix("oauth:a@x.com already has \(Int.max) minutes left"))
        let status = ClaudeAccountsWire.ClaudeAccountTokenStatusDTO(
            account: "a@x.com", credentialKind: "oauth", itemKey: "oauth:a@x.com", state: .usable,
            secondsRemaining: 1e300)
        XCTAssertTrue(ClaudeAccountsPresentation.tokenState(status).hasPrefix("ok, "))
    }

    /// A login a daemon reports with an expiry and no judgment is one left to
    /// Claude Code: `ok (no expiry)` would be wrong, and a bare `expired` would
    /// read as an account to log in to again.
    func testALoginLeftToClaudeCodeReadsItsExpiry() {
        func text(_ left: Double?) -> String {
            ClaudeAccountsPresentation.tokenState(ClaudeAccountsWire.ClaudeAccountTokenStatusDTO(
                account: "a@x.com", credentialKind: "oauth", itemKey: "oauth:a@x.com", state: .unknown,
                secondsRemaining: left))
        }
        XCTAssertEqual(text(7800), "ok, 2h10m left")
        XCTAssertEqual(text(0), "expired, Claude Code refreshes it")
        XCTAssertEqual(text(-60), "expired, Claude Code refreshes it")
        XCTAssertEqual(text(nil), "ok (no expiry)")
    }
}
