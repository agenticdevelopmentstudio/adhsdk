@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDK
import XCTest

/// `claude-accounts` over the in-process transport: `usage` probes each saved
/// credential once and prints what came back, and no other command probes.
final class ClaudeUsageCommandTests: XCTestCase {

    private typealias Ran = (code: Int32, stdout: String, stderr: String)

    /// One saved login that has expired, one that hasn't, and a setup token on
    /// an account that also has a login.
    private func world(probe: StandInProbe = StandInProbe(), refresher: FakeRefresher = FakeRefresher()) -> World {
        World(
            vault: FakeVault([
                FakeAccounts.login("home@x.com", expiresIn: -10), FakeAccounts.login("work@x.com"),
                FakeAccounts.setupToken("work@x.com")
            ]),
            refresher: refresher, probe: probe)
    }

    private func json(_ ran: Ran, file: StaticString = #filePath, line: UInt = #line) throws -> [String: Any] {
        XCTAssertEqual(ran.code, 0, ran.stderr, file: file, line: line)
        let object = try JSONSerialization.jsonObject(with: Data(ran.stdout.utf8))
        return try XCTUnwrap(object as? [String: Any], file: file, line: line)
    }

    private func quotas(_ ran: Ran) throws -> [[String: Any]] {
        try XCTUnwrap(try json(ran)["quotas"] as? [[String: Any]])
    }

    // MARK: - Only `usage` probes

    private func assertProbesNothing(
        _ arguments: [String], terminal: StandInTerminal = StandInTerminal(), refreshes: Int = 0,
        file: StaticString = #filePath, line: UInt = #line
    ) async {
        let world = world()
        _ = await world.run(arguments, terminal: terminal)
        XCTAssertEqual(world.probe.requests.count, 0, "\(arguments) sent a probe", file: file, line: line)
        XCTAssertEqual(world.refresher.calls, refreshes, "\(arguments) refreshes", file: file, line: line)
    }

    func testListProbesNothing() async {
        await assertProbesNothing(["list"])
        await assertProbesNothing(["list", "--json"])
    }

    func testWhichProbesNothing() async {
        await assertProbesNothing(["which"])
        await assertProbesNothing(["which"], terminal: StandInTerminal(pinnedToken: "access-work@x.com"))
    }

    func testDoctorProbesNothing() async {
        await assertProbesNothing(["doctor"])
        let ran = await world().run(["doctor"])
        XCTAssertTrue(ran.stdout.contains("✓ the saved accounts answer"), ran.stdout)
        XCTAssertTrue(ran.stdout.contains("✓ 3 saved credentials"), ran.stdout)
    }

    func testStartingClaudeProbesNothing() async {
        let world = world()
        let terminal = StandInTerminal()
        _ = await world.run(["work", "-p", "hello"], terminal: terminal)
        XCTAssertEqual(terminal.started.all, ["setup-work@x.com"])
        XCTAssertEqual(world.probe.requests.count, 0)
        // A login too short-lived to start with is refreshed, as it always was.
        await assertProbesNothing(["home"], refreshes: 1)
    }

    func testUseProbesNothing() async {
        await assertProbesNothing(["use", "work"], terminal: StandInTerminal(stdoutIsTTY: false))
        await assertProbesNothing(["use"], terminal: StandInTerminal(stdoutIsTTY: false, typed: "2"))
        await assertProbesNothing(["use", "nobody"], terminal: StandInTerminal(stdoutIsTTY: false))
    }

    func testTokenProbesNothing() async {
        await assertProbesNothing(["token", "work"], terminal: StandInTerminal(confirms: true))
        await assertProbesNothing(["token", "work"], terminal: StandInTerminal(confirms: false))
        await assertProbesNothing(["token"], terminal: StandInTerminal(typed: "2", confirms: true))
    }

    func testResolvingANameToSwitchOrForgetProbesNothing() async {
        await assertProbesNothing(["switch", "work", "--any"], refreshes: 1)
        await assertProbesNothing(["switch", "nobody"])
        await assertProbesNothing(["forget", "home"], terminal: StandInTerminal(confirms: true))
        await assertProbesNothing(["forget", "home"], terminal: StandInTerminal(confirms: false))
    }

    func testTheRemainingCommandsProbeNothing() async {
        await assertProbesNothing(["save", "new@x.com"], terminal: StandInTerminal(typed: "a-token"))
        for arguments in [
            ["save-login"], ["clear"], ["shell-init"], ["help"], ["--nonsense"], ["nobody"]
        ] {
            await assertProbesNothing(arguments)
        }
    }

