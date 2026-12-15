import XCTest

/// Criteria 2.3 to 2.7 in the running sample apps, driven over the probe
/// (`SampleSuiteProbe`): the host's Applications menu and status menu, its
/// switches and icon chooser applied and kept across a relaunch, and the
/// helper's composition. Each app runs under a scratch `APP_TEST_HOME`,
/// held at `.prohibited` (the policy it asks for is what the probe
/// reports), and is quit by pid in `tearDown`.
final class SampleSuiteHostTests: XCTestCase {

    private var scratch: URL!
    private var running: [SampleSuiteProcess] = []

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("SampleSuiteHostTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        for process in running { process.stop() }
        for process in running { XCTAssertFalse(process.isRunning) }
        // Helpers a host launched through Launch Services.
        for name in ["SampleHelper", "SampleHelperTwo"] {
            let exe = SampleSuiteCrossProcessTests.hostApp
                .appendingPathComponent("Contents/Helpers/\(name).app/Contents/MacOS/\(name)").path
            let kill = Process()
            kill.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
            kill.arguments = ["-f", "-x", exe]
            try? kill.run()
            kill.waitUntilExit()
        }
        if let scratch { try? FileManager.default.removeItem(at: scratch) }
    }

    private func start(
        _ app: URL = SampleSuiteCrossProcessTests.hostApp, environment: [String: String] = [:]
    ) throws -> SampleSuiteProcess {
        let process = try SampleSuiteProcess(app: app, testHome: scratch, environment: environment)
        running.append(process)
        XCTAssertNotNil(process.waitForLine(startingWith: "ready ", timeout: 30), "\(process.name) never became ready")
        return process
    }

    private func items(_ lines: [String]) -> [(id: String, title: String)] {
        lines.compactMap { line in
            guard line.hasPrefix("item ") else { return nil }
            let fields = line.dropFirst(5).split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            return (fields[0], fields.count > 1 ? fields[1] : "")
        }
    }

    // MARK: - 2.3

    /// 2.3.1, 2.3.8, 2.3.9, 2.3.12: the running host's main menu holds the
    /// Applications menu with one item per embedded helper and Quit All
    /// Applications, with their identifiers, between the app menu and Window.
    func test_2_3_12_runningHostHasTheApplicationsMenu() throws {
        let host = try start()
        let menu = items(host.collect("main-menu", until: "end main-menu"))
        let ids = menu.map(\.id)
        let applications = try XCTUnwrap(ids.firstIndex(of: "menu.applications"))
        XCTAssertLessThan(try XCTUnwrap(ids.firstIndex(of: "menu.app")), applications)
        XCTAssertLessThan(applications, try XCTUnwrap(ids.firstIndex(of: "menu.window")))
        XCTAssertEqual(Array(ids[(applications + 1)...].prefix(3)), [
            "menu.applications.samplehelper", "menu.applications.samplehelpertwo",
            "menu.applications.quit-all-applications"
        ])
        XCTAssertEqual(menu[applications + 1].title, "SampleHelper")
        XCTAssertTrue(host.collect("main-menu", until: "end main-menu")
            .contains { $0.hasPrefix("item menu.applications.samplehelper|SampleHelper|image") })
    }

    // MARK: - 2.4

    /// 2.4.2 to 2.4.8: the running helper has its member entry, its own
    /// database under the scratch home, the standard main menu with no
    /// Applications menu, the regular policy and no status item.
    func test_2_4_7_runningHelperHasTheSuitePartsAndNoStatusItem() throws {
        let helper = try start(SampleSuiteCrossProcessTests.helperApp)
        let info = try XCTUnwrap(helper.ask("info", expecting: "info "))
        XCTAssertTrue(info.contains("member SampleHelper com.agenticdevelopmentstudio.samplesuite.samplehelper"), info)
        XCTAssertTrue(info.contains("/SampleHelper/SampleHelper.db"), info)
        XCTAssertTrue(info.contains(scratch.lastPathComponent), info)
        XCTAssertTrue(info.contains("policy regular"), info)
        XCTAssertTrue(info.hasSuffix("status-item no"), info)
        let ids = items(helper.collect("main-menu", until: "end main-menu")).map(\.id)
        for id in ["menu.app.about", "menu.app.settings", "menu.app.quit", "menu.edit", "menu.window", "menu.help"] {
            XCTAssertTrue(ids.contains(id), "the helper's main menu lacks \(id)")
        }
        XCTAssertFalse(ids.contains("menu.applications"))
        XCTAssertEqual(helper.collect("general", until: "end general"), [])
    }

