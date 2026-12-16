import AgenticDeveloperHubSDKMacOS
import AgenticDeveloperHubSDKUI
import AppKit
import XCTest

/// Criterion 2.3: the host's Applications menu lists the helpers installed
/// in its bundle, launches them, and quits them all. The menu is built as
/// the standard main menu builds it (`StandardMainMenu.make`), never
/// installed into the test process.
@MainActor
final class ApplicationSuiteApplicationsMenuTests: XCTestCase {

    private var bundle: FakeHostBundle!
    private var processes: FakeProcessControl!
    private var failures: RecordingLaunchFailurePresenter!

    override func setUp() async throws {
        try await super.setUp()
        processes = FakeProcessControl()
        failures = RecordingLaunchFailurePresenter()
    }

    override func tearDown() async throws {
        bundle?.remove()
        try await super.tearDown()
    }

    /// The Applications menu of a host whose bundle holds `installed`, for a
    /// suite naming `named`.
    private func make(
        named: [String] = ["ADCode", "ADWeb", "ADEmail"], installed: [String],
        displayNames: [String: String] = [:], extraApps: [String] = []
    ) throws -> (menu: ApplicationSuiteApplicationsMenu, bar: NSMenu) {
        bundle?.remove()
        bundle = try FakeHostBundle(helpers: installed, displayNames: displayNames, extraApps: extraApps)
        let launcher = ApplicationSuiteHelperLauncher(
            catalog: ApplicationSuiteHelperCatalog(
                definition: ApplicationSuiteFixture.definition(helpers: named), hostBundleURL: bundle.url),
            processes: processes, environment: [:], arguments: [], quitTimeout: 0.3)
        let menu = ApplicationSuiteApplicationsMenu(launcher: launcher, failurePresenter: failures)
        let bar = StandardMainMenu.make(.init(appName: "Host", sections: [menu.mainMenuSection]))
        return (menu, bar)
    }

    private func applications(in bar: NSMenu) throws -> NSMenu {
        try XCTUnwrap(bar.items.first { $0.title == "Applications" }?.submenu)
    }

    private func titles(_ menu: NSMenu) -> [String] {
        menu.items.map { $0.isSeparatorItem ? "—" : $0.title }
    }

    /// 2.3.1: an Applications menu after the app menu and before Window,
    /// one item per installed helper the definition names.
    func test_2_3_1_applicationsMenuBetweenAppMenuAndWindow() throws {
        let (_, bar) = try make(installed: ["ADCode", "ADWeb", "ADEmail"])
        let tops = bar.items.map(\.title)
        let applications = try XCTUnwrap(tops.firstIndex(of: "Applications"))
        let window = try XCTUnwrap(tops.firstIndex(of: "Window"))
        XCTAssertGreaterThan(applications, 0)
        XCTAssertLessThan(applications, window)
        XCTAssertEqual(
            titles(try self.applications(in: bar)),
            ["ADCode", "ADWeb", "ADEmail", "—", "Quit All Applications"])
    }

    /// 2.3.2: the title is the display name (falling back to the bundle
    /// name) and the image the helper's icon at 16 points.
    func test_2_3_2_itemTitleIsDisplayNameAndImageIsIcon() throws {
        let (_, bar) = try make(installed: ["ADCode", "ADWeb"], displayNames: ["ADCode": "AD Code"])
        let menu = try applications(in: bar)
        XCTAssertEqual(menu.items[0].title, "AD Code")
        XCTAssertEqual(menu.items[1].title, "ADWeb")
        for item in menu.items.prefix(2) {
            let image = try XCTUnwrap(item.image)
            XCTAssertEqual(image.size, NSSize(width: 16, height: 16))
        }
    }

    /// 2.3.3: items in the definition's order, whatever the folder's order.
    func test_2_3_3_itemsInDefinitionOrder() throws {
        let (_, bar) = try make(named: ["ADWeb", "ADCode", "ADEmail"], installed: ["ADEmail", "ADCode", "ADWeb"])
        XCTAssertEqual(titles(try applications(in: bar)).prefix(3), ["ADWeb", "ADCode", "ADEmail"])
    }

    /// 2.3.4: choosing an item launches that helper by its URL; choosing it
    /// again with the helper running starts no second copy.
    func test_2_3_4_choosingAnItemLaunchesThatHelperOnce() async throws {
        let (menu, bar) = try make(installed: ["ADCode", "ADWeb"])
        let item = try applications(in: bar).items[1]
        menu.launchHelper(item)
        await menu.lastAction?.value
        menu.launchHelper(item)
        await menu.lastAction?.value
        XCTAssertEqual(processes.opened.map { FakeProcessControl.key($0.url) },
                       [FakeProcessControl.key(bundle.helperURL("ADWeb"))])
        XCTAssertEqual(processes.runningProcesses(at: bundle.helperURL("ADWeb")).count, 1)
    }

    /// 2.3.5: a helper the bundle lacks has no item; the others are listed.
    func test_2_3_5_missingHelperIsNotListed() throws {
        let (_, bar) = try make(installed: ["ADCode", "ADEmail"])
        XCTAssertEqual(titles(try applications(in: bar)), ["ADCode", "ADEmail", "—", "Quit All Applications"])
    }

    /// 2.3.6: with no helper installed the menu holds only Quit All
    /// Applications, disabled.
    func test_2_3_6_emptyHelpersFolderShowsOnlyQuitAll() throws {
        let (menu, bar) = try make(installed: [])
        let applications = try applications(in: bar)
        XCTAssertEqual(titles(applications), ["Quit All Applications"])
        XCTAssertFalse(menu.validateMenuItem(applications.items[0]))
    }

