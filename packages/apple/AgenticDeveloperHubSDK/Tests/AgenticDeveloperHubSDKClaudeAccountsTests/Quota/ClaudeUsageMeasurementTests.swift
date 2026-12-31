import AgenticDeveloperHubSDK
@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import XCTest

/// The in-process transport's `usage`: which token each saved credential is
/// measured with, and what its reading says. Everything it reaches is a fake.
final class ClaudeUsageMeasurementTests: XCTestCase {

    private typealias Reading = ClaudeAccountsWire.AccountQuotaReadingDTO
    private typealias Accounts = ClaudeAccountsWire.ClaudeAccountsDTO

    private let now = FakeAccounts.now.timeIntervalSince1970
    private let expiredText = "login expired; Claude Code renews it when it next runs"

    // MARK: - Helpers

    private func usage(
        _ vault: FakeVault, live: FakeLiveLogin = FakeLiveLogin(), refresher: FakeRefresher = FakeRefresher(),
        lock: FakeLock = FakeLock(), probe: StandInProbe, account: String? = nil
    ) async throws -> Accounts {
        let engine = FakeAccounts.engine(vault: vault, live: live, refresher: refresher, lock: lock)
        let transport = ClaudeInProcessTransport(engine: engine, program: .claudeAccounts, send: probe.send)
        let reply = await transport.send(.init(operation: .usage, account: account))
        return try XCTUnwrap(try reply.get().accounts)
    }

    /// This Mac logged in as `email`, its live access token expiring `expiresIn`
    /// seconds from now.
    private func loggedIn(as email: String, token: String = "live", expiresIn: TimeInterval? = 3600) -> FakeLiveLogin {
        FakeLiveLogin(
            identity: ClaudeLoginIdentity(email: email, uuid: ""),
            credential: ClaudeOAuthCredential(
                accessToken: token, refreshToken: "live-refresh",
                expiresAt: expiresIn.map { (now + $0) * 1000 }))
    }

    private func assertFailed(
        _ reading: Reading?, _ text: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(reading?.errorText, text, file: file, line: line)
        assertNoNumbers(reading, file: file, line: line)
    }

    private func assertNoNumbers(_ reading: Reading?, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertNotNil(reading, file: file, line: line)
        XCTAssertNil(reading?.fiveHourPct, file: file, line: line)
        XCTAssertNil(reading?.sevenDayPct, file: file, line: line)
        XCTAssertNil(reading?.fiveHourBurnRate, file: file, line: line)
        XCTAssertNil(reading?.sevenDayBurnRate, file: file, line: line)
    }

    // MARK: - Replies

    func testASetupTokenIsMeasured() async throws {
        let probe = StandInProbe()
        let accounts = try await usage(FakeVault([FakeAccounts.setupToken("a@x.com")]), probe: probe)
        XCTAssertEqual(accounts.measuredAt, now)
        XCTAssertEqual(accounts.quotas.count, 1)
        let reading = try XCTUnwrap(accounts.quotas.first)
        XCTAssertEqual(reading.account, "a@x.com")
        XCTAssertEqual(reading.credentialKind, "long-lived")
        XCTAssertEqual(try XCTUnwrap(reading.fiveHourPct), 50, accuracy: 1e-9)
        XCTAssertEqual(reading.fiveHourResetsAt, Int(now) + 9_000)
        XCTAssertEqual(reading.fiveHourStatus, "allowed")
        XCTAssertEqual(try XCTUnwrap(reading.sevenDayPct), 25, accuracy: 1e-9)
        XCTAssertEqual(reading.sevenDayResetsAt, Int(now) + 302_400)
        XCTAssertEqual(reading.sevenDayStatus, "allowed")
        XCTAssertEqual(try XCTUnwrap(reading.fiveHourBurnRate), 1.0, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(reading.sevenDayBurnRate), 0.5, accuracy: 1e-9)
        XCTAssertNil(reading.errorText)
        XCTAssertEqual(probe.tokens, ["setup-a@x.com"])
    }