    /// 2.4.9: the helper's composition is the toolkit's helper type and little else.
    func test_2_4_9_helperCompositionIsTheHelperType() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for folder in ["Helper", "HelperTwo"] {
            let files = try FileManager.default.contentsOfDirectory(
                atPath: sources.appendingPathComponent(folder).path)
            XCTAssertEqual(files, ["main.swift"], "\(folder) holds more than main.swift")
            let main = try String(contentsOf: sources.appendingPathComponent("\(folder)/main.swift"), encoding: .utf8)
            let code = main.split(separator: "\n").filter { !$0.hasPrefix("//") && !$0.isEmpty }
            XCTAssertTrue(main.contains("ApplicationSuiteHelperAppDelegate("), main)
            XCTAssertTrue(main.contains("SampleSuite.definition"), main)
            XCTAssertLessThanOrEqual(code.count, 6, main)
        }
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: sources.appendingPathComponent("Shared/SampleSuiteAppDelegate.swift").path))
    }

    // MARK: - 2.5

    /// 2.5.1, 2.5.2: the host with the global menu shows one status item
    /// whose menu is in the mockup's order.
    func test_2_5_2_runningHostStatusMenu() throws {
        let host = try start()
        let menu = items(host.collect("status-menu", until: "end status-menu"))
        XCTAssertEqual(menu.map(\.id), [
            "status-item.applications", "status-item.applications.samplehelper",
            "status-item.applications.samplehelpertwo", "status-item.quit-all-applications",
            "status-item.settings", "status-item.quit"
        ])
        XCTAssertEqual(menu.last?.title, "Quit SampleSuite")
    }

    /// 2.5.6, 2.5.7, 2.6.12: the same host without the global menu has no
    /// status item and no switches in General.
    func test_2_5_6_hostWithoutGlobalMenuHasNoStatusItem() throws {
        let host = try start(environment: ["SAMPLE_SUITE_GLOBAL_MENU": "0"])
        XCTAssertEqual(host.collect("status-menu", until: "end status-menu"), ["none"])
        XCTAssertEqual(host.ask("state", expecting: "state "), "state none policy regular status-item no")
        XCTAssertEqual(host.collect("general", until: "end general"), [])
    }

    // MARK: - 2.6

    /// 2.6.2, 2.6.3, 2.6.4, 2.6.9: the switches apply in the running host
    /// with no relaunch (same pid).
    func test_2_6_9_switchesApplyInTheRunningHost() throws {
        let host = try start()
        let pid = host.pid
        XCTAssertEqual(host.ask("state", expecting: "state "),
                       "state dock on menu-bar on icon colour policy regular status-item yes")
        XCTAssertEqual(host.ask("dock off", expecting: "state "),
                       "state dock off menu-bar on icon colour policy accessory status-item yes")
        XCTAssertEqual(host.ask("dock on", expecting: "state "),
                       "state dock on menu-bar on icon colour policy regular status-item yes")
        XCTAssertEqual(host.ask("menu-bar off", expecting: "state "),
                       "state dock on menu-bar off icon colour policy regular status-item no")
        XCTAssertEqual(host.pid, pid)
        XCTAssertTrue(host.isRunning)
    }

    /// 2.6.5, 2.6.6: the rule in the running host.
    func test_2_6_5_ruleInTheRunningHost() throws {
        let host = try start()
        _ = host.ask("menu-bar off", expecting: "state ")
        XCTAssertEqual(host.ask("dock off", expecting: "state "),
                       "state dock off menu-bar on icon colour policy accessory status-item yes")
        XCTAssertEqual(host.ask("menu-bar off", expecting: "state "),
                       "state dock on menu-bar off icon colour policy regular status-item no")
    }

    /// 2.6.10, 2.7.7: the switches and the icon are kept across a relaunch,
    /// the value the rule flipped included.
    func test_2_6_10_stateKeptAcrossARelaunch() throws {
        let first = try start()
        _ = first.ask("menu-bar off", expecting: "state ")
        _ = first.ask("dock off", expecting: "state ")
        _ = first.ask("icon single-colour", expecting: "state ")
        first.stop()
        let second = try start()
        XCTAssertEqual(second.ask("state", expecting: "state "),
                       "state dock off menu-bar on icon single-colour policy accessory status-item yes")
    }

    // MARK: - 2.7

    /// 2.6.1, 2.6.15, 2.7.1, 2.7.5, 2.7.9, 2.7.10: General's switches and
    /// the icon row in the running host, the border following the choice and
    /// the row dimmed with the menu bar off.
    func test_2_7_5_runningHostGeneralRow() throws {
        let host = try start()
        XCTAssertEqual(host.collect("general", until: "end general"), [
            "row settings.general.show-in-dock|Show in Dock|on",
            "row settings.general.show-in-menu-bar|Show in menu bar|on",
            "row settings.general.menu-bar-icon.colour|Colour|border|enabled",
            "row settings.general.menu-bar-icon.single-colour|Single colour|no-border|enabled"
        ])
        _ = host.ask("icon single-colour", expecting: "state ")
        _ = host.ask("menu-bar off", expecting: "state ")
        XCTAssertEqual(host.collect("general", until: "end general"), [
            "row settings.general.show-in-dock|Show in Dock|on",
            "row settings.general.show-in-menu-bar|Show in menu bar|off",
            "row settings.general.menu-bar-icon.colour|Colour|no-border|disabled",
            "row settings.general.menu-bar-icon.single-colour|Single colour|border|disabled"
        ])
    }
}
