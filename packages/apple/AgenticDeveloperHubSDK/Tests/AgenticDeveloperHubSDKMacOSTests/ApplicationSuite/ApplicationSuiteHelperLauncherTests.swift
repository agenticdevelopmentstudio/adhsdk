@testable import AgenticDeveloperHubSDKMacOS
import XCTest

/// Criteria 2.1 and 2.2 over a fake process table: the host launches a
/// helper by its URL inside the host, starts no second copy, and quits one
/// helper or all of them without quitting itself. The same cases run
/// against the built sample suite's real processes in SampleSuiteTests.
@MainActor
final class ApplicationSuiteHelperLauncherTests: XCTestCase {

    private var bundle: FakeHostBundle!
    private var processes: FakeProcessControl!
    private let suite = ApplicationSuiteFixture.definition(helpers: ["ADEmail", "ADWeb", "ADGit"])

    override func setUp() async throws {
        try await super.setUp()
        bundle = try FakeHostBundle(helpers: ["ADEmail", "ADWeb"])
        processes = FakeProcessControl()
    }

    override func tearDown() async throws {
        bundle.remove()
        try await super.tearDown()
    }

    private func launcher(
        environment: [String: String] = [:], arguments: [String]? = [], quitTimeout: TimeInterval = 0.3
    ) -> ApplicationSuiteHelperLauncher {
        ApplicationSuiteHelperLauncher(
            catalog: ApplicationSuiteHelperCatalog(definition: suite, hostBundleURL: bundle.url),
            processes: processes, environment: environment, arguments: arguments, quitTimeout: quitTimeout)
    }

    private func helperKey(_ name: String) -> String {
        FakeProcessControl.key(bundle.helperURL(name))
    }

    // MARK: - 2.1

    /// 2.1.1: the helper is opened by `<host>/Contents/Helpers/<Name>.app`.
    func test_2_1_1_launchOpensTheHelperURLInsideTheHost() async throws {
        let pid = try await launcher().launch("ADEmail")
        XCTAssertEqual(processes.opened.map { FakeProcessControl.key($0.url) }, [helperKey("ADEmail")])
        XCTAssertEqual(processes.runningProcesses(at: bundle.helperURL("ADEmail")), [pid])
    }

    /// 2.1.2: a copy with the same name running elsewhere is not the one
    /// reused; the embedded copy is opened.
    func test_2_1_2_otherCopyElsewhereIsNotReused() async throws {
        let elsewhere = bundle.root.appendingPathComponent("Build/ADEmail.app")
        let other = processes.addRunning(at: elsewhere)
        let pid = try await launcher().launch("ADEmail")
        XCTAssertNotEqual(pid, other)
        XCTAssertEqual(processes.opened.count, 1)
        XCTAssertEqual(FakeProcessControl.key(processes.opened[0].url), helperKey("ADEmail"))
    }

    /// 2.1.3: a helper the definition names but the bundle lacks fails with
    /// an error naming its path, and nothing is opened.
    func test_2_1_3_missingHelperFailsNamingThePath() async {
        do {
            _ = try await launcher().launch("ADGit")
            XCTFail("launching a helper the bundle lacks succeeded")
        } catch let error as ApplicationSuiteLaunchError {
            XCTAssertEqual(error, .helperNotInBundle(name: "ADGit", path: bundle.helperURL("ADGit").path))
            XCTAssertTrue(error.localizedDescription.contains(bundle.helperURL("ADGit").path))
        } catch {
            XCTFail("unexpected error \(error)")
        }
        XCTAssertTrue(processes.opened.isEmpty)
    }

    /// 2.1.3: a name the definition does not hold fails too.
    func test_2_1_3_unknownHelperFails() async {
        do {
            _ = try await launcher().launch("Nope")
            XCTFail("launching an unknown helper succeeded")
        } catch {
            XCTAssertEqual(error as? ApplicationSuiteLaunchError, .unknownHelper("Nope"))
        }
        XCTAssertTrue(processes.opened.isEmpty)
    }