    func testOutOfQuotaIsAReadingNotAnError() async throws {
        let probe = StandInProbe(.init(
            status: 429, headers: StandInProbe.windows(fiveHour: 1.0, sevenDay: 0.4, status: "rejected")))
        let accounts = try await usage(FakeVault([FakeAccounts.setupToken("a@x.com")]), probe: probe)
        let reading = try XCTUnwrap(accounts.quotas.first)
        XCTAssertNil(reading.errorText)
        XCTAssertEqual(reading.fiveHourStatus, "rejected")
        XCTAssertEqual(try XCTUnwrap(reading.fiveHourPct), 100, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(reading.sevenDayPct), 40, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(reading.fiveHourBurnRate), 2.0, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(reading.sevenDayBurnRate), 0.8, accuracy: 1e-9)
    }

    func testA401IsAnErrorReading() async throws {
        let probe = StandInProbe(.init(status: 401, headers: StandInProbe.windows()))
        let accounts = try await usage(FakeVault([FakeAccounts.setupToken("a@x.com")]), probe: probe)
        assertFailed(accounts.quotas.first, "token invalid or expired")
    }

    func testA403IsAnErrorReading() async throws {
        let probe = StandInProbe(.init(status: 403, headers: StandInProbe.windows()))
        let accounts = try await usage(FakeVault([FakeAccounts.setupToken("a@x.com")]), probe: probe)
        assertFailed(accounts.quotas.first, "token invalid or expired")
    }

    func testOneAccountsNetworkFailureLeavesTheOthersMeasured() async throws {
        let probe = StandInProbe(replies: ["setup-b@x.com": .init(error: URLError(.timedOut))])
        let accounts = try await usage(
            FakeVault(["a@x.com", "b@x.com", "c@x.com"].map { FakeAccounts.setupToken($0) }), probe: probe)
        XCTAssertEqual(accounts.quotas.map(\.account), ["a@x.com", "b@x.com", "c@x.com"])
        XCTAssertNotNil(accounts.quotas[1].errorText)
        assertNoNumbers(accounts.quotas[1])
        for reading in [accounts.quotas[0], accounts.quotas[2]] {
            XCTAssertNil(reading.errorText)
            XCTAssertEqual(try XCTUnwrap(reading.fiveHourPct), 50, accuracy: 1e-9)
        }
        XCTAssertEqual(probe.requests.count, 3, "a failed probe is not retried")
    }

    func testOnlyTheFiveHourWindowAnswering() async throws {
        let probe = StandInProbe(.init(headers: StandInProbe.windows(sevenDay: nil)))
        let accounts = try await usage(FakeVault([FakeAccounts.setupToken("a@x.com")]), probe: probe)
        let reading = try XCTUnwrap(accounts.quotas.first)
        XCTAssertNil(reading.errorText)
        XCTAssertNotNil(reading.fiveHourPct)
        XCTAssertNotNil(reading.fiveHourBurnRate)
        XCTAssertNil(reading.sevenDayPct)
        XCTAssertNil(reading.sevenDayResetsAt)
        XCTAssertNil(reading.sevenDayStatus)
        XCTAssertNil(reading.sevenDayBurnRate)
    }

    func testOnlyTheSevenDayWindowAnswering() async throws {
        let probe = StandInProbe(.init(headers: StandInProbe.windows(fiveHour: nil)))
        let accounts = try await usage(FakeVault([FakeAccounts.setupToken("a@x.com")]), probe: probe)
        let reading = try XCTUnwrap(accounts.quotas.first)
        XCTAssertNil(reading.errorText)
        XCTAssertNotNil(reading.sevenDayPct)
        XCTAssertNotNil(reading.sevenDayBurnRate)
        XCTAssertNil(reading.fiveHourPct)
        XCTAssertNil(reading.fiveHourResetsAt)
        XCTAssertNil(reading.fiveHourStatus)
        XCTAssertNil(reading.fiveHourBurnRate)
    }

    func testAReplyWithNeitherWindowSaysSo() async throws {
        for status in [200, 429, 500, 529] {
            let accounts = try await usage(
                FakeVault([FakeAccounts.setupToken("a@x.com")]), probe: StandInProbe(.init(status: status)))
            assertFailed(accounts.quotas.first, "no usage readings in response")
        }
    }