    func testRefreshingASavedLoginProbesNothing() async {
        let world = world()
        _ = await world.transport.send(.init(operation: .refresh, itemKey: "oauth:home@x.com"))
        XCTAssertEqual(world.refresher.calls, 1)
        XCTAssertEqual(world.probe.requests.count, 0)
    }

    // MARK: - What `usage` probes

    func testUsageProbesEachSavedCredentialOnce() async {
        for arguments in [["usage"], [], ["usage", "--json"], ["usage", "--remeasure"]] {
            let world = world()
            let ran = await world.run(arguments)
            XCTAssertEqual(ran.code, 0, ran.stderr)
            XCTAssertEqual(
                world.probe.tokens, ["access-1", "access-work@x.com", "setup-work@x.com"], "\(arguments)")
            XCTAssertEqual(world.refresher.calls, 1, "\(arguments)")
        }
    }

    func testUsageWithNothingSavedProbesNothing() async throws {
        let world = World(vault: FakeVault())
        let printed = try json(await world.run(["usage", "--json"]))
        XCTAssertEqual((printed["quotas"] as? [Any])?.count, 0)
        XCTAssertEqual((printed["tokens"] as? [Any])?.count, 0)
        XCTAssertNil(printed["measured_at"])
        XCTAssertEqual(world.probe.requests.count, 0)
    }

    func testUsageOfANamePrintsAndProbesOnlyThatAccount() async throws {
        let world = world()
        let printed = try json(await world.run(["usage", "work", "--json"]))
        let quotas = try XCTUnwrap(printed["quotas"] as? [[String: Any]])
        XCTAssertEqual(quotas.map { $0["account"] as? String }, ["work@x.com", "work@x.com"])
        XCTAssertEqual(quotas.map { $0["credential_kind"] as? String }, ["oauth", "long-lived"])
        let tokens = try XCTUnwrap(printed["tokens"] as? [[String: Any]])
        XCTAssertEqual(tokens.map { $0["account"] as? String }, ["work@x.com", "work@x.com"])
        XCTAssertEqual(world.probe.tokens, ["access-work@x.com", "setup-work@x.com"])
        XCTAssertEqual(world.refresher.calls, 0, "the other account's login is not refreshed")
    }

    func testAnUnknownOrAmbiguousNameIsRefusedBeforeAnyProbe() async {
        for (name, reason) in [("nobody", "No saved account matches"), ("x.com", "matches 2 accounts")] {
            let world = world()
            let ran = await world.run(["usage", name])
            XCTAssertEqual(ran.code, 1)
            XCTAssertTrue(ran.stderr.contains(reason), ran.stderr)
            XCTAssertEqual(world.probe.requests.count, 0)
            XCTAssertEqual(world.refresher.calls, 0)
        }
    }

    func testALoopMeasuresOncePerPass() async throws {
        let world = World(vault: FakeVault([FakeAccounts.setupToken("a@x.com")]))
        let looping = Task { await world.run(["usage", "--loop"], loopInterval: .milliseconds(10)) }
        let deadline = Date().addingTimeInterval(5)
        while world.probe.requests.count < 2, Date() < deadline { try await Task.sleep(for: .milliseconds(5)) }
        looping.cancel()
        let ran = await looping.value
        let passes = ran.stdout.components(separatedBy: "ACCOUNT").count - 1
        XCTAssertGreaterThanOrEqual(world.probe.requests.count, 2)
        // The pass that the cancel interrupts may print without having probed.
        XCTAssertTrue((0...1).contains(passes - world.probe.requests.count), "\(passes) passes")
    }

    func testALoopThatSendsRealProbesWaitsLongerThanOneAnsweredFromACache() {
        XCTAssertEqual(ClaudeCommand.defaultLoopInterval(for: .claudeAccounts), .seconds(300))
        let hosted = ClaudeCommandProgram(
            name: "host accounts", shellFunction: "host", commandWords: ["accounts"], shellInitVariable: "A",
            clearedVariable: "B", appName: "Host", accountFingerprintsPath: nil)
        XCTAssertEqual(ClaudeCommand.defaultLoopInterval(for: hosted), .seconds(60))
    }

    // MARK: - What `usage` prints

    func testJSONCarriesEachReadingAndItsBurnRates() async throws {
        let headers = StandInProbe.windows(fiveHour: 0.5, sevenDay: 0.5)
        let world = World(
            vault: FakeVault([FakeAccounts.setupToken("a@x.com")]), probe: StandInProbe(.init(headers: headers)))
        let printed = try json(await world.run(["usage", "--json"]))
        XCTAssertEqual(printed["measured_at"] as? Double, FakeAccounts.now.timeIntervalSince1970)
        let reading = try XCTUnwrap((printed["quotas"] as? [[String: Any]])?.first)
        XCTAssertEqual(try XCTUnwrap(reading["five_hour_burn_rate"] as? Double), 1, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(reading["seven_day_burn_rate"] as? Double), 1, accuracy: 1e-9)
        XCTAssertEqual(Set(reading.keys), [
            "account", "credential_kind", "five_hour_pct", "five_hour_resets_at", "five_hour_status",
            "five_hour_burn_rate", "seven_day_pct", "seven_day_resets_at", "seven_day_status", "seven_day_burn_rate"
        ])
    }

