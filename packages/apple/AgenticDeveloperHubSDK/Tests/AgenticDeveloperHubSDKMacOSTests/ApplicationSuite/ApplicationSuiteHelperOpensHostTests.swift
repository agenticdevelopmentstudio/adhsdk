import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Phase 8 review, round 2, findings 2 and 4: a helper registers the suite's
/// daemon by opening the host, through the same process control the host
/// opens its helpers with. A host already running from this suite's URL is
/// not opened again (opening it would deliver a reopen, which shows the
/// host's Settings in front of the helper), and a host that is opened gets
/// the helper's scratch home, at this suite's own URL. Everything goes
/// through `FakeProcessControl`: nothing is launched.
@MainActor
final class ApplicationSuiteHelperOpensHostTests: XCTestCase {

    private var bundle: FakeHostBundle!

    override func setUp() async throws {
        try await super.setUp()
        bundle = try FakeHostBundle(helpers: ["ADNotes"])
    }

    override func tearDown() async throws {
        bundle.remove()
        try await super.tearDown()
    }

    private let daemonID = "com.agenticdevelopmentstudio.adkitchen.sampledaemon"

    private func registration(
        _ processes: FakeProcessControl, environment: [String: String] = [:], arguments: [String] = []
    ) -> ApplicationSuiteHelperDaemonRegistration {
        ApplicationSuiteHelperDaemonRegistration(
            readPublished: { nil }, hostBundleURL: bundle.url, processes: processes,
            environment: environment, arguments: arguments)
    }

    /// 8.13 (a): the host already runs from this suite's URL: registering
    /// opens nothing, so no reopen reaches it and no window of it comes forward.
    func test_8_13_k_registerDoesNotReopenRunningHost() async throws {
        let processes = FakeProcessControl()
        processes.addRunning(at: bundle.url)
        let registration = registration(processes)
        try registration.register(identifier: daemonID)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(processes.opened.isEmpty, "a running host was opened again")
    }

    /// 8.13 (b): the host is not running: registering opens it, once, even
    /// when the launch path and a panel action both register before it is up.
    func test_8_13_k_registerOpensStoppedHostOnce() async throws {
        let processes = FakeProcessControl()
        processes.openDelay = .milliseconds(200)
        let registration = registration(processes)
        try registration.register(identifier: daemonID)
        try registration.register(identifier: daemonID)
        let opened = await waitUntil(timeout: 2) { processes.runningProcesses(at: self.bundle.url).count == 1 }
        XCTAssertTrue(opened)
        XCTAssertEqual(processes.opened.count, 1)
        XCTAssertEqual(processes.opened.first?.url.standardizedFileURL, bundle.url.standardizedFileURL)
        try registration.register(identifier: daemonID)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(processes.opened.count, 1, "the host, now running, was opened again")
    }

    /// 8.13 (c): the round-1 reopen handling is kept: the host still shows
    /// Settings for a reopen with no window visible (the user's reopen from
    /// the Finder, Spotlight or the Dock); the helper's register simply never
    /// sends one to a running host.
    func test_8_13_k_hostReopenStillShowsSettings() throws {
        let source = try String(
            contentsOf: ApplicationSuiteDaemonRegistrationTests.featureFile("ApplicationSuiteHostAppDelegate.swift"),
            encoding: .utf8)
        XCTAssertTrue(source.contains("showWindowOnReopen()"))
        let factory = try String(
            contentsOf: ApplicationSuiteDaemonRegistrationTests.featureFile(
                "ApplicationSuiteDaemonControllerFactory.swift"),
            encoding: .utf8)
        XCTAssertFalse(factory.contains("NSWorkspace"), "the factory opens the host by itself again")
        XCTAssertTrue(factory.contains("hostBundleURL: hostURL"))
    }

    /// 8.15 (a): the host is opened with the helper's scratch home and
    /// nothing else of its environment, and with the arguments given.
    func test_8_15_k_openPassesScratchHome() async throws {
        let processes = FakeProcessControl()
        let registration = registration(
            processes, environment: [AppStorageLocation.testHomeVariable: "/scratch/home", "PATH": "/usr/bin"],
            arguments: ["-QuietWindowPresentation", "YES"])
        try registration.register(identifier: daemonID)
        let opened = await waitUntil(timeout: 2) { processes.opened.count == 1 }
        XCTAssertTrue(opened)
        XCTAssertEqual(processes.opened.first?.environment, [AppStorageLocation.testHomeVariable: "/scratch/home"])
        XCTAssertEqual(processes.opened.first?.arguments, ["-QuietWindowPresentation", "YES"])
    }

    /// 8.15 (b): without a scratch home the host gets no environment added.
    func test_8_15_k_openWithoutScratchHomeAddsNoEnvironment() async throws {
        let processes = FakeProcessControl()
        let registration = registration(processes, environment: ["PATH": "/usr/bin"])
        try registration.register(identifier: daemonID)
        let opened = await waitUntil(timeout: 2) { processes.opened.count == 1 }
        XCTAssertTrue(opened)
        XCTAssertEqual(processes.opened.first?.environment, [:])
    }

    /// 8.15 (c): another copy with the host's bundle id running from
    /// elsewhere does not count as this suite's host: its own host is opened,
    /// at its own URL, through the process control whose open makes a new
    /// instance.
    func test_8_15_k_copyElsewhereStillOpensThisSuitesHost() async throws {
        let processes = FakeProcessControl()
        let elsewhere = bundle.root.appendingPathComponent("Elsewhere/Host.app", isDirectory: true)
        processes.addRunning(at: elsewhere)
        let registration = registration(processes)
        try registration.register(identifier: daemonID)
        let opened = await waitUntil(timeout: 2) { processes.opened.count == 1 }
        XCTAssertTrue(opened)
        XCTAssertEqual(processes.opened.first?.url.standardizedFileURL, bundle.url.standardizedFileURL)
        let control = try String(
            contentsOf: ApplicationSuiteDaemonRegistrationTests.featureFile(
                "WorkspaceApplicationSuiteProcessControl.swift"),
            encoding: .utf8)
        XCTAssertTrue(control.contains("configuration.createsNewApplicationInstance = true"))
        XCTAssertTrue(control.contains("configuration.activates = false"))
        XCTAssertTrue(control.contains("configuration.environment = environment"))
    }
}
