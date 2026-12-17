import AgenticDeveloperHubSDKMacOS
import XCTest

/// Criteria 4.1 to 4.6 over the sample suite's real daemon, built into
/// `SampleSuite.app/Contents/Library/LoginItems/SampleDaemon.app` and, sandboxed,
/// `SampleSuiteSandboxed.app/Contents/Library/LoginItems/SampleSandboxedDaemon.app`.
///
/// These register the team-signed sample's login item on this machine (the
/// host runs under a scratch `APP_TEST_HOME` with
/// `SAMPLE_SUITE_REGISTERS_DAEMON=1`; every app is launched with
/// `SAMPLE_SUITE_CONNECTS_DAEMON=1`, so a helper attaches to the daemon as it
/// does outside a scratch home), and every test unregisters it from
/// the same build before it ends (`tearDown`), then checks launchd holds no
/// service for it. The apps are child processes driven by the probe, never
/// activated; each is quit by pid. A sandboxed run keeps its scratch home in
/// the App Group container, where the sandbox lets it write, and deletes it
/// itself (`remove-test-home`).
final class SampleSuiteDaemonTests: XCTestCase {

    static var products: URL {
        Bundle(for: SampleSuiteDaemonTests.self).bundleURL.deletingLastPathComponent()
    }
    static var host: URL { products.appendingPathComponent("SampleSuite.app", isDirectory: true) }
    static var helper: URL { host.appendingPathComponent("Contents/Helpers/SampleHelper.app", isDirectory: true) }
    static var daemon: URL {
        host.appendingPathComponent("Contents/Library/LoginItems/SampleDaemon.app", isDirectory: true)
    }
    static var sandboxedHost: URL { products.appendingPathComponent("SampleSuiteSandboxed.app", isDirectory: true) }
    static var sandboxedHelper: URL {
        sandboxedHost.appendingPathComponent("Contents/Helpers/SampleSandboxedHelper.app", isDirectory: true)
    }
    static var sandboxedDaemon: URL {
        sandboxedHost.appendingPathComponent("Contents/Library/LoginItems/SampleSandboxedDaemon.app", isDirectory: true)
    }

    static let declares = [SampleSuite.daemonVariable: "1", "SAMPLE_SUITE_CONNECTS_DAEMON": "1"]
    static let registers = declares.merging(["SAMPLE_SUITE_REGISTERS_DAEMON": "1"]) { _, new in new }
    static var plainSuite: ApplicationSuiteDefinition {
        SampleSuite.definition(sandboxed: false, environment: declares)
    }
    static var sandboxedSuite: ApplicationSuiteDefinition {
        SampleSuite.definition(sandboxed: true, environment: declares)
    }
    static var plainLabel: String { plainSuite.daemonMachServiceName ?? "" }
    static var sandboxedLabel: String { sandboxedSuite.daemonMachServiceName ?? "" }

    private var scratch: URL!
    private var processes: [SampleSuiteProcess] = []
    private var registeringHost: SampleSuiteProcess?
    private var launchAgentsBefore: [String] = []

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("SampleSuiteDaemonTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        launchAgentsBefore = SampleSuiteDaemonSupport.launchAgents()
    }

    override func tearDownWithError() throws {
        // Every registration made is removed from the same build, and
        // launchd is left with no service for either sample daemon.
        if let host = registeringHost {
            _ = host.ask("daemon-unregister", expecting: "daemon-state", timeout: 30)
        }
        processes.forEach { $0.stop() }
        XCTAssertTrue(processes.allSatisfy { !$0.isRunning })
        XCTAssertTrue(SampleSuiteDaemonSupport.wait(5) { !SampleSuiteDaemonSupport.jobLoaded(Self.plainLabel) })
        XCTAssertTrue(SampleSuiteDaemonSupport.wait(5) { !SampleSuiteDaemonSupport.jobLoaded(Self.sandboxedLabel) })
        XCTAssertEqual(SampleSuiteDaemonSupport.launchAgents(), launchAgentsBefore)
        if let scratch { try? FileManager.default.removeItem(at: scratch) }
    }

    // MARK: - Launching

