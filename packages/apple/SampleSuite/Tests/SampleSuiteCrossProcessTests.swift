import AgenticDeveloperHubSDKMacOS
import XCTest

/// Criterion 1.4: a shared setting changed in one running process of the
/// sample suite reaches the other within 2 seconds, with no relaunch. The
/// built host and its embedded helper run side by side under one scratch
/// `APP_TEST_HOME`. One test per case (1.4.1 to 1.4.8), plus 1.6.6 and 1.6.8,
/// which these launches prove.
final class SampleSuiteCrossProcessTests: XCTestCase {

    /// The criterion's bound.
    static let deadline: TimeInterval = 2
    static let themeKey = "theme.active_theme_id"
    static let modeKey = "appearance_mode"

    private var scratch: URL!
    private var host: SampleSuiteProcess!
    private var helper: SampleSuiteProcess!

    /// The built host, beside this test bundle in the products folder.
    static var hostApp: URL {
        Bundle(for: SampleSuiteCrossProcessTests.self).bundleURL
            .deletingLastPathComponent().appendingPathComponent("SampleSuite.app", isDirectory: true)
    }

    /// The helper inside the built host.
    static var helperApp: URL {
        hostApp.appendingPathComponent("Contents/Helpers/SampleHelper.app", isDirectory: true)
    }

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("SampleSuiteTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        host = try SampleSuiteProcess(app: Self.hostApp, testHome: scratch)
        helper = try SampleSuiteProcess(app: Self.helperApp, testHome: scratch)
        XCTAssertNotNil(
            host.waitForLine(startingWith: "ready SampleSuite ", timeout: 30), "the host never became ready")
        XCTAssertNotNil(
            helper.waitForLine(startingWith: "ready SampleHelper ", timeout: 30), "the helper never became ready")
    }

    override func tearDownWithError() throws {
        host?.stop()
        helper?.stop()
        // 1.4.8: no sample process is left running.
        XCTAssertFalse(host?.isRunning ?? false)
        XCTAssertFalse(helper?.isRunning ?? false)
        if let scratch { try? FileManager.default.removeItem(at: scratch) }
    }

    /// Sets `key` to `value` in `writer`, then waits for `observer` to report it.
    private func change(
        _ key: String, to value: String, in writer: SampleSuiteProcess, seenBy observer: SampleSuiteProcess
    ) -> (line: String?, elapsed: TimeInterval) {
        let from = observer.lineCount
        let writerFrom = writer.lineCount
        let start = Date()
        writer.send("set \(key) \(value)")
        let line = observer.waitForLine(startingWith: "observed \(key) \(value)", after: from, timeout: Self.deadline)
        let elapsed = Date().timeIntervalSince(start)
        if line == nil {
            // What each side holds and reported, so a lost change says
            // whether it was never announced, announced and not published,
            // or published and not observed.
            let seen = observer.ask("shared", expecting: "shared ", timeout: 2) ?? "no answer"
            let wrote = writer.ask("shared", expecting: "shared ", timeout: 2) ?? "no answer"
            XCTContext.runActivity(named: "lost change \(key) \(value)") { activity in
                let report = """
                    \(observer.name) holds: \(seen)
                    \(writer.name) holds: \(wrote)
                    \(observer.name) reported:
                    \(observer.transcript(after: from))
                    \(writer.name) reported:
                    \(writer.transcript(after: writerFrom))
                    """
                print(report)
                activity.add(XCTAttachment(string: report))
            }
        }
        return (line, elapsed)
    }

    /// 1.4.1 (a): the active theme id, host to helper, within 2 s.
    func test_1_4_1_activeThemeIDReachesHelperWithin2Seconds() {
        let value = "theme-\(UUID().uuidString)"
        let result = change(Self.themeKey, to: value, in: host, seenBy: helper)
        XCTAssertNotNil(result.line, "the helper did not see the theme id within \(Self.deadline) s")
        XCTAssertLessThanOrEqual(result.elapsed, Self.deadline)
    }

    /// 1.4.2 (b): the appearance mode, host to helper, within 2 s.
    func test_1_4_2_appearanceModeReachesHelperWithin2Seconds() {
        for mode in ["dark", "light"] {
            let result = change(Self.modeKey, to: mode, in: host, seenBy: helper)
            XCTAssertNotNil(result.line, "the helper did not see appearance mode \(mode) within \(Self.deadline) s")
        }
    }