    /// 2.1.7: launching a running helper (launched by the host) opens
    /// nothing and answers the running pid.
    func test_2_1_7_launchingARunningHelperStartsNoSecondCopy() async throws {
        let launcher = launcher()
        let first = try await launcher.launch("ADEmail")
        let second = try await launcher.launch("ADEmail")
        XCTAssertEqual(first, second)
        XCTAssertEqual(processes.opened.count, 1)
        XCTAssertEqual(processes.runningProcesses(at: bundle.helperURL("ADEmail")).count, 1)
    }

    /// 2.1.8: a helper started directly (not by the host) is found by its
    /// URL and not started again.
    func test_2_1_8_helperStartedDirectlyIsNotStartedAgain() async throws {
        let direct = processes.addRunning(at: bundle.helperURL("ADEmail"))
        let pid = try await launcher().launch("ADEmail")
        XCTAssertEqual(pid, direct)
        XCTAssertTrue(processes.opened.isEmpty)
    }

    /// 2.1.9: two launches made back to back start one process.
    func test_2_1_9_backToBackLaunchesStartOneProcess() async throws {
        processes.openDelay = .milliseconds(200)
        let launcher = launcher()
        async let first = launcher.launch("ADEmail")
        async let second = launcher.launch("ADEmail")
        let pids = try await [first, second]
        XCTAssertEqual(pids[0], pids[1])
        XCTAssertEqual(processes.opened.count, 1)
    }

    /// 2.1.12: a host under a scratch home starts its helpers under the same
    /// one; nothing else of its environment is passed.
    func test_2_1_12_launchPassesTheScratchHome() async throws {
        _ = try await launcher(environment: ["APP_TEST_HOME": "/tmp/scratch", "OTHER": "x"]).launch("ADEmail")
        XCTAssertEqual(processes.opened.first?.environment, ["APP_TEST_HOME": "/tmp/scratch"])
    }

    /// 2.1.12: a quiet Debug host launches its helpers quietly.
    func test_2_1_12_quietHostPassesTheQuietSwitch() async throws {
        _ = try await launcher(arguments: nil).launch("ADEmail")
        XCTAssertEqual(processes.opened.first?.arguments, ["-QuietWindowPresentation", "YES"],
                       "the test host runs quietly, so its helpers are launched quietly")
    }

    // MARK: - 2.2

    /// 2.2.1: quitting a running helper ends its process.
    func test_2_2_1_quitEndsTheHelper() async {
        let pid = processes.addRunning(at: bundle.helperURL("ADEmail"))
        let result = await launcher().quit("ADEmail")
        XCTAssertEqual(result.pids, [pid])
        XCTAssertTrue(result.didQuit)
        XCTAssertFalse(processes.isRunning(pid))
    }

    /// 2.2.2: the other helper and the host keep running.
    func test_2_2_2_quitLeavesOtherHelperAndHostRunning() async {
        let email = processes.addRunning(at: bundle.helperURL("ADEmail"))
        let web = processes.addRunning(at: bundle.helperURL("ADWeb"))
        let host = processes.addRunning(at: bundle.url)
        await launcher().quit("ADEmail")
        XCTAssertFalse(processes.isRunning(email))
        XCTAssertTrue(processes.isRunning(web))
        XCTAssertTrue(processes.isRunning(host))
        XCTAssertEqual(processes.terminated, [email])
    }

    /// 2.2.3: a process with the helper's name running from elsewhere is untouched.
    func test_2_2_3_quitTargetsTheHelperURLNeverTheName() async {
        let elsewhere = processes.addRunning(at: bundle.root.appendingPathComponent("Other/ADEmail.app"))
        let helper = processes.addRunning(at: bundle.helperURL("ADEmail"))
        await launcher().quit("ADEmail")
        XCTAssertTrue(processes.isRunning(elsewhere))
        XCTAssertFalse(processes.isRunning(helper))
        XCTAssertFalse(processes.terminated.contains(elsewhere))
    }

    /// 2.2.4: quitting a helper that is not running ends nothing and does not fail.
    func test_2_2_4_quitNotRunningIsANoOp() async {
        let other = processes.addRunning(at: bundle.helperURL("ADWeb"))
        let result = await launcher().quit("ADEmail")
        XCTAssertFalse(result.wasRunning)
        XCTAssertTrue(result.didQuit)
        XCTAssertTrue(processes.terminated.isEmpty)
        XCTAssertTrue(processes.isRunning(other))
    }