    private func launch(
        _ app: URL, home: URL? = nil, environment: [String: String] = declares
    ) throws -> SampleSuiteProcess {
        let process = try SampleSuiteProcess(app: app, testHome: home ?? scratch, environment: environment)
        processes.append(process)
        XCTAssertNotNil(
            process.waitForLine(startingWith: "ready ", timeout: 60), "\(app.lastPathComponent) never became ready")
        return process
    }

    /// The host, registering its daemon, once it reports it running.
    private func registeredHost(_ app: URL = host, home: URL? = nil) throws -> SampleSuiteProcess {
        let host = try launch(app, home: home, environment: Self.registers)
        registeringHost = host
        XCTAssertTrue(SampleSuiteDaemonSupport.wait(20) {
            host.ask("daemon-state", expecting: "daemon-state", timeout: 5)?.contains("Running") ?? false
        }, "the daemon never ran")
        return host
    }

    /// A helper of the suite, once it reports itself attached to the
    /// running daemon (its own state is running only while it is attached).
    private func attachedHelper(_ app: URL = helper, home: URL? = nil) throws -> SampleSuiteProcess {
        let helper = try launch(app, home: home)
        XCTAssertTrue(SampleSuiteDaemonSupport.wait(20) {
            helper.ask("daemon-state", expecting: "daemon-state", timeout: 5)?.hasPrefix("daemon-state Running") ?? false
        }, "the helper never attached to the daemon")
        return helper
    }

    private func pid(in state: String?) -> Int32? {
        guard let state, let range = state.range(of: "|pid ") else { return nil }
        return Int32(state[range.upperBound...].prefix { $0.isNumber })
    }

    /// Waits past launchd's ten-second minimum run time, so a daemon that is
    /// stopped is started again at once rather than throttled.
    private func pastMinimumRuntime() { Thread.sleep(forTimeInterval: 11) }

    // MARK: - 4.1

    /// 4.1.1 (a): the built host holds its daemon as an app bundle in
    /// `Contents/Library/LoginItems/`, its id the host's, a dot, its name lower-cased.
    func test_4_1_1_daemonIsAppBundleInLoginItems() throws {
        let info = try XCTUnwrap(NSDictionary(contentsOf: Self.daemon.appendingPathComponent("Contents/Info.plist")))
        XCTAssertEqual(info["CFBundleIdentifier"] as? String, "com.agenticdevelopmentstudio.samplesuite.sampledaemon")
        XCTAssertEqual(info["CFBundleIdentifier"] as? String, Self.plainSuite.daemon?.bundleIdentifier)
        XCTAssertEqual(info["CFBundlePackageType"] as? String, "APPL")
        XCTAssertTrue(FileManager.default.isExecutableFile(
            atPath: Self.daemon.appendingPathComponent("Contents/MacOS/SampleDaemon").path))
    }

    /// 4.1.3 (a): no Dock icon, declared and running.
    func test_4_1_3_daemonHasNoDockPresence() throws {
        let info = try XCTUnwrap(NSDictionary(contentsOf: Self.daemon.appendingPathComponent("Contents/Info.plist")))
        XCTAssertTrue((info["LSUIElement"] as? Bool) == true || (info["LSBackgroundOnly"] as? Bool) == true)
        _ = try registeredHost()
        let pid = try XCTUnwrap(SampleSuiteDaemonSupport.jobPID(Self.plainLabel))
        XCTAssertFalse(SampleSuiteDaemonSupport.applicationType(pid).contains("Foreground"))
    }

    /// 4.1.9 and 4.1.4: registered once on this machine, launchd shows the
    /// daemon's service, no file appears in `~/Library/LaunchAgents`; then
    /// unregistered, the service is gone.
    func test_4_1_9_liveRegisterThenUnregister() throws {
        let host = try registeredHost()
        let registered = SampleSuiteDaemonSupport.launchctlPrint(Self.plainLabel)
        XCTAssertTrue(registered.contains("managed_by = com.apple.xpc.ServiceManagement"), registered)
        XCTAssertTrue(registered.contains("\"\(Self.plainLabel)\""), "its Mach service is its bundle id")
        XCTAssertEqual(SampleSuiteDaemonSupport.launchAgents(), launchAgentsBefore)
        let state = host.ask("daemon-unregister", expecting: "daemon-state", timeout: 30)
        XCTAssertTrue(state?.hasPrefix("daemon-state Not registered") ?? false, state ?? "no answer")
        XCTAssertTrue(SampleSuiteDaemonSupport.wait(5) { !SampleSuiteDaemonSupport.jobLoaded(Self.plainLabel) })
    }

