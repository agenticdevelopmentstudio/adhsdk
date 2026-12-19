import AgenticDeveloperHubSDKCore
import Foundation
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Criterion 13.4: a helper the host launches gets only the environment the
/// launcher documents: the user session's standard environment and the
/// host's `APP_TEST_HOME`, never another variable of the host's.
@MainActor
final class ApplicationSuiteLaunchEnvironmentTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    /// 13.4 (a, b): the launch environment is the host's `APP_TEST_HOME`
    /// alone; a variable the launcher does not pass is left out, and a host
    /// with no scratch home passes nothing.
    func test_13_4_launchEnvironmentIsTheTestHomeAlone() {
        let host = ["APP_TEST_HOME": scratch.testHome.path, "SAMPLE_SUITE_PROBE": "1", "PATH": "/usr/bin"]
        XCTAssertEqual(ApplicationSuiteHelperLauncher.launchEnvironment(from: host),
                       ["APP_TEST_HOME": scratch.testHome.path])
        XCTAssertEqual(ApplicationSuiteHelperLauncher.launchEnvironment(from: ["SAMPLE_SUITE_PROBE": "1"]), [:])
        XCTAssertEqual(ApplicationSuiteHelperLauncher.launchEnvironment(from: ["APP_TEST_HOME": ""]), [:])
    }

    /// 13.4 (a, b): `open` runs with an empty environment and is handed
    /// exactly the launch environment, as `--env`, so Launch Services merges
    /// nothing of the host's over the session's.
    func test_13_4_openRunsWithNothingButTheLaunchEnvironment() {
        let url = URL(fileURLWithPath: "/Applications/Suite.app/Contents/Helpers/Helper.app")
        let open = WorkspaceApplicationSuiteProcessControl.openInvocation(
            url: url, environment: ["APP_TEST_HOME": "/tmp/scratch"], arguments: ["-QuietWindowPresentation", "YES"])
        XCTAssertEqual(open.executable.path, "/usr/bin/open")
        XCTAssertEqual(open.environment, [:])
        XCTAssertEqual(open.arguments, [
            "-g", "-n", "--env", "APP_TEST_HOME=/tmp/scratch", url.path, "--args", "-QuietWindowPresentation", "YES"
        ])
        let bare = WorkspaceApplicationSuiteProcessControl.openInvocation(url: url, environment: [:], arguments: [])
        XCTAssertEqual(bare.arguments, ["-g", "-n", url.path])
    }

    /// 13.4 (a, b): the real launch. This test process holds
    /// `SAMPLE_SUITE_PROBE=1`; an app opened the launcher's way records its
    /// environment, which lacks it and has `APP_TEST_HOME`. The app is a
    /// background-only script that writes its environment and ends.
    func test_13_4_anOpenedAppGetsOnlyTheLaunchEnvironment() async throws {
        setenv("SAMPLE_SUITE_PROBE", "1", 1)
        defer { unsetenv("SAMPLE_SUITE_PROBE") }
        let report = scratch.root.appendingPathComponent("environment.txt")
        let app = try makeRecordingApp(writingTo: report)
        let environment = ApplicationSuiteHelperLauncher.launchEnvironment(
            from: ProcessInfo.processInfo.environment.merging(
                ["APP_TEST_HOME": scratch.testHome.path]) { $1 })
        XCTAssertEqual(environment, ["APP_TEST_HOME": scratch.testHome.path])
        try await WorkspaceApplicationSuiteProcessControl.run(
            WorkspaceApplicationSuiteProcessControl.openInvocation(url: app, environment: environment, arguments: []))
        let deadline = Date().addingTimeInterval(10)
        while !FileManager.default.fileExists(atPath: report.path), Date() < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        try await Task.sleep(for: .milliseconds(300))
        let recorded = try String(contentsOf: report, encoding: .utf8)
        let names = Set(recorded.split(separator: "\n").compactMap { $0.split(separator: "=").first.map(String.init) })
        XCTAssertFalse(names.contains("SAMPLE_SUITE_PROBE"), recorded)
        XCTAssertTrue(recorded.contains("APP_TEST_HOME=\(scratch.testHome.path)\n"), recorded)
        XCTAssertTrue(names.contains("HOME"), recorded)
    }

    /// 13.4 (c): the launcher's documentation lists exactly what it passes.
    func test_13_4_theLauncherDocumentsWhatItPasses() throws {
        let launcher = try String(
            contentsOf: ApplicationSuiteDaemonRegistrationTests.featureFile("ApplicationSuiteHelperLauncher.swift"),
            encoding: .utf8)
        let prose = launcher.split(whereSeparator: \.isWhitespace).filter { $0 != "///" }.joined(separator: " ")
        for needle in ["A helper's environment is the user session's standard environment",
                       "and the host's `APP_TEST_HOME`, when it has one",
                       "Nothing else of the host's environment is passed"] {
            XCTAssertTrue(prose.contains(needle), needle)
        }
    }

    /// A background-only app whose executable is a script that writes its
    /// environment to `report` and ends.
    private func makeRecordingApp(writingTo report: URL) throws -> URL {
        let app = scratch.root.appendingPathComponent("EnvironmentRecorder.app", isDirectory: true)
        let macOS = app.appendingPathComponent("Contents/MacOS", isDirectory: true)
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleExecutable": "EnvironmentRecorder",
            "CFBundleIdentifier": "com.agenticdevelopmentstudio.tests.environmentrecorder",
            "CFBundlePackageType": "APPL",
            "LSBackgroundOnly": true,
            "LSUIElement": true
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: app.appendingPathComponent("Contents/Info.plist"))
        let script = macOS.appendingPathComponent("EnvironmentRecorder")
        try "#!/bin/sh\nenv > \"\(report.path).tmp\" && mv \"\(report.path).tmp\" \"\(report.path)\"\n"
            .write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        return app
    }
}
