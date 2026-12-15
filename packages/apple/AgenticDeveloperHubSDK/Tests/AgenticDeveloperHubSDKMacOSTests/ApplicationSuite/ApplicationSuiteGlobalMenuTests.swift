import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Criteria 2.5, 2.6 and 2.7 over fakes: the global menu's status item and
/// menu, the switches applied live and kept, and the icon chooser. The
/// status bar and the activation policy are fakes: no test puts an item in
/// the real menu bar or changes the test process's policy.
@MainActor
final class ApplicationSuiteGlobalMenuTests: XCTestCase {

    private var bundle: FakeHostBundle!
    private var processes: FakeProcessControl!
    private var statusItems: FakeStatusItemHost!
    private var store: InMemoryHostPresentationStore!

    override func setUp() async throws {
        try await super.setUp()
        bundle = try FakeHostBundle(helpers: ["ADCode", "ADWeb"])
        processes = FakeProcessControl()
        statusItems = FakeStatusItemHost()
        store = InMemoryHostPresentationStore()
    }

    override func tearDown() async throws {
        bundle.remove()
        try await super.tearDown()
    }

    /// A host built from the host type over the fakes, its presentation
    /// started (held at `.prohibited`, so the policy is only recorded).
    private func host(
        globalMenu: ApplicationSuiteGlobalMenu? = GlobalMenuFixture.menu(),
        helpers: [String] = ["ADCode", "ADWeb", "ADGit"]
    ) -> ApplicationSuiteHostAppDelegate {
        let host = ApplicationSuiteHostAppDelegate(
            definition: ApplicationSuiteFixture.definition(helpers: helpers), globalMenu: globalMenu,
            hostBundleURL: bundle.url, environment: [:], processes: processes,
            statusItemHost: statusItems, presentationStore: store)
        host.holdsActivationProhibited = true
        host.startPresentation()
        return host
    }

    private func titles(_ menu: NSMenu) -> [String] {
        menu.items.map { $0.isSeparatorItem ? "—" : $0.title }
    }

    // MARK: - 2.5

    /// 2.5.1: a host declaring the global menu makes exactly one status item.
    func test_2_5_1_declaredHostShowsOneStatusItem() {
        _ = host()
        XCTAssertEqual(statusItems.createCount, 1)
        XCTAssertTrue(statusItems.isShown)
    }

    /// 2.5.2: the status menu's items, in order.
    func test_2_5_2_statusMenuOrder() throws {
        let hostItem = NSMenuItem(title: "Check for Updates…", action: nil, keyEquivalent: "")
        let menu = ApplicationSuiteGlobalMenu(icons: GlobalMenuFixture.menu().icons, hostItems: { [hostItem] })
        _ = host(globalMenu: menu)
        let statusMenu = try XCTUnwrap(statusItems.menu)
        XCTAssertEqual(titles(statusMenu), [
            "Applications", "ADCode", "ADWeb", "—", "Quit All Applications", "—", "Check for Updates…", "—",
            "Settings…", "—", "Quit Agentic Developer Kitchen"
        ])
        XCTAssertTrue(statusMenu.items[0].isSectionHeader)
        XCTAssertNotNil(statusMenu.items[1].image)
        let settings = statusMenu.items[8], quit = statusMenu.items[10]
        XCTAssertEqual(settings.keyEquivalent, ",")
        XCTAssertEqual(quit.keyEquivalent, "q")
        XCTAssertEqual(
            statusMenu.items.map { $0.accessibilityIdentifier() }.filter { !$0.isEmpty },
            ["status-item.applications", "status-item.applications.adcode", "status-item.applications.adweb",
             "status-item.quit-all-applications", "status-item.settings", "status-item.quit"])
    }

    /// 2.5.2: a host with no items of its own has no section for them.
    func test_2_5_2_statusMenuWithoutHostItems() throws {
        _ = host()
        XCTAssertEqual(titles(try XCTUnwrap(statusItems.menu)), [
            "Applications", "ADCode", "ADWeb", "—", "Quit All Applications", "—", "Settings…", "—",
            "Quit Agentic Developer Kitchen"
        ])
    }