    // MARK: - 4.2

    /// 4.2.1 (a) and 4.2.4 (b): a team-signed app of the suite calls the
    /// daemon by the definition's Mach service name and gets its reply.
    func test_4_2_1_appCallsDaemonAndGetsReply() throws {
        let host = try registeredHost()
        XCTAssertEqual(host.ask("daemon-service", expecting: "daemon-service"), "daemon-service \(Self.plainLabel)")
        let echo = host.ask("daemon-echo hello", expecting: "daemon-")
        XCTAssertTrue(echo?.hasPrefix("daemon-echo hello pid ") ?? false, echo ?? "no answer")
    }

    /// 4.2.4 (b): the helper, also team-signed, is admitted.
    func test_4_2_4_teamSignedHelperAdmitted() throws {
        _ = try registeredHost()
        let helper = try launch(Self.helper)
        let echo = helper.ask("daemon-echo from-helper", expecting: "daemon-")
        XCTAssertTrue(echo?.hasPrefix("daemon-echo from-helper pid ") ?? false, echo ?? "no answer")
    }

    /// 4.2.5 (b): a caller not signed by the team (this test process, the
    /// Apple-signed xctest) is refused: an error, no reply.
    ///
    /// Synchronous, like every other test here, so the host is launched and
    /// stopped on the main thread. Launched from an async test's executor
    /// thread, the host's exit went unseen by `Process`: a sample of the
    /// hung xctest showed `tearDown`'s `stop()` in `waitUntilExit()` on the
    /// main thread with the host already gone and reaped. The call itself
    /// runs in a task.
    func test_4_2_5_callerOutsideTeamRefused() throws {
        _ = try registeredHost()
        let client = ApplicationSuiteDaemonClient(daemonName: "SampleDaemon", machServiceName: Self.plainLabel)
        let outcome = CallOutcome()
        let answered = expectation(description: "the daemon's answer to a caller outside the team")
        Task.detached {
            do {
                outcome.set(.success(try await client.echo("intruder")))
            } catch {
                outcome.set(.failure(error))
            }
            answered.fulfill()
        }
        wait(for: [answered], timeout: client.callTimeout * 2 + 1)
        switch outcome.result {
        case let .success(answer)?:
            XCTFail("a caller outside the team got a reply: \(answer)")
        case let .failure(error)?:
            XCTAssertTrue(error is ApplicationSuiteDaemonError, "\(error)")
        case nil:
            XCTFail("the call neither answered nor failed")
        }
    }

    /// 4.2.6 (c): the daemon is stopped and started again while the app
    /// runs; the app's next call on the same client succeeds, its pid unchanged.
    func test_4_2_6_nextCallAfterDaemonRestartSucceeds() throws {
        let host = try registeredHost()
        pastMinimumRuntime()
        let appPID = host.pid
        let old = try XCTUnwrap(SampleSuiteDaemonSupport.jobPID(Self.plainLabel))
        kill(old, SIGKILL)
        XCTAssertTrue(SampleSuiteDaemonSupport.wait(10) {
            guard let now = SampleSuiteDaemonSupport.jobPID(Self.plainLabel) else { return false }
            return now != old
        })
        let echo = host.ask("daemon-echo again", expecting: "daemon-")
        XCTAssertTrue(echo?.hasPrefix("daemon-echo again pid ") ?? false, echo ?? "no answer")
        XCTAssertEqual(host.pid, appPID)
        XCTAssertTrue(host.isRunning)
    }