    /// 2.2.5: quitting the helpers together with several running ends each one.
    func test_2_2_5_quitAllEndsEveryRunningHelper() async {
        let email = processes.addRunning(at: bundle.helperURL("ADEmail"))
        let web = processes.addRunning(at: bundle.helperURL("ADWeb"))
        let results = await launcher().quitAll()
        XCTAssertFalse(processes.isRunning(email))
        XCTAssertFalse(processes.isRunning(web))
        XCTAssertTrue(results.allSatisfy(\.didQuit))
    }

    /// 2.2.6: with one running, that one ends and the others fail on nothing;
    /// with none running, nothing ends.
    func test_2_2_6_quitAllWithSomeOrNoneRunning() async {
        let launcher = launcher()
        let web = processes.addRunning(at: bundle.helperURL("ADWeb"))
        var results = await launcher.quitAll()
        XCTAssertFalse(processes.isRunning(web))
        XCTAssertEqual(results.filter(\.wasRunning).map(\.name), ["ADWeb"])
        XCTAssertTrue(results.allSatisfy(\.didQuit))
        results = await launcher.quitAll()
        XCTAssertTrue(results.allSatisfy { !$0.wasRunning && $0.didQuit })
        XCTAssertEqual(processes.terminated, [web])
    }

    /// 2.2.7: quitting the helpers together never quits the host.
    func test_2_2_7_quitAllLeavesTheHostRunning() async {
        let host = processes.addRunning(at: bundle.url)
        processes.addRunning(at: bundle.helperURL("ADEmail"))
        await launcher().quitAll()
        XCTAssertTrue(processes.isRunning(host))
        XCTAssertFalse(processes.terminated.contains(host))
    }

    /// 2.2.9: a helper that ignores the request is reported still running.
    func test_2_2_9_helperThatIgnoresQuitIsReported() async {
        let pid = processes.addRunning(at: bundle.helperURL("ADEmail"))
        processes.ignoresTerminate = [pid]
        let start = Date()
        let result = await launcher(quitTimeout: 0.3).quit("ADEmail")
        XCTAssertEqual(result.stillRunning, [pid])
        XCTAssertFalse(result.didQuit)
        XCTAssertGreaterThanOrEqual(Date().timeIntervalSince(start), 0.3)
    }

    /// 2.2.10: the launcher drives more than one helper (the sample suite has two).
    func test_2_2_10_launcherServesSeveralHelpers() async throws {
        let launcher = launcher()
        let email = try await launcher.launch("ADEmail")
        let web = try await launcher.launch("ADWeb")
        XCTAssertNotEqual(email, web)
        XCTAssertTrue(launcher.isAnyHelperRunning)
    }

    // MARK: - 8.22: a launch answers once the opened app can be addressed by pid

    /// 8.22 (K5, K6): `openApplication` can answer before the app has checked
    /// in, when no `NSRunningApplication` has its pid and a quit sent by pid
    /// is lost. The real process control waits for the app to be addressable;
    /// the wait ends as soon as the condition holds.
    func test_8_22_k_launchWaitEndsOnceTheOpenedAppIsAddressable() async {
        var polls = 0
        let settled = await WorkspaceApplicationSuiteProcessControl.waitUntil(timeout: 5, interval: 0.01) {
            polls += 1
            return polls >= 3
        }
        XCTAssertTrue(settled)
        XCTAssertEqual(polls, 3)
    }

    /// 8.22: an app that never becomes addressable ends the wait at its bound,
    /// and the wait says so.
    func test_8_22_k_launchWaitGivesUpAtItsBound() async {
        let start = Date()
        let settled = await WorkspaceApplicationSuiteProcessControl.waitUntil(timeout: 0.3, interval: 0.01) { false }
        let elapsed = Date().timeIntervalSince(start)
        XCTAssertFalse(settled)
        XCTAssertGreaterThanOrEqual(elapsed, 0.3)
        XCTAssertLessThan(elapsed, 2)
    }
}