    /// 2.5.3: the status menu's helper items and Quit All Applications do
    /// what the Applications menu's do.
    func test_2_5_3_statusMenuItemsLaunchAndQuitHelpers() async throws {
        let host = host()
        let menu = try XCTUnwrap(statusItems.menu)
        let code = menu.items[1]
        XCTAssertTrue(code.target === host.applicationsMenu)
        host.applicationsMenu.launchHelper(code)
        await host.applicationsMenu.lastAction?.value
        XCTAssertEqual(processes.runningProcesses(at: bundle.helperURL("ADCode")).count, 1)
        let quitAll = menu.items[4]
        XCTAssertEqual(quitAll.action, #selector(ApplicationSuiteApplicationsMenu.quitAllHelpers(_:)))
        XCTAssertTrue(quitAll.target === host.applicationsMenu)
        host.applicationsMenu.quitAllHelpers(quitAll)
        await host.applicationsMenu.lastAction?.value
        XCTAssertTrue(processes.runningProcesses(at: bundle.helperURL("ADCode")).isEmpty)
    }

    /// 2.5.4: Settings… opens the host's settings window; Quit quits the host.
    func test_2_5_4_settingsAndQuitItems() throws {
        let host = host()
        let menu = try XCTUnwrap(statusItems.menu)
        let settings = try XCTUnwrap(menu.items.first { $0.title == "Settings…" })
        XCTAssertTrue(settings.target === host)
        XCTAssertEqual(settings.action, #selector(ApplicationSuiteAppDelegate.showSettings(_:)))
        let quit = try XCTUnwrap(menu.items.last)
        XCTAssertEqual(quit.action, #selector(NSApplication.terminate(_:)))
        XCTAssertTrue(quit.target === NSApp)
    }

    /// 2.5.5: a helper the bundle lacks is not in the status menu.
    func test_2_5_5_missingHelperNotInStatusMenu() throws {
        _ = host(helpers: ["ADCode", "ADGit", "ADWeb"])
        XCTAssertFalse(titles(try XCTUnwrap(statusItems.menu)).contains("ADGit"))
    }

    /// 2.5.6: a host that does not declare the global menu makes no status
    /// item, at launch or after.
    func test_2_5_6_undeclaredHostHasNoStatusItem() {
        let host = host(globalMenu: nil)
        XCTAssertNil(host.presentation)
        XCTAssertEqual(statusItems.createCount, 0)
        XCTAssertEqual(host.requestedActivationPolicy, .regular)
        host.startPresentation()
        XCTAssertEqual(statusItems.createCount, 0)
    }

    /// 2.5.7: both hosts come from the one host type.
    func test_2_5_7_bothHostsFromTheHostType() {
        XCTAssertNotNil(host().presentation)
        XCTAssertNil(host(globalMenu: nil).presentation)
    }

    // MARK: - 2.6

    /// 2.6.2: nothing stored: Dock on (regular) and status item shown.
    func test_2_6_2_defaultsShowDockAndStatusItem() {
        let host = host()
        XCTAssertEqual(host.presentation?.state, .default)
        XCTAssertEqual(host.requestedActivationPolicy, .regular)
        XCTAssertTrue(statusItems.isShown)
    }

    /// 2.6.3: Dock off: accessory, status item stays, menu bar switch on.
    func test_2_6_3_dockOffMakesAccessoryAndKeepsStatusItem() throws {
        let host = host()
        let presentation = try XCTUnwrap(host.presentation)
        presentation.setShowsInDock(false)
        XCTAssertEqual(host.requestedActivationPolicy, .accessory)
        XCTAssertTrue(statusItems.isShown)
        XCTAssertTrue(presentation.state.showsInMenuBar)
    }

    /// 2.6.4: menu bar off: status item removed, Dock stays, chooser dims
    /// and keeps its choice.
    func test_2_6_4_menuBarOffRemovesStatusItemAndDimsChooser() throws {
        let host = host()
        let presentation = try XCTUnwrap(host.presentation)
        presentation.chooseIcon(id: "single-colour")
        _ = host.makeGeneralPanel().view
        presentation.setShowsInMenuBar(false)
        XCTAssertFalse(statusItems.isShown)
        XCTAssertEqual(host.requestedActivationPolicy, .regular)
        let group = try XCTUnwrap(host.dockAndMenuBarGroup)
        XCTAssertFalse(group.chooser.isEnabled)
        XCTAssertEqual(group.chooser.chosenID, "single-colour")
    }

    /// 2.6.5: Dock off when it is the only one on: menu bar on, item shown.
    func test_2_6_5_dockOffWhenAloneTurnsMenuBarOn() throws {
        store.showsInMenuBar = false
        let host = host()
        XCTAssertFalse(statusItems.isShown)
        try XCTUnwrap(host.presentation).setShowsInDock(false)
        XCTAssertEqual(
            host.presentation?.state, ApplicationSuiteDockAndMenuBarState(showsInDock: false, showsInMenuBar: true))
        XCTAssertTrue(statusItems.isShown)
        XCTAssertEqual(host.requestedActivationPolicy, .accessory)
    }

    /// 2.6.6: menu bar off when it is the only one on: Dock on, icon shown.
    func test_2_6_6_menuBarOffWhenAloneTurnsDockOn() throws {
        store.showsInDock = false
        let host = host()
        XCTAssertEqual(host.requestedActivationPolicy, .accessory)
        try XCTUnwrap(host.presentation).setShowsInMenuBar(false)
        XCTAssertEqual(host.requestedActivationPolicy, .regular)
        XCTAssertFalse(statusItems.isShown)
    }

    /// 2.6.9: each change applies in the same process at once.
    func test_2_6_9_changesApplyWithNoRelaunch() throws {
        let host = host()
        let presentation = try XCTUnwrap(host.presentation)
        presentation.setShowsInMenuBar(false)
        XCTAssertFalse(statusItems.isShown)
        presentation.setShowsInMenuBar(true)
        XCTAssertTrue(statusItems.isShown)
        XCTAssertEqual(statusItems.createCount, 2)
        presentation.setShowsInDock(false)
        XCTAssertEqual(host.requestedActivationPolicy, .accessory)
        presentation.setShowsInDock(true)
        XCTAssertEqual(host.requestedActivationPolicy, .regular)
    }

    /// 2.6.10: the values are stored and a new launch applies them,
    /// including a value the rule flipped.
    func test_2_6_10_switchesAreKeptAcrossARelaunch() throws {
        store.showsInMenuBar = false
        try XCTUnwrap(host().presentation).setShowsInDock(false)
        XCTAssertEqual(store.showsInDock, false)
        XCTAssertEqual(store.showsInMenuBar, true)
        statusItems = FakeStatusItemHost()
        let relaunched = host()
        XCTAssertEqual(relaunched.requestedActivationPolicy, .accessory)
        XCTAssertTrue(statusItems.isShown)
    }

    /// 2.6.11: both stored off is applied as the menu bar on.
    func test_2_6_11_storedBothOffLaunchesWithMenuBar() {
        store.showsInDock = false
        store.showsInMenuBar = false
        let host = host()
        XCTAssertEqual(
            host.presentation?.state, ApplicationSuiteDockAndMenuBarState(showsInDock: false, showsInMenuBar: true))
        XCTAssertTrue(statusItems.isShown)
    }

    // MARK: - 2.7

    /// 2.7.4: choosing an icon changes the shown image at once.
    func test_2_7_4_choosingAnIconChangesTheStatusItemImage() throws {
        let presentation = try XCTUnwrap(host().presentation)
        presentation.chooseIcon(id: "single-colour")
        XCTAssertEqual(statusItems.createCount, 1)
        XCTAssertEqual(statusItems.currentImage?.isTemplate, true)
        presentation.chooseIcon(id: "colour")
        XCTAssertEqual(statusItems.currentImage?.isTemplate, false)
    }

    /// 2.7.6: nothing stored: the first declared icon.
    func test_2_7_6_firstIconChosenByDefault() {
        XCTAssertEqual(host().presentation?.chosenIcon.id, "colour")
        XCTAssertEqual(statusItems.currentImage?.isTemplate, false)
    }

    /// 2.7.7: the choice is stored and shown at the next launch.
    func test_2_7_7_choiceKeptAcrossARelaunch() {
        host().presentation?.chooseIcon(id: "single-colour")
        XCTAssertEqual(store.menuBarIconID, "single-colour")
        statusItems = FakeStatusItemHost()
        XCTAssertEqual(host().presentation?.chosenIcon.id, "single-colour")
        XCTAssertEqual(statusItems.currentImage?.isTemplate, true)
    }

    /// 2.7.8: a stored icon the host no longer declares falls back to the first.
    func test_2_7_8_undeclaredStoredIconFallsBack() {
        store.menuBarIconID = "gone"
        XCTAssertEqual(host().presentation?.chosenIcon.id, "colour")
    }

    /// 2.7.10: with the menu bar off the choice is kept, and turning it on
    /// shows the kept icon.
    func test_2_7_10_menuBarOffKeepsTheChoice() throws {
        let presentation = try XCTUnwrap(host().presentation)
        presentation.chooseIcon(id: "single-colour")
        presentation.setShowsInMenuBar(false)
        XCTAssertEqual(presentation.chosenIcon.id, "single-colour")
        presentation.setShowsInMenuBar(true)
        XCTAssertEqual(statusItems.currentImage?.isTemplate, true)
    }
}