    /// 4.2.7 (d) and 4.2.8: with the daemon unregistered (not running, not
    /// startable), a call fails within 5 seconds saying it is not running.
    func test_4_2_7_callWithDaemonDownFailsWithinFiveSeconds() throws {
        let host = try registeredHost()
        _ = host.ask("daemon-unregister", expecting: "daemon-state", timeout: 30)
        let answer = try XCTUnwrap(host.ask("daemon-echo nobody", expecting: "daemon-", timeout: 10))
        XCTAssertTrue(answer.hasPrefix("daemon-error ms "), answer)
        let elapsed = Int(answer.dropFirst("daemon-error ms ".count).prefix { $0.isNumber }) ?? .max
        XCTAssertLessThan(elapsed, 5000)
        XCTAssertTrue(answer.contains("SampleDaemon is not running"), answer)
    }

    // MARK: - 4.3

    /// 4.3.3 (a): at login, after every app of the suite has quit, the
    /// daemon is still running, same pid, 30 seconds later.
    func test_4_3_3_atLoginDaemonOutlivesApps() throws {
        let host = try registeredHost()
        _ = host.ask("daemon-mode at-login", expecting: "daemon-mode-is")
        let pid = try XCTUnwrap(SampleSuiteDaemonSupport.jobPID(Self.plainLabel))
        host.stop()
        Thread.sleep(forTimeInterval: 31)
        XCTAssertTrue(SampleSuiteDaemonSupport.isAlive(pid))
        XCTAssertEqual(SampleSuiteDaemonSupport.jobPID(Self.plainLabel), pid)
        // Relaunched to unregister in tearDown.
        _ = try registeredHost()
    }

    /// 4.3.4, 4.3.5 and 4.3.6 (b): while apps run, the daemon outlives one
    /// app while another runs, exits within 30 seconds of the last, and the
    /// next app's launch starts it again.
    func test_4_3_5_whileAppsRunFollowsTheApps() throws {
        let host = try registeredHost()
        _ = host.ask("daemon-mode while-apps-run", expecting: "daemon-mode-is")
        let helper = try attachedHelper()
        XCTAssertTrue(helper.ask("daemon-echo up", expecting: "daemon-")?.hasPrefix("daemon-echo") ?? false)
        let pid = try XCTUnwrap(SampleSuiteDaemonSupport.jobPID(Self.plainLabel))
        host.stop()
        Thread.sleep(forTimeInterval: 15)
        XCTAssertTrue(SampleSuiteDaemonSupport.isAlive(pid), "4.3.6: one app still runs")
        helper.stop()
        let quit = Date()
        XCTAssertTrue(SampleSuiteDaemonSupport.wait(30) { !SampleSuiteDaemonSupport.isAlive(pid) }, "4.3.5")
        XCTAssertLessThan(Date().timeIntervalSince(quit), 30)
        // 4.3.4: launching an app with the daemon not running starts it.
        let again = try registeredHost()
        let state = again.ask("daemon-state", expecting: "daemon-state")
        XCTAssertNotNil(self.pid(in: state))
        XCTAssertNotEqual(self.pid(in: state), pid)
    }

    /// 4.3.7 (c): a change of mode in the helper is seen by the host and the
    /// daemon with no relaunch, and the next behaviour follows it.
    func test_4_3_7_modeChangeInHelperTakesEffect() throws {
        let host = try registeredHost()
        _ = host.ask("daemon-mode while-apps-run", expecting: "daemon-mode-is")
        let helper = try launch(Self.helper)
        let pids = (host.pid, helper.pid)
        XCTAssertEqual(helper.ask("daemon-mode at-login", expecting: "daemon-mode-is"), "daemon-mode-is at-login")
        XCTAssertTrue(SampleSuiteDaemonSupport.wait(2) {
            host.ask("daemon-mode", expecting: "daemon-mode-is", timeout: 1) == "daemon-mode-is at-login"
        })
        // 4.3.8: the host's open panel's Runs popup moved too.
        let panel = host.collect("daemon-panel", until: "end daemon-panel")
        XCTAssertTrue(panel.contains { $0.hasPrefix("control settings.daemon.run-mode|Runs|At Login|") }, "\(panel)")
        XCTAssertEqual(host.pid, pids.0)
        XCTAssertEqual(helper.pid, pids.1)
        let pid = try XCTUnwrap(SampleSuiteDaemonSupport.jobPID(Self.plainLabel))
        helper.stop()
        host.stop()
        Thread.sleep(forTimeInterval: 31)
        XCTAssertTrue(SampleSuiteDaemonSupport.isAlive(pid), "at login now: the daemon stays")
        _ = try registeredHost()
    }

