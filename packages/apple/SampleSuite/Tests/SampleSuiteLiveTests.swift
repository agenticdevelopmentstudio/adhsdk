import AppKit
import ApplicationServices
import XCTest

/// The running sample host seen from outside, by pid: its menu bar and
/// menu extras through the accessibility API (AXUIElementCreateApplication,
/// never System Events), its activation policy through NSRunningApplication
/// and `lsappinfo`, and its General panel captured by window id. The host
/// runs under a scratch `APP_TEST_HOME`, quiet, with its activation policy
/// applied (`SAMPLE_SUITE_PROBE_APPLIES_POLICY=1`) but never activated, and
/// every copy is quit by pid in `tearDown`. Needs the runner to hold the
/// accessibility grant, and an unlocked screen for the capture.
final class SampleSuiteLiveTests: XCTestCase {

    private var scratch: URL!
    private var running: [SampleSuiteProcess] = []

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("SampleSuiteLiveTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        for process in running { process.stop() }
        for process in running { XCTAssertFalse(process.isRunning, "pid \(process.pid) is still running") }
        if let scratch { try? FileManager.default.removeItem(at: scratch) }
    }

    private func startHost(environment: [String: String] = [:]) throws -> SampleSuiteProcess {
        var environment = environment
        environment["SAMPLE_SUITE_PROBE_APPLIES_POLICY"] = "1"
        let host = try SampleSuiteProcess(
            app: SampleSuiteCrossProcessTests.hostApp, testHome: scratch, environment: environment)
        running.append(host)
        XCTAssertNotNil(host.waitForLine(startingWith: "ready ", timeout: 30), "the host never became ready")
        return host
    }

    // MARK: - Accessibility by pid

    private func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var value: AnyObject?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private func children(_ element: AXUIElement) -> [AXUIElement] {
        (attribute(element, kAXChildrenAttribute) as? [AXUIElement]) ?? []
    }

    private func identifier(_ element: AXUIElement) -> String {
        (attribute(element, kAXIdentifierAttribute) as? String) ?? ""
    }

    /// The identifiers of the menu items under the menu bar item `menuID`.
    private func menuItemIDs(pid: pid_t, menuID: String) throws -> [String] {
        try XCTSkipUnless(AXIsProcessTrusted(), "the test runner has no accessibility grant")
        let app = AXUIElementCreateApplication(pid)
        let barValue = try XCTUnwrap(attribute(app, kAXMenuBarAttribute), "no menu bar for pid \(pid)")
        let bar = barValue as! AXUIElement // swiftlint:disable:this force_cast
        let top = try XCTUnwrap(children(bar).first { identifier($0) == menuID }, "no \(menuID) in the menu bar")
        return children(top).flatMap(children).map(identifier).filter { !$0.isEmpty }
    }

    /// The identifiers of the app's menu extras (its status items).
    private func statusItemIDs(pid: pid_t) -> [String] {
        let app = AXUIElementCreateApplication(pid)
        guard let extras = attribute(app, "AXExtrasMenuBar") else { return [] }
        return children(extras as! AXUIElement).map(identifier) // swiftlint:disable:this force_cast
    }

    /// The app's menu extras once they read `wanted`, or as they read after
    /// 5 s. The menu bar lists a status item a moment after the app made it
    /// (the item is made before the probe reports ready; the system menu bar
    /// shows it asynchronously), and drops one a moment after it is removed,
    /// so one read straight after a change can still show the state before.
    private func waitForStatusItems(_ pid: pid_t, _ wanted: [String]) -> [String] {
        let start = Date()
        var ids = statusItemIDs(pid: pid)
        while ids != wanted, Date().timeIntervalSince(start) < 5 {
            Thread.sleep(forTimeInterval: 0.1)
            ids = statusItemIDs(pid: pid)
        }
        print("status items of pid \(pid) read \(ids) after \(Date().timeIntervalSince(start)) s")
        return ids
    }

    // MARK: - 2.3.12

    /// 2.3.12: the running host's Applications menu, read by pid through AX.
    func test_2_3_12_axListsTheApplicationsMenu() throws {
        let host = try startHost()
        let ids = try menuItemIDs(pid: host.pid, menuID: "menu.applications")
        XCTAssertEqual(ids, [
            "menu.applications.samplehelper", "menu.applications.samplehelpertwo",
            "menu.applications.quit-all-applications"
        ])
    }

