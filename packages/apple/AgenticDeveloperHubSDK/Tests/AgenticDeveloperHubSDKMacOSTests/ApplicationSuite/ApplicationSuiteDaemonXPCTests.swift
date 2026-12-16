import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import XCTest

/// Criterion 4.2, in process: the client and the daemon's listener over an
/// anonymous XPC listener, and a Mach service nobody vends. The same cases
/// over the sample suite's real daemon are `SampleSuiteDaemonTests`.
@MainActor
final class ApplicationSuiteDaemonXPCTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    /// 4.2.1 (a): a call on the daemon's protocol returns its reply.
    func test_4_2_1_callGetsReply() async throws {
        let daemon = InProcessDaemon()
        let client = ApplicationSuiteDaemonClient(
            daemonName: "adhd", machServiceName: "unused",
            connector: RecordingDaemonConnector(endpoint: daemon.endpoint))
        let echo = try await client.echo("hello")
        XCTAssertEqual(echo.text, "hello")
        XCTAssertEqual(echo.pid, getpid())
    }

    /// 4.2.1 (a): an app connects by the Mach service name the definition
    /// gives its daemon, never a literal of its own.
    func test_4_2_1_appConnectsByDefinitionsMachServiceName() async throws {
        let suite = ApplicationSuiteFixture.definition(daemon: "adhd")
        let bundle = try FakeHostBundle(helpers: ["ADEmail"])
        defer { bundle.remove() }
        try FakeHostBundle.makeApp(
            at: bundle.url.appendingPathComponent("Contents/Library/LoginItems/adhd.app"),
            name: "adhd", displayName: nil)
        let connector = RecordingDaemonConnector()
        let host = try DaemonAppRig.host(
            suite, bundle: bundle.url, scratch: scratch,
            registration: FakeDaemonRegistration(status: .enabled), connector: connector)
        let client = try XCTUnwrap(host.daemonController?.client)
        XCTAssertEqual(client.machServiceName, suite.daemonMachServiceName)
        XCTAssertEqual(suite.daemonMachServiceName, "com.agenticdevelopmentstudio.adkitchen.adhd")
        _ = try? await client.echo("x")
        XCTAssertFalse(connector.machServiceNames.isEmpty)
        XCTAssertTrue(connector.machServiceNames.allSatisfy { $0 == suite.daemonMachServiceName })
    }

    /// 4.2.2: the name the apps use is the name the daemon vends (both its
    /// bundle id, from one definition), and a wrong name fails rather than hangs.
    func test_4_2_2_wrongNameFailsNotHangs() async {
        let suite = ApplicationSuiteFixture.definition(daemon: "adhd")
        XCTAssertEqual(suite.daemonMachServiceName, suite.daemon?.bundleIdentifier)
        let client = ApplicationSuiteDaemonClient(daemonName: "adhd", machServiceName: "com.example.nobody.\(UUID())")
        let start = Date()
        do {
            _ = try await client.echo("x")
            XCTFail("a call to a wrong name answered")
        } catch {
            XCTAssertLessThan(Date().timeIntervalSince(start), 5)
        }
    }

    /// 4.2.3 (b): the daemon's listener requires the suite's team, read
    /// from its App Group id.
    func test_4_2_3_listenerRequiresSuiteTeam() throws {
        let suite = ApplicationSuiteDefinition.scheme(
            id: "com.agenticdevelopmentstudio.samplesuite", hostName: "SampleSuite", daemonName: "SampleDaemon",
            appGroupID: "K2NA732JAX.com.agenticdevelopmentstudio.samplesuite")
        XCTAssertEqual(suite.teamIdentifier, "K2NA732JAX")
        let listener = try ApplicationSuiteDaemonListener(definition: suite)
        XCTAssertEqual(
            listener.codeSigningRequirement,
            "anchor apple generic and certificate leaf[subject.OU] = \"K2NA732JAX\"")
        let source = (try? String(
            contentsOf: ApplicationSuiteDaemonRegistrationTests.featureFile("ApplicationSuiteDaemonListener.swift"),
            encoding: .utf8)) ?? ""
        XCTAssertTrue(source.contains("setConnectionCodeSigningRequirement(codeSigningRequirement)"))
    }

    /// 4.2.4 (b) and 4.2.5 (b) run over the real daemon, team-signed and not:
    /// `SampleSuiteDaemonTests`. Here, the requirement admits only Apple-issued
    /// certificates whose leaf names the team.
    func test_4_2_4_requirementNamesTeamLeaf() {
        let requirement = ApplicationSuiteDaemonListener.teamRequirement(teamIdentifier: "K2NA732JAX")
        XCTAssertTrue(requirement.hasPrefix("anchor apple generic"))
        XCTAssertTrue(requirement.contains("certificate leaf[subject.OU] = \"K2NA732JAX\""))
        var code: SecRequirement?
        XCTAssertEqual(SecRequirementCreateWithString(requirement as CFString, [], &code), errSecSuccess)
    }

    /// 4.2.6 (c): after the daemon goes and comes back, the next call on the
    /// same client succeeds.
    func test_4_2_6_nextCallAfterRestartSucceedsOnSameClient() async throws {
        let first = InProcessDaemon()
        let connector = RecordingDaemonConnector(endpoint: first.endpoint)
        let client = ApplicationSuiteDaemonClient(daemonName: "adhd", machServiceName: "unused", connector: connector)
        _ = try await client.echo("one")
        let second = InProcessDaemon()
        connector.point(at: second.endpoint)
        first.listener.dropConnections()
        try await Task.sleep(nanoseconds: 200_000_000)
        let echo = try await client.echo("two")
        XCTAssertEqual(echo.text, "two")
        XCTAssertEqual(connector.connectionsMade, 2)
    }

    /// 4.2.7 (d): with no daemon to reach, a call fails with an error that
    /// says the daemon is not running.
    func test_4_2_7_callWithDaemonDownSaysNotRunning() async {
        let client = ApplicationSuiteDaemonClient(
            daemonName: "adhd", machServiceName: "unused", connector: RecordingDaemonConnector())
        do {
            _ = try await client.status()
            XCTFail("a call with no daemon answered")
        } catch let error as ApplicationSuiteDaemonError {
            guard case .notRunning(let daemon, _) = error else { return XCTFail("\(error)") }
            XCTAssertEqual(daemon, "adhd")
            XCTAssertTrue(error.localizedDescription.contains("adhd is not running"), error.localizedDescription)
        } catch {
            XCTFail("not the daemon's error: \(error)")
        }
    }

    /// 4.2.8 (d): measured from the call to the error, under 5 seconds, also
    /// when the daemon accepts the connection but never answers.
    func test_4_2_8_failureArrivesWithinFiveSeconds() async {
        let down = ApplicationSuiteDaemonClient(
            daemonName: "adhd", machServiceName: "unused", connector: RecordingDaemonConnector())
        var start = Date()
        _ = try? await down.status()
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)

        let silent = InProcessDaemon()
        let hung = ApplicationSuiteDaemonClient(
            daemonName: "adhd", machServiceName: "unused",
            connector: RecordingDaemonConnector(endpoint: silent.endpoint))
        start = Date()
        do {
            _ = try await hung.call { (_: any ApplicationSuiteDaemonXPC, _: @escaping @Sendable (Int) -> Void) in }
            XCTFail("a call nobody answered returned")
        } catch let error as ApplicationSuiteDaemonError {
            XCTAssertTrue(error.localizedDescription.contains("is not running"))
        } catch {
            XCTFail("\(error)")
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    /// 8.3 (phase 8 review, finding 3): a definition whose App Group id has
    /// no team prefix makes no listener unless the caller opts in to admitting
    /// every process; then, and only then, there is no requirement.
    func test_8_3_k_listenerWithoutTeamFailsClosedUnlessOptedIn() throws {
        let suite = ApplicationSuiteDefinition.scheme(
            id: "com.agenticdevelopmentstudio.samplesuite", hostName: "SampleSuite", daemonName: "SampleDaemon",
            appGroupID: "group.com.agenticdevelopmentstudio.samplesuite")
        XCTAssertNil(suite.teamIdentifier)
        XCTAssertThrowsError(try ApplicationSuiteDaemonListener(definition: suite)) { error in
            XCTAssertEqual(
                error as? ApplicationSuiteDaemonListener.SetupError,
                .noTeamIdentifier(appGroupID: "group.com.agenticdevelopmentstudio.samplesuite"))
            XCTAssertTrue(error.localizedDescription.contains("allowsAnyCaller"))
        }
        XCTAssertThrowsError(try ApplicationSuiteDaemonListener.codeSigningRequirement(for: suite))
        XCTAssertNil(try ApplicationSuiteDaemonListener.codeSigningRequirement(for: suite, allowsAnyCaller: true))
        let teamed = ApplicationSuiteDefinition.scheme(
            id: "com.agenticdevelopmentstudio.samplesuite", hostName: "SampleSuite", daemonName: "SampleDaemon",
            appGroupID: "K2NA732JAX.com.agenticdevelopmentstudio.samplesuite")
        XCTAssertEqual(
            try ApplicationSuiteDaemonListener.codeSigningRequirement(for: teamed, allowsAnyCaller: true),
            ApplicationSuiteDaemonListener.teamRequirement(teamIdentifier: "K2NA732JAX"))
    }

    /// 8.4 (phase 8 review, finding 4): a connection the client has ended or
    /// replaced reports no loss; a loss of the current one still does.
    func test_8_4_k_lossOfReplacedConnectionIsDropped() async throws {
        let daemon = InProcessDaemon()
        let client = ApplicationSuiteDaemonClient(
            daemonName: "adhd", machServiceName: "unused",
            connector: RecordingDaemonConnector(endpoint: daemon.endpoint))
        let losses = LossRecorder()
        client.onConnectionLost { losses.record($0) }
        _ = try await client.echo("first")
        client.invalidate()
        _ = try await client.echo("second")
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(losses.all, [], "the ended connection's loss was reported")
        daemon.listener.dropConnections()
        let reported = await waitUntil(timeout: 5) { !losses.all.isEmpty }
        XCTAssertTrue(reported, "the current connection's loss was not reported")
    }
}