    func testUseAboveTheQuotaIsNotTruncated() async throws {
        let probe = StandInProbe(.init(headers: StandInProbe.windows(fiveHour: 1.05)))
        let accounts = try await usage(FakeVault([FakeAccounts.setupToken("a@x.com")]), probe: probe)
        XCTAssertEqual(try XCTUnwrap(accounts.quotas.first?.fiveHourPct), 105, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(accounts.quotas.first?.fiveHourBurnRate), 2.1, accuracy: 1e-9)
    }

    // MARK: - Which credentials

    func testASavedLoginIsMeasuredAsALogin() async throws {
        let probe = StandInProbe()
        let accounts = try await usage(FakeVault([FakeAccounts.login("a@x.com")]), probe: probe)
        XCTAssertEqual(accounts.quotas.map(\.credentialKind), ["oauth"])
        XCTAssertNotNil(accounts.quotas.first?.fiveHourPct)
        XCTAssertEqual(probe.tokens, ["access-a@x.com"])
    }

    func testNoSavedAccountsMeasuresNothing() async throws {
        let probe = StandInProbe()
        let accounts = try await usage(FakeVault(), probe: probe)
        XCTAssertTrue(accounts.tokens.isEmpty)
        XCTAssertTrue(accounts.quotas.isEmpty)
        XCTAssertNil(accounts.measuredAt, "no round ran")
        XCTAssertEqual(probe.requests.count, 0)
    }

    func testANamedAccountIsTheOnlyOneMeasured() async throws {
        let probe = StandInProbe()
        let vault = FakeVault([FakeAccounts.login("a@x.com"), FakeAccounts.setupToken("b@x.com")])
        let accounts = try await usage(vault, probe: probe, account: "b@x.com")
        XCTAssertEqual(accounts.tokens.map(\.account), ["b@x.com"])
        XCTAssertEqual(accounts.quotas.map(\.account), ["b@x.com"])
        XCTAssertEqual(probe.tokens, ["setup-b@x.com"])
    }

    func testReadingsKeepTheListingsOrderWhateverOrderTheProbesFinishIn() async throws {
        let probe = StandInProbe(replies: [
            "setup-a@x.com": .init(headers: StandInProbe.windows(fiveHour: 0.1), delay: .milliseconds(300)),
            "setup-b@x.com": .init(headers: StandInProbe.windows(fiveHour: 0.2), delay: .milliseconds(150)),
            "setup-c@x.com": .init(headers: StandInProbe.windows(fiveHour: 0.3))
        ])
        let accounts = try await usage(
            FakeVault(["a@x.com", "b@x.com", "c@x.com"].map { FakeAccounts.setupToken($0) }), probe: probe)
        XCTAssertEqual(probe.finished.last, "setup-a@x.com", "the first probe was the last to finish")
        XCTAssertEqual(accounts.quotas.map(\.account), ["a@x.com", "b@x.com", "c@x.com"])
        XCTAssertEqual(accounts.quotas.map { $0.fiveHourPct?.rounded() }, [10, 20, 30])
    }

    func testAnAccountWithBothCredentialsHasTwoReadings() async throws {
        let probe = StandInProbe(replies: [
            "access-a@x.com": .init(headers: StandInProbe.windows(fiveHour: 0.1)),
            "setup-a@x.com": .init(headers: StandInProbe.windows(fiveHour: 0.9))
        ])
        let vault = FakeVault([FakeAccounts.login("a@x.com"), FakeAccounts.setupToken("a@x.com")])
        let accounts = try await usage(vault, probe: probe, account: "a@x.com")
        XCTAssertEqual(accounts.quotas.map(\.credentialKind), ["oauth", "long-lived"])
        XCTAssertEqual(accounts.quotas.map { $0.fiveHourPct?.rounded() }, [10, 90])
        XCTAssertEqual(probe.tokens, ["access-a@x.com", "setup-a@x.com"])
    }

    func testARecordWithNoTokenSaysSoAndSendsNothing() async throws {
        var empty = FakeAccounts.login("a@x.com")
        empty.oauth = nil
        let probe = StandInProbe()
        let accounts = try await usage(FakeVault([empty]), probe: probe)
        assertFailed(accounts.quotas.first, "no saved token")
        XCTAssertEqual(accounts.measuredAt, now, "a round ran, though no probe was sent")
        XCTAssertEqual(probe.requests.count, 0)
    }

