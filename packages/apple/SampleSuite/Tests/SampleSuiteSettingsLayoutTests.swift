import AppKit
import XCTest

/// Criteria 3.1 and 3.2 in the running sample apps, driven over the probe
/// (`SampleSuiteProbe`): the host and a helper show the same System and
/// Appearance lists from the layout they install, agree on Daemon, title
/// their cards from their own names, and render each panel with its cards.
/// Each app runs under a scratch `APP_TEST_HOME`, never activated, and is
/// quit by pid in `tearDown`.
final class SampleSuiteSettingsLayoutTests: XCTestCase {

    private var scratch: URL!
    private var running: [SampleSuiteProcess] = []

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("SampleSuiteSettingsLayoutTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        for process in running { process.stop() }
        for process in running { XCTAssertFalse(process.isRunning) }
        if let scratch { try? FileManager.default.removeItem(at: scratch) }
    }

    private func start(_ app: URL, daemon: Bool = false) throws -> SampleSuiteProcess {
        let process = try SampleSuiteProcess(
            app: app, testHome: scratch, environment: daemon ? ["SAMPLE_SUITE_DAEMON": "1"] : [:])
        running.append(process)
        XCTAssertNotNil(process.waitForLine(startingWith: "ready ", timeout: 30), "\(process.name) never became ready")
        return process
    }

    /// The sidebar the app shows: heading → titles, in order.
    private func sidebar(_ process: SampleSuiteProcess) -> [(heading: String, titles: [String])] {
        process.collect("sidebar", until: "end sidebar").compactMap { line in
            guard line.hasPrefix("heading ") else { return nil }
            let fields = line.dropFirst("heading ".count).split(separator: "|", maxSplits: 1).map(String.init)
            return (fields[0], fields.count > 1 ? fields[1].split(separator: ",").map(String.init) : [])
        }
    }

    private func titles(_ heading: String, _ rows: [(heading: String, titles: [String])]) -> [String] {
        rows.first { $0.heading == heading }?.titles ?? []
    }

    /// The cards of the panel `<heading>/<title>`: card title → its texts.
    private func cards(_ process: SampleSuiteProcess, _ path: String) -> [(title: String, texts: [String])] {
        process.collect("cards \(path)", until: "end cards").compactMap { line in
            guard line.hasPrefix("card ") else { return nil }
            let fields = line.dropFirst("card ".count).split(separator: "|", maxSplits: 1).map(String.init)
            return (fields[0], fields.count > 1 ? fields[1].components(separatedBy: ";") : [])
        }
    }

    private var helperApp: URL { SampleSuiteCrossProcessTests.helperApp }
    private var hostApp: URL { SampleSuiteCrossProcessTests.hostApp }

    /// 3.1.10: the running host and helper show identical System and
    /// Appearance lists, read from the windows they built.
    func test_3_1_10_runningHostAndHelperSameLists() throws {
        let host = sidebar(try start(hostApp))
        let helper = sidebar(try start(helperApp))
        for heading in ["System", "Appearance"] {
            XCTAssertFalse(titles(heading, host).isEmpty, heading)
            XCTAssertEqual(titles(heading, host), titles(heading, helper), heading)
        }
        XCTAssertEqual(Array(host.map(\.heading).prefix(2)), ["System", "Appearance"])
    }

    /// 3.1.11: both show Daemon when the suite declares one, neither when not.
    func test_3_1_11_runningHostAndHelperAgreeOnDaemon() throws {
        for daemon in [true, false] {
            let host = sidebar(try start(hostApp, daemon: daemon))
            let helper = sidebar(try start(helperApp, daemon: daemon))
            XCTAssertEqual(titles("System", host).contains("Daemon"), daemon)
            XCTAssertEqual(titles("System", helper).contains("Daemon"), daemon)
            for process in running { process.stop() }
            running.removeAll()
        }
    }

    /// 3.2.16: each running app's card is titled with its own name.
    func test_3_2_16_runningAppsTitleTheirOwnCards() throws {
        for (app, name) in [(hostApp, "SampleSuite"), (helperApp, "SampleHelper")] {
            let general = cards(try start(app), "System/General")
            XCTAssertEqual(general.map(\.title), [name])
        }
    }

    /// 3.2.19: the helper's panels, rendered off screen (the probe's
    /// `panel-png`, which needs no window server capture), each a non-empty
    /// image, and each panel showing its cards.
    func test_3_2_19_helperPanelsRenderWithTheirCards() throws {
        let helper = try start(helperApp)
        let panels = ["System/General", "System/Accounts", "System/AI Providers", "System/Keyboard Shortcuts",
                      "System/Permissions", "System/Secrets", "Appearance/General", "Appearance/Spacing",
                      "Appearance/Themes"]
        for path in panels {
            XCTAssertFalse(cards(helper, path).isEmpty, "\(path) shows no card")
            // The probe takes the file as the line's last word, so its name
            // holds no space (`System/AI Providers` → `System_AI_Providers.png`).
            let name = path.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: " ", with: "_")
            let file = scratch.appendingPathComponent(name + ".png")
            let from = helper.lineCount
            let reply = helper.ask("panel-png \(path) \(file.path)", expecting: "png ", timeout: 20)
            XCTAssertNotNil(reply, "\(path) did not render; the helper reported:\n\(helper.transcript(after: from))")
            let image = try XCTUnwrap(NSImage(contentsOf: file), path)
            XCTAssertGreaterThan(image.size.width, 100, path)
            XCTAssertGreaterThan(image.size.height, 100, path)
        }
    }
}