    // MARK: - 4.4

    /// 4.4.5 (c) live: Restart from the panel, after which the pid differs.
    func test_4_4_5_restartChangesDaemonPid() throws {
        let host = try registeredHost()
        pastMinimumRuntime()
        let before = SampleSuiteDaemonSupport.jobPID(Self.plainLabel)
        let state = host.ask("daemon-restart", expecting: "daemon-state", timeout: 30)
        XCTAssertNotNil(pid(in: state))
        XCTAssertNotEqual(pid(in: state), before)
        XCTAssertEqual(SampleSuiteDaemonSupport.jobPID(Self.plainLabel), pid(in: state))
    }

    /// 4.4.10: the sample helper's Daemon panel, drawn off screen (the
    /// window server is not asked, so it works sunk or locked), shows the
    /// status row, the Runs popup and Restart.
    func test_4_4_10_helperDaemonPanelCapture() throws {
        _ = try registeredHost()
        let helper = try attachedHelper()
        let controls = helper.collect("daemon-panel", until: "end daemon-panel")
        let running = "control settings.daemon.status|Status|Running"
        XCTAssertTrue(controls.contains { $0.hasPrefix(running) }, "\(controls)")
        XCTAssertTrue(controls.contains { $0.hasPrefix("control settings.daemon.run-mode|Runs|") })
        let restart = "control settings.daemon.restart|Restart|Restart|shown|enabled"
        XCTAssertTrue(controls.contains { $0.hasPrefix(restart) })
        let png = scratch.appendingPathComponent("daemon-panel.png")
        let answer = helper.ask("panel-png System/Daemon \(png.path)", expecting: "png ", timeout: 30)
        XCTAssertNotNil(answer)
        XCTAssertTrue(FileManager.default.fileExists(atPath: png.path))
    }

    // MARK: - 4.5

    /// 4.5.2 (a) live: the daemon's process is killed while an app runs;
    /// within 10 seconds a new daemon runs and the app's next call
    /// succeeds, with no prompt.
    func test_4_5_2_killedDaemonRecoveredLive() throws {
        let host = try registeredHost()
        pastMinimumRuntime()
        let old = try XCTUnwrap(SampleSuiteDaemonSupport.jobPID(Self.plainLabel))
        kill(old, SIGKILL)
        let killed = Date()
        XCTAssertTrue(SampleSuiteDaemonSupport.wait(10) {
            let state = host.ask("daemon-state", expecting: "daemon-state", timeout: 2)
            guard let now = self.pid(in: state) else { return false }
            return now != old
        })
        XCTAssertLessThan(Date().timeIntervalSince(killed), 10)
        XCTAssertTrue(host.ask("daemon-echo back", expecting: "daemon-")?.hasPrefix("daemon-echo back") ?? false)
        XCTAssertNil(host.waitForLine(startingWith: "daemon-alert", timeout: 0.1), "no prompt")
    }

    // MARK: - 4.6

    private static let groupID = "K2NA732JAX.com.agenticdevelopmentstudio.samplesuite"

    private func assertSandboxedEntitlements(_ bundle: URL, file: StaticString = #filePath, line: UInt = #line) {
        let entitlements = SampleSuiteDaemonSupport.entitlements(bundle)
        XCTAssertEqual(entitlements["com.apple.security.app-sandbox"] as? Bool, true, file: file, line: line)
        XCTAssertEqual(entitlements["com.apple.security.application-groups"] as? [String], [Self.groupID],
                       file: file, line: line)
    }

    /// 4.6.1 (a): the sandboxed host.
    func test_4_6_1_sandboxedHostEntitlements() { assertSandboxedEntitlements(Self.sandboxedHost) }

    /// 4.6.2 (a): the sandboxed helper.
    func test_4_6_2_sandboxedHelperEntitlements() { assertSandboxedEntitlements(Self.sandboxedHelper) }