    /// 2.3.7: an `.app` the definition does not name is not listed.
    func test_2_3_7_unnamedAppIsNotListed() throws {
        let (_, bar) = try make(installed: ["ADCode"], extraApps: ["Stray"])
        XCTAssertEqual(titles(try applications(in: bar)), ["ADCode", "—", "Quit All Applications"])
    }

    /// 2.3.8: each item's identifier is `menu.applications.<slug>`.
    func test_2_3_8_itemIdentifiersAreApplicationsSlugs() throws {
        let (_, bar) = try make(installed: ["ADCode", "ADWeb", "ADEmail"])
        XCTAssertEqual(
            try applications(in: bar).items.prefix(3).map { $0.accessibilityIdentifier() },
            ["menu.applications.adcode", "menu.applications.adweb", "menu.applications.ademail"])
        XCTAssertEqual(ApplicationSuiteMember.slug("SampleHelper"), "samplehelper")
        XCTAssertEqual(ApplicationSuiteMember.slug("Agentic Developer Kitchen"), "agentic-developer-kitchen")
    }

    /// 2.3.9: Quit All Applications follows the items after a separator,
    /// with its identifier.
    func test_2_3_9_quitAllItemAfterSeparator() throws {
        let (_, bar) = try make(installed: ["ADCode"])
        let items = try applications(in: bar).items
        XCTAssertTrue(items[1].isSeparatorItem)
        XCTAssertEqual(items[2].title, "Quit All Applications")
        XCTAssertEqual(items[2].accessibilityIdentifier(), "menu.applications.quit-all-applications")
    }

    /// 2.3.10: Quit All Applications quits every running helper and not the host.
    func test_2_3_10_quitAllQuitsHelpersNotHost() async throws {
        let (menu, _) = try make(installed: ["ADCode", "ADWeb"])
        let host = processes.addRunning(at: bundle.url)
        let code = processes.addRunning(at: bundle.helperURL("ADCode"))
        let web = processes.addRunning(at: bundle.helperURL("ADWeb"))
        menu.quitAllHelpers(nil)
        await menu.lastAction?.value
        XCTAssertFalse(processes.isRunning(code))
        XCTAssertFalse(processes.isRunning(web))
        XCTAssertTrue(processes.isRunning(host))
    }

    /// 2.3.11: with no helper running Quit All Applications is disabled, and
    /// choosing it anyway ends nothing and raises nothing.
    func test_2_3_11_quitAllWithNoneRunningIsDisabledAndHarmless() async throws {
        let (menu, bar) = try make(installed: ["ADCode"])
        let quitAll = try applications(in: bar).items[2]
        XCTAssertFalse(menu.validateMenuItem(quitAll))
        menu.quitAllHelpers(nil)
        await menu.lastAction?.value
        XCTAssertTrue(processes.terminated.isEmpty)
        processes.addRunning(at: bundle.helperURL("ADCode"))
        XCTAssertTrue(menu.validateMenuItem(quitAll))
    }

    // MARK: - 8.11

    /// 8.11: a helper whose launch fails (its bundle gone after the menu was
    /// built) is shown to the user once, naming the helper and the reason,
    /// through the injected presenter; no real alert, no beep.
    func test_8_11_k_aFailedLaunchFromAMenuIsShownToTheUserOnce() async throws {
        let (menu, bar) = try make(installed: ["ADCode", "ADWeb"], displayNames: ["ADWeb": "AD Web"])
        let item = try applications(in: bar).items[1]
        try FileManager.default.removeItem(at: bundle.helperURL("ADWeb"))

        menu.launchHelper(item)
        await menu.lastAction?.value

        XCTAssertEqual(failures.presented.count, 1)
        XCTAssertEqual(failures.presented.first?.helperName, "AD Web")
        XCTAssertEqual(
            failures.presented.first?.error as? ApplicationSuiteLaunchError,
            .helperNotInBundle(name: "ADWeb", path: bundle.helperURL("ADWeb").path))
        XCTAssertTrue(processes.opened.isEmpty)
    }

    /// 8.11: the status menu's helper items go through the same path, so a
    /// failed launch from there is shown too.
    func test_8_11_k_aFailedLaunchFromTheStatusMenuIsShownToo() async throws {
        let (menu, _) = try make(installed: ["ADCode"])
        let item = try XCTUnwrap(menu.helperItems(identifierPrefix: "menu.status").first)
        try FileManager.default.removeItem(at: bundle.helperURL("ADCode"))

        menu.launchHelper(item)
        await menu.lastAction?.value

        XCTAssertEqual(failures.presented.map(\.helperName), ["ADCode"])
    }

    /// 8.11: a launch that succeeds shows nothing.
    func test_8_11_k_aSuccessfulLaunchShowsNothing() async throws {
        let (menu, bar) = try make(installed: ["ADCode"])
        menu.launchHelper(try applications(in: bar).items[0])
        await menu.lastAction?.value
        XCTAssertTrue(failures.presented.isEmpty)
        XCTAssertEqual(processes.opened.count, 1)
    }

    /// 8.11: a launch refused because an update is being installed is only
    /// logged: the host is about to quit for the install.
    func test_8_11_k_aLaunchRefusedForAnUpdateIsNotShown() async throws {
        let (menu, bar) = try make(installed: ["ADCode"])
        await menu.launcher.refuseLaunchesForUpdateInstall()

        menu.launchHelper(try applications(in: bar).items[0])
        await menu.lastAction?.value

        XCTAssertTrue(failures.presented.isEmpty)
        XCTAssertTrue(processes.opened.isEmpty)
    }
}