    /// A burn rate that can't be given is a missing key: not null, not 0.
    func testJSONOmitsABurnRateThatCannotBeGiven() async throws {
        let now = Int(FakeAccounts.now.timeIntervalSince1970)
        let five = "anthropic-ratelimit-unified-5h-", seven = "anthropic-ratelimit-unified-7d-"
        let unrated: [(String, [String: String])] = [
            ("inside the first 1 percent", [five + "utilization": "0.5", five + "reset": "\(now + 17_900)"]),
            ("the reset has passed", [five + "utilization": "0.5", five + "reset": "\(now - 1)"]),
            ("no reset time", [five + "utilization": "0.5"]),
            ("no percentage", [five + "reset": "\(now + 9_000)", seven + "utilization": "0.5"])
        ]
        for (why, headers) in unrated {
            let world = World(
                vault: FakeVault([FakeAccounts.setupToken("a@x.com")]),
                probe: StandInProbe(.init(headers: headers)))
            let ran = await world.run(["usage", "--json"])
            let reading = try XCTUnwrap(try quotas(ran).first)
            XCTAssertNil(reading["error_text"], why)
            XCTAssertFalse(reading.keys.contains("five_hour_burn_rate"), why)
            XCTAssertFalse(reading.keys.contains("seven_day_burn_rate"), why)
        }
    }

    func testTheTableShowsWhatWasMeasured() async {
        let ran = await World(vault: FakeVault([FakeAccounts.setupToken("a@x.com")])).run([])
        XCTAssertEqual(ran.code, 0)
        XCTAssertTrue(ran.stdout.contains("50% ↻2h30m"), ran.stdout)
        XCTAssertTrue(ran.stdout.contains("25% ↻3d12h"), ran.stdout)
        XCTAssertTrue(ran.stdout.contains("Measured 0s ago."), ran.stdout)
    }

    func testUsageSucceedsWhenEveryProbeFails() async throws {
        let offline = StandInProbe(.init(error: URLError(.notConnectedToInternet)))
        let table = await world(probe: offline).run(["usage"])
        XCTAssertEqual(table.code, 0)
        XCTAssertEqual(table.stdout.components(separatedBy: " error ").count - 1, 3, table.stdout)

        let readings = try quotas(await world(probe: offline).run(["usage", "--json"]))
        XCTAssertEqual(readings.count, 3)
        for reading in readings {
            XCTAssertEqual(Set(reading.keys), ["account", "credential_kind", "error_text"])
        }
    }

    func testUsageFailsWhenTheSavedAccountsCannotBeRead() async {
        let vault = FakeVault([FakeAccounts.login("a@x.com")])
        vault.failure = ClaudeCredentialBlobError.noLogin
        let world = World(vault: vault)
        let ran = await world.run(["usage", "--json"])
        XCTAssertEqual(ran.code, 1)
        XCTAssertEqual(ran.stdout, "")
        XCTAssertEqual(ran.stderr, ClaudeCredentialBlobError.noLogin.localizedDescription + "\n")
        XCTAssertEqual(world.probe.requests.count, 0)
    }

    // MARK: - Secrecy

