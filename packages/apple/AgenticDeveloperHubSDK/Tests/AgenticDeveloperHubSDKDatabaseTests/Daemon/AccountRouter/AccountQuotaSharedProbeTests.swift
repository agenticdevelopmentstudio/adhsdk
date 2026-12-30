import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKDatabase
import os
import XCTest

/// `AccountQuotaProbe` over the shared `ClaudeQuotaProbe`: its rules for a
/// refusal and a lost network, its log, and the burn rates its readings carry.
final class AccountQuotaSharedProbeTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let prefix = "anthropic-ratelimit-unified-"

    /// What the shared reply reader makes of a reply with this status.
    private static func reply(_ status: Int, token: String) throws -> [String: String] {
        let url = try XCTUnwrap(URL(string: "https://stand-in.example"))
        let response = try XCTUnwrap(
            HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
        return try ClaudeQuotaProbe.headers(from: response, token: token)
    }

    private func windows(five: String, fiveLeft: Int, seven: String, sevenLeft: Int, at now: Date) -> [String: String] {
        let start = Int(now.timeIntervalSince1970)
        return [
            prefix + "5h-utilization": five, prefix + "5h-reset": "\(start + fiveLeft)",
            prefix + "7d-utilization": seven, prefix + "7d-reset": "\(start + sevenLeft)"
        ]
    }

    func testASharedRefusalKeepsTheLiveLoginsReadingAndItsRates() throws {
        for status in [401, 403] {
            let refusing = OSAllocatedUnfairLock(initialState: false)
            let measured = windows(five: "0.5", fiveLeft: 9_000, seven: "0.5", sevenLeft: 302_400, at: Date())
            let probe = AccountQuotaProbe(prober: { token in
                refusing.withLock { $0 } ? try Self.reply(status, token: token) : measured
            })
            probe.setCredentials([
                Sessions.ClaudeCredentialDTO(account: "live@x.com", credentialKind: "oauth", token: "t1"),
                Sessions.ClaudeCredentialDTO(
                    account: "saved@x.com", credentialKind: "oauth", token: "t2",
                    oauth: ClaudeOAuthCredential(accessToken: "t2", refreshToken: "r2"))
            ])
            probe.refreshNow()
            let before = probe.current()[0]
            XCTAssertEqual(try XCTUnwrap(before.fiveHourBurnRate), 1, accuracy: 0.05)
            XCTAssertEqual(try XCTUnwrap(before.sevenDayBurnRate), 1, accuracy: 0.05)

            refusing.withLock { $0 = true }
            probe.refreshNow()
            let kept = probe.current()[0]
            XCTAssertNil(kept.errorText, "\(status)")
            XCTAssertEqual(kept.fiveHourPct, before.fiveHourPct)
            XCTAssertEqual(kept.fiveHourBurnRate, before.fiveHourBurnRate)
            XCTAssertEqual(kept.sevenDayBurnRate, before.sevenDayBurnRate)
            XCTAssertEqual(probe.current()[1].errorText, "token invalid or expired", "\(status)")
            XCTAssertNil(probe.current()[1].fiveHourBurnRate)
        }
    }

    /// A transport failure is not a refusal, so it replaces the live login's
    /// reading and is what the 30-second retry looks for.
    func testALostNetworkIsNotARefusal() {
        let offline = OSAllocatedUnfairLock(initialState: false)
        let probe = AccountQuotaProbe(prober: { [prefix] _ in
            if offline.withLock({ $0 }) { throw URLError(.notConnectedToInternet) }
            return [prefix + "5h-utilization": "0.5"]
        })
        probe.setCredentials([Sessions.ClaudeCredentialDTO(account: "a@x.com", credentialKind: "oauth", token: "t1")])
        probe.refreshNow()
        offline.withLock { $0 = true }
        probe.refreshNow()
        XCTAssertNotNil(probe.current()[0].errorText)
        XCTAssertNil(probe.current()[0].fiveHourPct)
    }

    func testAFailedProbesTokenReachesNeitherTheReadingNorTheLog() {
        let logged = OSAllocatedUnfairLock(initialState: [String]())
        let probe = AccountQuotaProbe(
            prober: { token in
                throw NSError(domain: "Stand-in", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "Sending \(token) failed", "headers": "Bearer \(token)"
                ])
            },
            logFailure: { line in logged.withLock { $0.append(line) } })
        probe.setCredentials([
            Sessions.ClaudeCredentialDTO(account: "a@x.com", credentialKind: "long-lived", token: "stand-in-token")
        ])
        probe.refreshNow()
        XCTAssertEqual(probe.current().map(\.errorText), ["Sending [token] failed"])
        XCTAssertEqual(
            logged.withLock { $0 }, ["account-quota probe failed for a@x.com: Sending [token] failed"])
    }

    func testARoutedResponseRecomputesOnlyTheRateOfTheWindowItCarries() throws {
        let probe = AccountQuotaProbe(prober: { _ in [:] })
        let first = windows(five: "0.5", fiveLeft: 9_000, seven: "0.5", sevenLeft: 302_400, at: now)
        probe.observe(account: "a@x.com", credentialKind: "oauth", headers: first, now: now)

        // No reset in this one: the held reset still dates the window. 4500 s
        // later the 5-hour window is three quarters gone.
        let later = now.addingTimeInterval(4_500)
        probe.observe(
            account: "a@x.com", credentialKind: "oauth", headers: [prefix + "5h-utilization": "0.9"], now: later)

        let reading = try XCTUnwrap(probe.reading(account: "a@x.com", credentialKind: "oauth"))
        XCTAssertEqual(try XCTUnwrap(reading.fiveHourBurnRate), 1.2, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(reading.sevenDayBurnRate), 1.0, accuracy: 1e-9, "not carried, so not touched")
    }

    func testTheUsageRowsShareTheBurnRatesThresholdAndWidths() {
        XCTAssertEqual(Sessions.UsageQuotaRowDTO.minimumProjectionElapsed, ClaudeQuotaBurnRate.minimumElapsedShare)
        XCTAssertEqual(Sessions.UsageQuotaRowDTO.fiveHourWindowSeconds, ClaudeQuotaBurnRate.fiveHourWindowSeconds)
        XCTAssertEqual(Sessions.UsageQuotaRowDTO.sevenDayWindowSeconds, ClaudeQuotaBurnRate.sevenDayWindowSeconds)
    }
}