    /// 4.6.3 (a): the sandboxed daemon, inside the host's `Contents/Library/LoginItems/`.
    func test_4_6_3_sandboxedDaemonEntitlements() { assertSandboxedEntitlements(Self.sandboxedDaemon) }

    /// 4.6.4: all three team-signed, never ad hoc.
    func test_4_6_4_sandboxedBundlesTeamSigned() {
        for bundle in [Self.sandboxedHost, Self.sandboxedHelper, Self.sandboxedDaemon] {
            XCTAssertEqual(SampleSuiteDaemonSupport.teamIdentifier(bundle), "K2NA732JAX", bundle.lastPathComponent)
        }
    }

    /// 4.6.5 (b): the sandboxed daemon's Mach service name, vended and used,
    /// starts with the App Group id and a dot.
    func test_4_6_5_sandboxedMachServiceStartsWithGroup() throws {
        XCTAssertTrue(Self.sandboxedLabel.hasPrefix(Self.groupID + "."))
        let plist = Self.sandboxedDaemon.appendingPathComponent("Contents/Info.plist")
        let info = try XCTUnwrap(NSDictionary(contentsOf: plist))
        XCTAssertEqual(info["CFBundleIdentifier"] as? String, Self.sandboxedLabel, "launchd vends its bundle id")
    }

    /// The sandboxed run's scratch home, inside the group container.
    private var groupScratchHome: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Group Containers/\(Self.groupID)/scratch/tests-\(UUID().uuidString)")
    }

    /// 4.6.6 (c) and 4.6.7 (d): sandboxed, the helper reads a shared setting
    /// the host wrote and calls the daemon over XPC.
    func test_4_6_6_sandboxedSharedSettingAndXPC() throws {
        let home = groupScratchHome
        let host = try registeredHost(Self.sandboxedHost, home: home)
        defer { _ = host.ask("remove-test-home", expecting: "removed", timeout: 10) }
        XCTAssertEqual(host.ask("daemon-service", expecting: "daemon-service"), "daemon-service \(Self.sandboxedLabel)")
        host.send("set appearance_mode dark")
        let helper = try launch(Self.sandboxedHelper, home: home)
        XCTAssertTrue(SampleSuiteDaemonSupport.wait(2) {
            helper.ask("get appearance_mode", expecting: "value appearance_mode", timeout: 1)
                == "value appearance_mode dark"
        })
        let echo = helper.ask("daemon-echo sandboxed", expecting: "daemon-")
        XCTAssertTrue(echo?.hasPrefix("daemon-echo sandboxed pid ") ?? false, echo ?? "no answer")
    }

    /// 4.6.8 and 4.6.9 (e): the unsandboxed suite passes the same two checks.
    func test_4_6_8_unsandboxedSharedSettingAndXPC() throws {
        let host = try registeredHost()
        host.send("set appearance_mode dark")
        let helper = try launch(Self.helper)
        XCTAssertTrue(SampleSuiteDaemonSupport.wait(2) {
            helper.ask("get appearance_mode", expecting: "value appearance_mode", timeout: 1)
                == "value appearance_mode dark"
        })
        let echo = helper.ask("daemon-echo plain", expecting: "daemon-")
        XCTAssertTrue(echo?.hasPrefix("daemon-echo plain pid ") ?? false, echo ?? "no answer")
    }

    /// 4.6.10: the unsandboxed build carries no App Sandbox entitlement.
    func test_4_6_10_unsandboxedBuildHasNoSandbox() {
        for bundle in [Self.host, Self.helper, Self.daemon] {
            XCTAssertNil(SampleSuiteDaemonSupport.entitlements(bundle)["com.apple.security.app-sandbox"],
                         bundle.lastPathComponent)
        }
    }
}

extension SampleSuiteDaemonTests {

    /// One daemon call's result, handed from its task to the test.
    final class CallOutcome: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: Result<ApplicationSuiteDaemonClient.Echo, any Error>?

        var result: Result<ApplicationSuiteDaemonClient.Echo, any Error>? { lock.withLock { stored } }

        func set(_ result: Result<ApplicationSuiteDaemonClient.Echo, any Error>) {
            lock.withLock { stored = result }
        }
    }
}