    /// Every way a token could come back to us: in a reply's body, in a header,
    /// and in the description of a failure.
    func testNoOutputHoldsAToken() async {
        let secrets = ["access-", "refresh-", "setup-", "live-secret"]
        let body = "access-1 access-work@x.com setup-work@x.com live-secret"
        var echoing = StandInProbe.windows()
        let statusHeader = "anthropic-ratelimit-unified-5h-status"
        let echo = ["access-1", "access-work@x.com", "setup-work@x.com", "live-secret"]
        func replies(_ reply: (String) -> StandInProbe.Reply) -> StandInProbe {
            StandInProbe(replies: Dictionary(uniqueKeysWithValues: echo.map { ($0, reply($0)) }))
        }
        var probes = [401, 403, 500, 200].map { status in replies { _ in .init(status: status, body: body) } }
        probes.append(replies { token in
            echoing[statusHeader] = token
            return .init(headers: echoing, body: body)
        })
        probes.append(replies { token in
            .init(error: NSError(domain: "Stand-in", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Sending \(token) failed", "request": "Bearer \(token)"
            ]))
        })
        for probe in probes {
            for arguments in [["usage"], ["usage", "--json"]] {
                let ran = await world(probe: probe).run(arguments)
                XCTAssertEqual(ran.code, 0)
                for secret in secrets {
                    XCTAssertFalse((ran.stdout + ran.stderr).contains(secret), "\(arguments) printed a token")
                }
            }
        }
    }

    /// The failures that come before a probe: a refresh, the live login's read
    /// and the credentials lock.
    func testNoFailureBeforeTheProbePrintsAToken() async {
        let live = FakeLiveLogin(
            identity: ClaudeLoginIdentity(email: "work@x.com", uuid: ""),
            credential: ClaudeOAuthCredential(accessToken: "live-secret", refreshToken: "live-secret", expiresAt: 1000))
        let refreshErrors: [ClaudeOAuthRefreshError] = [.spent, .rateLimited, .inconclusive("HTTP 500")]
        for error in refreshErrors {
            let world = World(
                vault: FakeVault([FakeAccounts.login("home@x.com", expiresIn: -10), FakeAccounts.login("work@x.com")]),
                live: live, refresher: FakeRefresher(failure: error))
            let ran = await world.run(["usage", "--json"])
            XCTAssertEqual(ran.code, 0)
            XCTAssertTrue(ran.stdout.contains("error_text"), ran.stdout)
            for secret in ["access-", "refresh-", "live-secret"] {
                XCTAssertFalse((ran.stdout + ran.stderr).contains(secret))
            }
        }
        let busy = FakeLock()
        busy.hold()
        let engine = FakeAccounts.engine(
            vault: FakeVault([FakeAccounts.login("work@x.com")]), lock: busy, lockTimeout: .milliseconds(30))
        let ran = await World.run(
            ["usage"], transport: ClaudeInProcessTransport(engine: engine, send: StandInProbe().send),
            terminal: StandInTerminal())
        XCTAssertEqual(ran.code, 1)
        XCTAssertFalse(ran.stderr.contains("access-"))
    }
}

// MARK: - Support

/// A standalone `claude-accounts` over fakes.
private struct World: Sendable {
    let vault: FakeVault
    let refresher: FakeRefresher
    let probe: StandInProbe
    let transport: ClaudeInProcessTransport

    init(
        vault: FakeVault, live: FakeLiveLogin = FakeLiveLogin(), refresher: FakeRefresher = FakeRefresher(),
        probe: StandInProbe = StandInProbe()
    ) {
        self.vault = vault
        self.refresher = refresher
        self.probe = probe
        transport = ClaudeInProcessTransport(
            engine: FakeAccounts.engine(vault: vault, live: live, refresher: refresher),
            program: .claudeAccounts, send: probe.send)
    }

    func run(
        _ arguments: [String], terminal: StandInTerminal = StandInTerminal(), loopInterval: Duration? = nil
    ) async -> (code: Int32, stdout: String, stderr: String) {
        await Self.run(arguments, transport: transport, terminal: terminal, loopInterval: loopInterval)
    }

    static func run(
        _ arguments: [String], transport: ClaudeInProcessTransport, terminal: StandInTerminal,
        loopInterval: Duration? = nil
    ) async -> (code: Int32, stdout: String, stderr: String) {
        let out = FakeLog(), err = FakeLog()
        guard let claude = try? StandInClaude.one() else {
            XCTFail("no stand-in claude could be made")
            return (-1, "", "")
        }
        let code = await ClaudeCommandRun.run(
            arguments: arguments, program: .claudeAccounts, transport: transport, terminal: terminal,
            stdout: ClaudeOutput { out.append($0) }, stderr: ClaudeOutput { err.append($0) },
            now: { FakeAccounts.now }, loopInterval: loopInterval, programCheck: claude.check)
        return (code, out.all.joined(), err.all.joined())
    }
}

/// A person at a terminal, scripted. `started` gets the token of each `claude`
/// it was asked to start.
private struct StandInTerminal: ClaudeTerminal {
    var stdinIsTTY = true
    var stdoutIsTTY = true
    var hasControllingTerminal = true
    var pinnedToken: String?
    var hasShellWrapper = true
    var machineLogin = ""
    var typed: String?
    var confirms = false
    let started = FakeLog()

    func accountName(forToken token: String) -> String { "" }
    func readLine(prompt: String) -> String? { typed }
    func confirm(prompt: String) -> Bool { confirms }
    func readSecret(prompt: String) -> String? { typed }
    func readStdin() -> String { "" }
    func execClaude(path: String, token: String, account: String, arguments: [String]) -> String {
        started.append(token)
        return "not started in a test"
    }
}