    // MARK: - Refreshing a saved login

    func testAnExpiredSavedLoginIsRefreshedStoredAndMeasured() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com", expiresIn: -10)])
        let refresher = FakeRefresher()
        let probe = StandInProbe()
        let accounts = try await usage(vault, refresher: refresher, probe: probe)
        XCTAssertEqual(refresher.calls, 1)
        XCTAssertEqual(vault.account("oauth:a@x.com")?.oauth?.accessToken, "access-1")
        XCTAssertEqual(vault.account("oauth:a@x.com")?.oauth?.refreshToken, "refresh-1")
        XCTAssertEqual(probe.tokens, ["access-1"])
        XCTAssertNotNil(accounts.quotas.first?.fiveHourPct)
        XCTAssertEqual(accounts.tokens.map(\.tokenState), [.usable], "the state is the refreshed record's")
    }

    /// The credentials lock covers the refresh and is free while probes run.
    func testTheRefreshHoldsTheLockAndTheProbesDoNot() async throws {
        let log = FakeLog()
        let vault = FakeVault(
            [FakeAccounts.login("a@x.com", expiresIn: -10), FakeAccounts.setupToken("b@x.com")], log: log)
        _ = try await usage(
            vault, refresher: FakeRefresher(log: log), lock: FakeLock(log: log), probe: StandInProbe(log: log))
        var held = false
        var refreshes = 0, sends = 0
        for entry in log.all {
            switch entry {
            case "lock": held = true
            case "unlock": held = false
            case "refresh", "write oauth:a@x.com":
                XCTAssertTrue(held, "\(entry) outside the lock")
                refreshes += entry == "refresh" ? 1 : 0
            case "send":
                XCTAssertFalse(held, "a probe was sent under the lock")
                sends += 1
            default: break
            }
        }
        XCTAssertEqual(refreshes, 1)
        XCTAssertEqual(sends, 2)
    }

    func testALoginWithAnyTimeLeftIsNotRefreshed() async throws {
        let vault = FakeVault([
            FakeAccounts.login("a@x.com", expiresIn: 1), FakeAccounts.login("b@x.com", expiresIn: 5 * 3600),
            FakeAccounts.login("c@x.com", expiresIn: nil), FakeAccounts.login("d@x.com", expiresIn: 0)
        ])
        let refresher = FakeRefresher()
        let probe = StandInProbe()
        _ = try await usage(vault, refresher: refresher, probe: probe)
        XCTAssertEqual(refresher.calls, 0)
        XCTAssertEqual(probe.tokens, ["access-a@x.com", "access-b@x.com", "access-c@x.com", "access-d@x.com"])
    }

    /// The old refresh token is spent either way, so the fresh pair is used.
    func testARefreshedLoginThatCouldNotBeStoredIsStillMeasured() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com", expiresIn: -10)])
        vault.saveFailure = MeasurementError(text: "The keychain is locked.")
        let probe = StandInProbe()
        let accounts = try await usage(vault, probe: probe)
        XCTAssertEqual(probe.tokens, ["access-1"])
        XCTAssertNil(accounts.quotas.first?.errorText)
        XCTAssertNotNil(accounts.quotas.first?.fiveHourPct)
    }

    /// The reading is good and the saved login is dead, so the status says so.
    func testARefreshedLoginThatCouldNotBeStoredIsReportedAsSpent() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com", expiresIn: -10), FakeAccounts.setupToken("b@x.com")])
        vault.saveFailure = MeasurementError(text: "The keychain is locked.")
        let accounts = try await usage(vault, probe: StandInProbe())
        XCTAssertEqual(accounts.tokens.map(\.tokenState), [.spent, .unknown])
        XCTAssertEqual(
            accounts.tokens.first?.detail,
            "refreshed, but the new login couldn't be stored; log in as a@x.com with claude and save it again")
        XCTAssertNil(accounts.tokens.last?.detail)
        XCTAssertEqual(accounts.quotas.compactMap(\.fiveHourPct).count, 2)
    }

    func testBothFormsOfUsageShowTheSpentLogin() async throws {
        for arguments in [["usage"], ["usage", "--json"]] {
            let world = UnattendedWorld([FakeAccounts.login("a@x.com", expiresIn: -10)])
            world.vault.saveFailure = MeasurementError(text: "The keychain is locked.")
            let ran = try await world.run(arguments)
            XCTAssertEqual(ran.code, 0, ran.stderr)
            XCTAssertTrue(ran.stdout.contains("spent"), ran.stdout)
            XCTAssertTrue(ran.stdout.contains("log in as a@x.com with claude and save it again"), ran.stdout)
            XCTAssertFalse(ran.output.contains("access-1"))
            XCTAssertFalse(ran.output.contains("refresh-1"))
        }
    }

    func testAFailedRefreshIsThatLoginsReadingAlone() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com", expiresIn: -10), FakeAccounts.setupToken("b@x.com")])
        let refresher = FakeRefresher(failure: ClaudeOAuthRefreshError.spent)
        let probe = StandInProbe()
        let accounts = try await usage(vault, refresher: refresher, probe: probe)
        assertFailed(accounts.quotas.first, "login spent elsewhere — save it again")
        XCTAssertEqual(refresher.calls, 1, "not tried again")
        XCTAssertEqual(accounts.tokens.first?.tokenState, .expired)
        XCTAssertEqual(vault.account("oauth:a@x.com"), FakeAccounts.login("a@x.com", expiresIn: -10))
        XCTAssertEqual(probe.tokens, ["setup-b@x.com"])
        XCTAssertNotNil(accounts.quotas.last?.fiveHourPct)
    }

    // MARK: - The current machine login

    func testTheCurrentLoginIsMeasuredWithItsLiveTokenAndLeftAlone() async throws {
        let log = FakeLog()
        let vault = FakeVault([FakeAccounts.login("me@x.com", expiresIn: -10)], log: log)
        let live = loggedIn(as: "me@x.com")
        let refresher = FakeRefresher()
        let probe = StandInProbe(.init(status: 401), replies: ["live": .init(headers: StandInProbe.windows())])
        let accounts = try await usage(vault, live: live, refresher: refresher, probe: probe)
        XCTAssertEqual(probe.tokens, ["live"], "the stale saved copy is never sent")
        XCTAssertNil(accounts.quotas.first?.errorText)
        XCTAssertNotNil(accounts.quotas.first?.fiveHourPct)
        XCTAssertEqual(refresher.calls, 0)
        XCTAssertFalse(log.all.contains { $0.hasPrefix("write") })
        XCTAssertEqual(live.switchCount, 0)
    }

    func testAnExpiredCurrentLoginIsReportedAndNeverRefreshed() async throws {
        let vault = FakeVault([FakeAccounts.login("me@x.com"), FakeAccounts.setupToken("b@x.com")])
        let refresher = FakeRefresher()
        let probe = StandInProbe()
        let accounts = try await usage(
            vault, live: loggedIn(as: "me@x.com", expiresIn: -1), refresher: refresher, probe: probe)
        assertFailed(accounts.quotas.first, expiredText)
        XCTAssertEqual(refresher.calls, 0)
        XCTAssertEqual(probe.tokens, ["setup-b@x.com"])
        XCTAssertNotNil(accounts.quotas.last?.fiveHourPct)
        XCTAssertEqual(accounts.measuredAt, now)
    }

    func testACurrentLoginWithNoExpiryOrExpiringNowIsMeasured() async throws {
        for expiresIn in [nil, 0] as [TimeInterval?] {
            let probe = StandInProbe()
            _ = try await usage(
                FakeVault([FakeAccounts.login("me@x.com")]), live: loggedIn(as: "me@x.com", expiresIn: expiresIn),
                probe: probe)
            XCTAssertEqual(probe.tokens, ["live"])
        }
    }

    func testAnUnreadableCurrentLoginNeverFallsBackToTheSavedCopy() async throws {
        let locked = loggedIn(as: "me@x.com")
        locked.credentialFailure = MeasurementError(text: "The keychain is locked.")
        let missing = FakeLiveLogin(identity: ClaudeLoginIdentity(email: "me@x.com", uuid: ""))
        let expected = [
            (locked, "The keychain is locked."), (missing, ClaudeCredentialBlobError.noLogin.localizedDescription)
        ]
        for (live, text) in expected {
            let probe = StandInProbe()
            let accounts = try await usage(FakeVault([FakeAccounts.login("me@x.com")]), live: live, probe: probe)
            assertFailed(accounts.quotas.first, text)
            XCTAssertEqual(probe.requests.count, 0)
        }
    }

    /// The file names nobody, and the tokens say whose login it is.
    func testALoginHoldingTheLiveTokenIsMeasuredWithTheLiveOne() async throws {
        for (expiresIn, sent) in [(3600.0, ["live"]), (-1, [])] {
            let live = FakeLiveLogin(credential: ClaudeOAuthCredential(
                accessToken: "live", refreshToken: "refresh-a@x.com", expiresAt: (now + expiresIn) * 1000))
            let refresher = FakeRefresher()
            let probe = StandInProbe()
            let accounts = try await usage(
                FakeVault([FakeAccounts.login("a@x.com", expiresIn: -10)]), live: live, refresher: refresher,
                probe: probe)
            XCTAssertEqual(probe.tokens, sent)
            XCTAssertEqual(accounts.quotas.first?.errorText, sent.isEmpty ? expiredText : nil)
            XCTAssertEqual(refresher.calls, 0)
        }
    }

    func testALoginThatMightBeTheCurrentOneIsNeverRefreshedToMeasureIt() async throws {
        let live = FakeLiveLogin(credential: ClaudeOAuthCredential(accessToken: "live", refreshToken: "live-refresh"))
        live.profileFailure = ClaudeLoginIdentity.ConfigError.unreadable
        let refresher = FakeRefresher()
        let probe = StandInProbe()
        let accounts = try await usage(
            FakeVault([
                FakeAccounts.login("a@x.com"), FakeAccounts.login("b@x.com", expiresIn: -10),
                FakeAccounts.setupToken("c@x.com")
            ]), live: live, refresher: refresher, probe: probe)
        XCTAssertEqual(refresher.calls, 0)
        XCTAssertEqual(probe.tokens, ["access-a@x.com", "setup-c@x.com"])
        XCTAssertEqual(
            accounts.quotas.map(\.errorText),
            [nil, "can't tell if Claude Code uses this login; not refreshed", nil])
    }

    /// `a` is the current login when the accounts are listed and `b` when their
    /// tokens are read, so `a` is measured as the saved login it now is.
    func testASwitchAfterTheListingMixesUpNoNumbers() async throws {
        let vault = FakeVault([FakeAccounts.login("a@x.com"), FakeAccounts.login("b@x.com")])
        let live = loggedIn(as: "a@x.com", token: "live-a")
        let toB = ClaudeOAuthCredential(accessToken: "live-b", refreshToken: "r", expiresAt: (now + 3600) * 1000)
        vault.onRead = { if $0 == 2 { live.become(ClaudeLoginIdentity(email: "b@x.com", uuid: ""), credential: toB) } }
        let probe = StandInProbe(replies: [
            "access-a@x.com": .init(headers: StandInProbe.windows(fiveHour: 0.1)),
            "live-b": .init(headers: StandInProbe.windows(fiveHour: 0.2))
        ])
        let accounts = try await usage(vault, live: live, probe: probe)
        XCTAssertEqual(probe.tokens, ["access-a@x.com", "live-b"])
        XCTAssertEqual(accounts.quotas.map { $0.fiveHourPct?.rounded() }, [10, 20])
    }

    // MARK: - The measurement as a whole

    /// The clock moves on every read, so only a rate computed at `measuredAt`
    /// can be recomputed from it.
    func testEveryRateBelongsToTheInstantOfTheMeasurement() async throws {
        let clock = MovingClock()
        let engine = ClaudeAccountEngine(
            vault: FakeVault([FakeAccounts.setupToken("a@x.com"), FakeAccounts.login("b@x.com")]),
            liveLogin: FakeLiveLogin(), refresher: FakeRefresher(), lock: FakeLock(), now: { clock.tick() })
        let transport = ClaudeInProcessTransport(engine: engine, program: .claudeAccounts, send: StandInProbe().send)
        let reply = await transport.send(.init(operation: .usage))
        let accounts = try XCTUnwrap(try reply.get().accounts)
        let instant = try XCTUnwrap(accounts.measuredAt)
        XCTAssertEqual(accounts.quotas.count, 2)
        for reading in accounts.quotas {
            XCTAssertNotNil(reading.fiveHourBurnRate)
            XCTAssertEqual(reading.fiveHourBurnRate, ClaudeQuotaBurnRate.rate(
                pct: reading.fiveHourPct, resetsAt: reading.fiveHourResetsAt,
                windowSeconds: ClaudeQuotaBurnRate.fiveHourWindowSeconds, now: instant))
            XCTAssertEqual(reading.sevenDayBurnRate, ClaudeQuotaBurnRate.rate(
                pct: reading.sevenDayPct, resetsAt: reading.sevenDayResetsAt,
                windowSeconds: ClaudeQuotaBurnRate.sevenDayWindowSeconds, now: instant))
        }
    }

    /// Answered from the engine alone: the only thing it sends is the probe, to
    /// the API, in the tool's own name.
    func testMeasuringReachesOnlyTheAPIInTheToolsOwnName() async throws {
        let probe = StandInProbe()
        let vault = FakeVault([FakeAccounts.login("a@x.com"), FakeAccounts.setupToken("b@x.com")])
        let accounts = try await usage(vault, probe: probe)
        XCTAssertEqual(accounts.quotas.compactMap(\.fiveHourPct).count, 2)
        XCTAssertEqual(probe.requests.map { $0.url?.host }, ["api.anthropic.com", "api.anthropic.com"])
        XCTAssertEqual(
            probe.requests.map { $0.value(forHTTPHeaderField: "User-Agent") },
            ["claude-accounts (macOS)", "claude-accounts (macOS)"])
    }

    func testARefusedListingSendsNoProbe() async throws {
        let locked = FakeVault([FakeAccounts.login("a@x.com")])
        locked.failure = MeasurementError(text: "The keychain is locked.")
        let busy = FakeLock()
        busy.hold()
        for (vault, lock) in [(locked, FakeLock()), (FakeVault([FakeAccounts.login("a@x.com")]), busy)] {
            let probe = StandInProbe()
            let engine = FakeAccounts.engine(vault: vault, lock: lock, lockTimeout: .milliseconds(30))
            let transport = ClaudeInProcessTransport(engine: engine, program: .claudeAccounts, send: probe.send)
            guard case .failure(.refused) = await transport.send(.init(operation: .usage)) else {
                return XCTFail("a listing that can't be read must refuse")
            }
            guard case .failure(.refused) = await transport.accountStates() else {
                return XCTFail("and so must the account states")
            }
            XCTAssertEqual(probe.requests.count, 0)
        }
    }

    /// `accountStates` is `usage` without the measuring: an expired login stays
    /// expired, and nothing is sent.
    func testAccountStatesMeasureAndRefreshNothing() async throws {
        let refresher = FakeRefresher()
        let probe = StandInProbe()
        let engine = FakeAccounts.engine(
            vault: FakeVault([FakeAccounts.login("a@x.com", expiresIn: -10)]), refresher: refresher)
        let transport = ClaudeInProcessTransport(engine: engine, program: .claudeAccounts, send: probe.send)
        let response = try await transport.accountStates().get()
        XCTAssertEqual(response.accounts?.tokens.map(\.tokenState), [.expired])
        XCTAssertEqual(response.accounts?.quotas.count, 0)
        XCTAssertNil(response.accounts?.measuredAt)
        XCTAssertEqual(response.custodianConnected, true)
        XCTAssertEqual(response.callerTrust, "in-process")
        XCTAssertEqual(refresher.calls, 0)
        XCTAssertEqual(probe.requests.count, 0)
    }
}

private struct MeasurementError: LocalizedError {
    let text: String
    var errorDescription: String? { text }
}

/// A clock 100 seconds later on every read.
private final class MovingClock: @unchecked Sendable {
    private let lock = NSLock()
    private var reads = 0.0

    func tick() -> Date {
        lock.withLock {
            reads += 1
            return FakeAccounts.now.addingTimeInterval(reads * 100)
        }
    }
}