    // MARK: - 2.6.14

    private func policy(_ pid: pid_t) -> NSApplication.ActivationPolicy? {
        NSRunningApplication(processIdentifier: pid)?.activationPolicy
    }

    private func waitForPolicy(_ pid: pid_t, _ wanted: NSApplication.ActivationPolicy) -> Bool {
        let deadline = Date().addingTimeInterval(10)
        while policy(pid) != wanted, Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        return policy(pid) == wanted
    }

    private func applicationType(_ pid: pid_t) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/lsappinfo")
        process.arguments = ["info", "-only", "ApplicationType", String(pid)]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    }

    /// 2.6.14: Dock off is an accessory app with its status item; menu bar
    /// off removes the status item and keeps the Dock icon; a relaunch keeps
    /// the state; the app is never made active.
    func test_2_6_14_switchesSeenFromOutsideTheRunningHost() throws {
        try XCTSkipUnless(AXIsProcessTrusted(), "the test runner has no accessibility grant")
        let host = try startHost()
        XCTAssertTrue(waitForPolicy(host.pid, .regular))
        XCTAssertEqual(waitForStatusItems(host.pid, ["status-item"]), ["status-item"])

        _ = host.ask("dock off", expecting: "state ")
        XCTAssertTrue(waitForPolicy(host.pid, .accessory))
        XCTAssertTrue(try applicationType(host.pid).contains("type=\"UIElement\""))
        XCTAssertEqual(waitForStatusItems(host.pid, ["status-item"]), ["status-item"])

        _ = host.ask("dock on", expecting: "state ")
        _ = host.ask("menu-bar off", expecting: "state ")
        XCTAssertTrue(waitForPolicy(host.pid, .regular))
        XCTAssertTrue(try applicationType(host.pid).contains("type=\"Foreground\""))
        XCTAssertEqual(waitForStatusItems(host.pid, []), [])
        XCTAssertEqual(NSRunningApplication(processIdentifier: host.pid)?.isActive, false)
        host.stop()

        let again = try startHost()
        XCTAssertEqual(again.ask("state", expecting: "state "),
                       "state dock on menu-bar off icon colour policy regular status-item no")
        XCTAssertTrue(waitForPolicy(again.pid, .regular))
        XCTAssertEqual(waitForStatusItems(again.pid, []), [])
    }

    // MARK: - 2.7.11, 2.7.12

    /// 2.7.11: a host without the global menu has no chooser in General.
    func test_2_7_11_hostWithoutGlobalMenuShowsNoChooser() throws {
        let host = try startHost(environment: ["SAMPLE_SUITE_GLOBAL_MENU": "0"])
        let rows = host.collect("general", until: "end general")
        XCTAssertFalse(rows.contains { $0.contains("menu-bar-icon") }, "\(rows)")
        XCTAssertEqual(host.collect("chooser-pixels", until: "end chooser-pixels"), [])
    }

    /// 2.7.12: the General panel, shown quietly and captured by window id,
    /// holds the icon row, and the border is drawn on the chosen button only.
    func test_2_7_12_capturedGeneralPanelShowsTheBorder() throws {
        let host = try startHost()
        let shown = try XCTUnwrap(host.ask("show-settings", expecting: "shown "))
        let windowID = try XCTUnwrap(Int(shown.split(separator: " ")[1]))
        XCTAssertGreaterThan(windowID, 0)
        let capture = scratch.appendingPathComponent("general.png")
        let screencapture = Process()
        screencapture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        screencapture.arguments = ["-x", "-o", "-l", String(windowID), capture.path]
        try screencapture.run()
        screencapture.waitUntilExit()
        let image = try XCTUnwrap(NSImage(contentsOf: capture), "no capture of window \(windowID)")
        XCTAssertGreaterThan(image.size.width, 0)

        XCTAssertEqual(pixelCounts(host).map { $0 > 0 }, [true, false])
        _ = host.ask("icon single-colour", expecting: "state ")
        XCTAssertEqual(pixelCounts(host).map { $0 > 0 }, [false, true])
    }

    private func pixelCounts(_ host: SampleSuiteProcess) -> [Int] {
        host.collect("chooser-pixels", until: "end chooser-pixels").compactMap { line in
            line.split(separator: " ").last.flatMap { Int($0) }
        }
    }
}