    /// 1.4.3: neither process is relaunched between the change and the observation.
    func test_1_4_3_neitherProcessRelaunched() {
        let pids = (host.pid, helper.pid)
        let result = change(Self.themeKey, to: "theme-\(UUID().uuidString)", in: host, seenBy: helper)
        XCTAssertNotNil(result.line)
        XCTAssertTrue(host.isRunning)
        XCTAssertTrue(helper.isRunning)
        XCTAssertEqual(host.pid, pids.0)
        XCTAssertEqual(helper.pid, pids.1)
    }

    /// 1.4.4: both processes run under the scratch home, never the real group container.
    func test_1_4_4_bothProcessesUseScratchHome() throws {
        for process in [host, helper] {
            let ready = try XCTUnwrap(process?.waitForLine(startingWith: "ready ", timeout: 1))
            let area = String(ready.split(separator: " ", maxSplits: 3)[3])
            XCTAssertTrue(
                URL(fileURLWithPath: area).standardizedFileURL.path.hasPrefix(scratch.standardizedFileURL.path),
                "\(ready) is not under the scratch home \(scratch.path)")
        }
    }

    /// 1.4.5: a change that does not arrive in 2 s fails: the wait ends at
    /// the bound instead of waiting on.
    func test_1_4_5_missingChangeFailsAtTheTwoSecondBound() {
        let start = Date()
        let line = helper.waitForLine(
            startingWith: "observed \(Self.themeKey) never-sent-\(UUID().uuidString)", timeout: Self.deadline)
        let elapsed = Date().timeIntervalSince(start)
        XCTAssertNil(line)
        XCTAssertGreaterThanOrEqual(elapsed, Self.deadline)
        XCTAssertLessThan(elapsed, Self.deadline + 1)
    }

    /// 1.4.6: the change also travels helper to host.
    func test_1_4_6_changeReachesHostFromHelper() {
        let theme = change(Self.themeKey, to: "theme-\(UUID().uuidString)", in: helper, seenBy: host)
        XCTAssertNotNil(theme.line, "the host did not see the helper's theme id within \(Self.deadline) s")
        let mode = change(Self.modeKey, to: "dark", in: helper, seenBy: host)
        XCTAssertNotNil(mode.line, "the host did not see the helper's appearance mode within \(Self.deadline) s")
    }

    /// 1.4.7: the observer reads back the value written, not just a notice.
    func test_1_4_7_observerReadsBackValueWritten() {
        let value = "theme-\(UUID().uuidString)"
        XCTAssertNotNil(change(Self.themeKey, to: value, in: host, seenBy: helper).line)
        let from = helper.lineCount
        helper.send("get \(Self.themeKey)")
        XCTAssertEqual(
            helper.waitForLine(startingWith: "value \(Self.themeKey) ", after: from, timeout: Self.deadline),
            "value \(Self.themeKey) \(value)")
    }

    /// 1.4.8: stopping the two leaves no sample process running.
    func test_1_4_8_noSampleProcessLeftRunning() {
        host.stop()
        helper.stop()
        XCTAssertFalse(host.isRunning)
        XCTAssertFalse(helper.isRunning)
        XCTAssertEqual(kill(host.pid, 0), -1)
        XCTAssertEqual(kill(helper.pid, 0), -1)
    }

    /// 1.6.6: the processes these tests drive are the built sample suite.
    func test_1_6_6_crossProcessTestLaunchesBuiltSampleSuite() {
        XCTAssertEqual(
            host.process.executableURL?.standardizedFileURL,
            Self.hostApp.appendingPathComponent("Contents/MacOS/SampleSuite").standardizedFileURL)
        XCTAssertEqual(
            helper.process.executableURL?.standardizedFileURL,
            Self.helperApp.appendingPathComponent("Contents/MacOS/SampleHelper").standardizedFileURL)
    }

    /// 1.6.8: the built host and its helper launch from the bundle (no dyld
    /// "Library not loaded"): both reached `ready` in `setUp` and still run.
    func test_1_6_8_builtHostAndHelperLaunch() {
        XCTAssertTrue(host.isRunning)
        XCTAssertTrue(helper.isRunning)
    }
}
