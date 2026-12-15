import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Criteria 2.1 and 2.2 against the built sample suite's real processes:
/// the toolkit's launcher, run in this test process over the built host's
/// bundle, launches the embedded helpers by URL through Launch Services and
/// quits them. Every launch is quiet (`activates = false` and the quiet
/// presentation switch), under a scratch `APP_TEST_HOME`, and every process
/// started is quit by pid in `tearDown` (2.1.12).
@MainActor
final class SampleSuiteLaunchTests: XCTestCase {

    private var scratch: URL!
    private var launcher: ApplicationSuiteHelperLauncher!
    private var started: Set<pid_t> = []
    private var probes: [SampleSuiteProcess] = []

    static var hostApp: URL { SampleSuiteCrossProcessTests.hostApp }
    static var helperApp: URL { SampleSuiteCrossProcessTests.helperApp }
    static var secondHelperApp: URL {
        hostApp.appendingPathComponent("Contents/Helpers/SampleHelperTwo.app", isDirectory: true)
    }
    static let quiet = ["-QuietWindowPresentation", "YES"]

    override func setUp() async throws {
        try await super.setUp()
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("SampleSuiteLaunchTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        launcher = makeLauncher(definition: SampleSuite.definition)
    }

    override func tearDown() async throws {
        for probe in probes { probe.stop() }
        for pid in started { quit(pid) }
        // 2.1.12: nothing this test started is left running.
        for pid in started { XCTAssertFalse(isRunning(pid), "pid \(pid) is still running") }
        XCTAssertTrue(processes(at: Self.helperApp).isEmpty)
        XCTAssertTrue(processes(at: Self.secondHelperApp).isEmpty)
        if let scratch { try? FileManager.default.removeItem(at: scratch) }
        try await super.tearDown()
    }

    private func makeLauncher(definition: ApplicationSuiteDefinition) -> ApplicationSuiteHelperLauncher {
        ApplicationSuiteHelperLauncher(
            catalog: ApplicationSuiteHelperCatalog(definition: definition, hostBundleURL: Self.hostApp),
            environment: ["APP_TEST_HOME": scratch.path], arguments: Self.quiet, quitTimeout: 10)
    }

    private func launch(_ name: String) async throws -> pid_t {
        let pid = try await launcher.launch(name)
        started.insert(pid)
        return pid
    }

    private func processes(at bundle: URL) -> [pid_t] {
        WorkspaceApplicationSuiteProcessControl().runningProcesses(at: bundle)
    }

    private func isRunning(_ pid: pid_t) -> Bool {
        kill(pid, 0) == 0
    }

    private func quit(_ pid: pid_t) {
        NSRunningApplication(processIdentifier: pid)?.terminate()
        let deadline = Date().addingTimeInterval(10)
        while isRunning(pid), Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        if isRunning(pid) { kill(pid, SIGKILL) }
    }

    private func application(_ pid: pid_t) throws -> NSRunningApplication {
        try XCTUnwrap(NSRunningApplication(processIdentifier: pid), "no application with pid \(pid)")
    }

    private static func canonical(_ url: URL?) -> String? {
        url?.standardizedFileURL.resolvingSymlinksInPath().path
    }

    // MARK: - 2.1

    /// 2.1.1: the launched process's bundle is the copy inside the host.
    func test_2_1_1_launchedHelperIsTheEmbeddedCopy() async throws {
        let pid = try await launch(SampleSuite.helperName)
        XCTAssertEqual(Self.canonical(try application(pid).bundleURL), Self.canonical(Self.helperApp))
    }

    /// 2.1.2: with the products folder's own SampleHelper.app (same bundle
    /// id) running beside the host, the host still launches its own copy.
    func test_2_1_2_otherCopyWithSameIDIsNotUsed() async throws {
        let beside = Self.hostApp.deletingLastPathComponent().appendingPathComponent("SampleHelper.app")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: beside.path), "no second copy beside the host")
        let other = try await WorkspaceApplicationSuiteProcessControl().openApplication(
            at: beside, environment: ["APP_TEST_HOME": scratch.path], arguments: Self.quiet)
        started.insert(other)
        let pid = try await launch(SampleSuite.helperName)
        XCTAssertNotEqual(pid, other)
        XCTAssertEqual(Self.canonical(try application(pid).bundleURL), Self.canonical(Self.helperApp))
        XCTAssertEqual(Self.canonical(try application(other).bundleURL), Self.canonical(beside))
    }

    /// 2.1.3: a helper the definition names but the bundle lacks fails
    /// naming its path, and nothing starts.
    func test_2_1_3_missingHelperFailsAndLaunchesNothing() async throws {
        let definition = ApplicationSuiteDefinition.scheme(
            id: SampleSuite.definition.id, hostName: SampleSuite.hostName,
            helperNames: [SampleSuite.helperName, "SampleAbsent"], appGroupID: SampleSuite.definition.appGroupID)
        launcher = makeLauncher(definition: definition)
        let missing = Self.hostApp.appendingPathComponent("Contents/Helpers/SampleAbsent.app").path
        do {
            _ = try await launcher.launch("SampleAbsent")
            XCTFail("launching an absent helper succeeded")
        } catch {
            XCTAssertEqual(error as? ApplicationSuiteLaunchError, .helperNotInBundle(name: "SampleAbsent", path: missing))
        }
        XCTAssertTrue(processes(at: Self.helperApp).isEmpty)
    }

    /// 2.1.4: its own pid, running the helper's executable.
    func test_2_1_4_helperHasItsOwnPidAndExecutable() async throws {
        let pid = try await launch(SampleSuite.helperName)
        XCTAssertNotEqual(pid, ProcessInfo.processInfo.processIdentifier)
        XCTAssertEqual(
            Self.canonical(try application(pid).executableURL),
            Self.canonical(Self.helperApp.appendingPathComponent("Contents/MacOS/SampleHelper")))
    }

    /// 2.1.5: a regular activation policy: a Dock icon and a Cmd-Tab entry.
    func test_2_1_5_helperIsARegularApp() async throws {
        let pid = try await launch(SampleSuite.helperName)
        let app = try application(pid)
        let deadline = Date().addingTimeInterval(10)
        while app.activationPolicy != .regular, Date() < deadline { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertEqual(app.activationPolicy, .regular)
        XCTAssertFalse(app.isActive, "a launched helper is never brought forward")
    }

    /// 2.1.6: `lsappinfo` reports it a Foreground application with its own ASN.
    func test_2_1_6_lsappinfoReportsForegroundWithItsOwnASN() async throws {
        let pid = try await launch(SampleSuite.helperName)
        try await Task.sleep(for: .seconds(1))
        let info = try lsappinfo(["info", "-only", "ApplicationType", String(pid)])
        XCTAssertTrue(info.contains("type=\"Foreground\""), info)
        let helperASN = try lsappinfo(["find", "pid=\(pid)"])
        let selfASN = try lsappinfo(["find", "pid=\(ProcessInfo.processInfo.processIdentifier)"])
        XCTAssertTrue(helperASN.hasPrefix("ASN:"), helperASN)
        XCTAssertNotEqual(helperASN, selfASN)
    }

    private func lsappinfo(_ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/lsappinfo")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 2.1.7: launching a running helper leaves one process and answers its pid.
    func test_2_1_7_launchingARunningHelperStartsNoSecondCopy() async throws {
        let first = try await launch(SampleSuite.helperName)
        let second = try await launch(SampleSuite.helperName)
        XCTAssertEqual(first, second)
        XCTAssertEqual(processes(at: Self.helperApp), [first])
    }

    /// 2.1.8: a helper started directly (not by the host) is not started again.
    func test_2_1_8_directlyStartedHelperIsNotStartedAgain() async throws {
        let direct = try SampleSuiteProcess(app: Self.helperApp, testHome: scratch)
        probes.append(direct)
        XCTAssertNotNil(direct.waitForLine(startingWith: "ready SampleHelper ", timeout: 30))
        let deadline = Date().addingTimeInterval(10)
        while processes(at: Self.helperApp).isEmpty, Date() < deadline { try await Task.sleep(for: .milliseconds(100)) }
        let pid = try await launch(SampleSuite.helperName)
        XCTAssertEqual(pid, direct.pid)
        XCTAssertEqual(processes(at: Self.helperApp), [direct.pid])
    }

    /// 2.1.9: two launches made back to back start one process.
    func test_2_1_9_backToBackLaunchesStartOneProcess() async throws {
        let launcher = try XCTUnwrap(launcher)
        let first = Task { try await launcher.launch(SampleSuite.helperName) }
        let second = Task { try await launcher.launch(SampleSuite.helperName) }
        let pids = try await [first.value, second.value]
        pids.forEach { started.insert($0) }
        XCTAssertEqual(pids[0], pids[1])
        XCTAssertEqual(processes(at: Self.helperApp).count, 1)
    }

    /// 2.1.10, 2.1.11: launched directly with no host running, the helper
    /// opens its suite settings under the scratch home, answers its probe,
    /// and does not start the host.
    func test_2_1_10_helperRunsWithNoHost() throws {
        XCTAssertTrue(processes(at: Self.hostApp).isEmpty, "a host is already running")
        let helper = try SampleSuiteProcess(app: Self.helperApp, testHome: scratch)
        probes.append(helper)
        let ready = try XCTUnwrap(helper.waitForLine(startingWith: "ready SampleHelper ", timeout: 30))
        let area = String(ready.split(separator: " ", maxSplits: 3)[3])
        XCTAssertTrue(area.hasPrefix(scratch.path) || area.hasPrefix(scratch.resolvingSymlinksInPath().path), ready)
        let info = try XCTUnwrap(helper.ask("info", expecting: "info "))
        XCTAssertTrue(info.contains("member SampleHelper com.agenticdevelopmentstudio.samplesuite.samplehelper"), info)
        XCTAssertTrue(processes(at: Self.hostApp).isEmpty, "the helper started the host")
    }

    /// 2.1.11: a helper launched directly does not start the host.
    func test_2_1_11_directHelperDoesNotStartTheHost() throws {
        XCTAssertTrue(processes(at: Self.hostApp).isEmpty, "a host is already running")
        let helper = try SampleSuiteProcess(app: Self.helperApp, testHome: scratch)
        probes.append(helper)
        XCTAssertNotNil(helper.waitForLine(startingWith: "ready SampleHelper ", timeout: 30))
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(processes(at: Self.hostApp).isEmpty, "the helper started the host")
    }

    // MARK: - 2.2

    /// 2.2.1, 2.2.2, 2.2.10: quitting one of the two running helpers ends it
    /// and leaves the other running.
    func test_2_2_1_quitOneHelperLeavesTheOther() async throws {
        let one = try await launch(SampleSuite.helperName)
        let two = try await launch(SampleSuite.secondHelperName)
        let result = await launcher.quit(SampleSuite.helperName)
        XCTAssertEqual(result.pids, [one])
        XCTAssertTrue(result.didQuit)
        XCTAssertFalse(isRunning(one))
        XCTAssertTrue(isRunning(two))
    }

    /// 2.2.4: quitting a helper that is not running ends nothing.
    func test_2_2_4_quitNotRunningIsANoOp() async throws {
        let two = try await launch(SampleSuite.secondHelperName)
        let result = await launcher.quit(SampleSuite.helperName)
        XCTAssertFalse(result.wasRunning)
        XCTAssertTrue(isRunning(two))
    }

    /// 2.2.5: quitting the helpers together ends every running helper.
    func test_2_2_5_quitAllEndsEveryHelper() async throws {
        let one = try await launch(SampleSuite.helperName)
        let two = try await launch(SampleSuite.secondHelperName)
        let results = await launcher.quitAll()
        XCTAssertTrue(results.allSatisfy(\.didQuit))
        XCTAssertFalse(isRunning(one))
        XCTAssertFalse(isRunning(two))
    }

    /// 2.2.6: with only one running, quitting them together ends it and fails on none.
    func test_2_2_6_quitAllWithOneRunning() async throws {
        let two = try await launch(SampleSuite.secondHelperName)
        let results = await launcher.quitAll()
        XCTAssertEqual(results.filter(\.wasRunning).map(\.name), [SampleSuite.secondHelperName])
        XCTAssertTrue(results.allSatisfy(\.didQuit))
        XCTAssertFalse(isRunning(two))
    }

    /// 2.2.3, 2.2.7, 2.2.8: the running host quits its helpers together and
    /// keeps running; then the host, quit, leaves a helper it launched running.
    func test_2_2_8_hostQuitLeavesHelpersRunning() throws {
        let host = try SampleSuiteProcess(app: Self.hostApp, testHome: scratch)
        probes.append(host)
        XCTAssertNotNil(host.waitForLine(startingWith: "ready SampleSuite ", timeout: 30))
        let one = try XCTUnwrap(launchedPid(host.ask("launch SampleHelper", expecting: "launched ", timeout: 30)))
        started.insert(one)
        let quitAll = host.collect("quit-all", until: "end quit-all", timeout: 30)
        XCTAssertTrue(quitAll.contains { $0.hasPrefix("quit SampleHelper pids \(one) still -") }, "\(quitAll)")
        XCTAssertFalse(isRunning(one))
        XCTAssertTrue(host.isRunning, "quitting the helpers quit the host")

        let two = try XCTUnwrap(launchedPid(host.ask("launch SampleHelper", expecting: "launched ", timeout: 30)))
        started.insert(two)
        host.stop()
        XCTAssertFalse(host.isRunning)
        XCTAssertTrue(isRunning(two), "quitting the host quit its helper")
    }

    private func launchedPid(_ line: String?) -> pid_t? {
        line.flatMap { $0.split(separator: " ").last.flatMap { pid_t($0) } }
    }
}
