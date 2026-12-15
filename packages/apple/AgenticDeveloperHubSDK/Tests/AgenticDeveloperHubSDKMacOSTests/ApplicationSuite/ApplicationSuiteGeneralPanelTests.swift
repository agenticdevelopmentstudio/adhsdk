import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Criteria 2.6 and 2.7 in General: the Dock and Menu Bar group of a host
/// with the global menu, its switches and the icon chooser's row of
/// buttons; and neither in a host without the global menu or in a helper.
@MainActor
final class ApplicationSuiteGeneralPanelTests: XCTestCase {

    private var bundle: FakeHostBundle!
    private var statusItems: FakeStatusItemHost!
    private var store: InMemoryHostPresentationStore!

    override func setUp() async throws {
        try await super.setUp()
        bundle = try FakeHostBundle(helpers: ["ADCode"])
        statusItems = FakeStatusItemHost()
        store = InMemoryHostPresentationStore()
    }

    override func tearDown() async throws {
        bundle.remove()
        try await super.tearDown()
    }

    /// A host's General panel, its view loaded, with its group.
    private func general(
        globalMenu: ApplicationSuiteGlobalMenu? = GlobalMenuFixture.menu()
    ) -> (host: ApplicationSuiteHostAppDelegate, panel: GeneralSettingsPanelViewController) {
        let host = ApplicationSuiteHostAppDelegate(
            definition: ApplicationSuiteFixture.definition(helpers: ["ADCode"]), globalMenu: globalMenu,
            hostBundleURL: bundle.url, environment: [:], processes: FakeProcessControl(),
            statusItemHost: statusItems, presentationStore: store)
        host.holdsActivationProhibited = true
        host.startPresentation()
        let panel = host.makeGeneralPanel()
        _ = panel.view
        return (host, panel)
    }

    private let dockAndMenuBarIDs = [
        "settings.general.show-in-dock", "settings.general.show-in-menu-bar",
        "settings.general.menu-bar-icon.colour", "settings.general.menu-bar-icon.single-colour"
    ]

    /// 2.6.1: the group, titled `Dock and Menu Bar`, with the two switches
    /// and the icon row, in General.
    func test_2_6_1_hostGeneralHasDockAndMenuBarGroup() throws {
        let (host, panel) = general()
        let group = try XCTUnwrap(host.dockAndMenuBarGroup)
        XCTAssertEqual(group.view.title, "Dock and Menu Bar")
        XCTAssertTrue(group.view.isDescendant(of: panel.view))
        XCTAssertEqual(group.dockRow.label.stringValue, "Show in Dock")
        XCTAssertEqual(group.menuBarRow.label.stringValue, "Show in menu bar")
        XCTAssertEqual(group.chooserLabel.stringValue, "Menu bar icon")
        let ids = allIdentifiers(under: panel.view)
        for id in dockAndMenuBarIDs { XCTAssertTrue(ids.contains(id), "General lacks \(id)") }
    }

    /// 2.6.2: with nothing stored both switches show on.
    func test_2_6_2_switchesShowOnByDefault() throws {
        let group = try XCTUnwrap(general().host.dockAndMenuBarGroup)
        XCTAssertEqual(group.dockRow.toggle.state, .on)
        XCTAssertEqual(group.menuBarRow.toggle.state, .on)
    }

    /// 2.6.5, 2.6.6: clicking a switch off when it is the only one on shows
    /// the other switch turned on, with no alert.
    func test_2_6_5_switchClickFlipsTheOtherSwitchOnScreen() throws {
        let (host, _) = general()
        let group = try XCTUnwrap(host.dockAndMenuBarGroup)
        group.menuBarRow.toggle.performClick(nil)
        XCTAssertEqual(group.menuBarRow.toggle.state, .off)
        XCTAssertEqual(group.dockRow.toggle.state, .on)
        group.dockRow.toggle.performClick(nil)
        XCTAssertEqual(group.dockRow.toggle.state, .off)
        XCTAssertEqual(group.menuBarRow.toggle.state, .on, "the rule turned the menu bar switch back on")
        XCTAssertEqual(
            host.presentation?.state, ApplicationSuiteDockAndMenuBarState(showsInDock: false, showsInMenuBar: true))
        XCTAssertNil(NSApp.modalWindow)
    }

    /// 2.6.12, 2.7.11: a host without the global menu shows neither switch
    /// nor the chooser.
    func test_2_6_12_hostWithoutGlobalMenuShowsNoSwitches() {
        let (host, panel) = general(globalMenu: nil)
        XCTAssertNil(host.dockAndMenuBarGroup)
        let ids = allIdentifiers(under: panel.view)
        for id in dockAndMenuBarIDs { XCTAssertFalse(ids.contains(id), "General shows \(id)") }
    }

    /// 2.6.13: a helper's General shows neither switch nor the chooser.
    func test_2_6_13_helperGeneralShowsNoSwitches() {
        let helper = ApplicationSuiteHelperAppDelegate(
            definition: ApplicationSuiteFixture.definition(helpers: ["ADCode"]), helperName: "ADCode",
            environment: [:])
        let panel = helper.makeGeneralPanel()
        _ = panel.view
        let ids = allIdentifiers(under: panel.view)
        for id in dockAndMenuBarIDs { XCTAssertFalse(ids.contains(id), "a helper's General shows \(id)") }
    }

    /// 2.6.15: the switches' identifiers and labels.
    func test_2_6_15_switchesCarryIdentifiersAndLabels() throws {
        let group = try XCTUnwrap(general().host.dockAndMenuBarGroup)
        XCTAssertEqual(group.dockRow.toggle.accessibilityIdentifier(), "settings.general.show-in-dock")
        XCTAssertEqual(group.dockRow.toggle.accessibilityLabel(), "Show in Dock")
        XCTAssertEqual(group.menuBarRow.toggle.accessibilityIdentifier(), "settings.general.show-in-menu-bar")
        XCTAssertEqual(group.menuBarRow.toggle.accessibilityLabel(), "Show in menu bar")
    }

    /// 2.7.1: one button per declared icon, in declared order.
    func test_2_7_1_oneButtonPerIconInOrder() throws {
        let chooser = try XCTUnwrap(general().host.dockAndMenuBarGroup).chooser
        XCTAssertEqual(chooser.buttons.map(\.title), ["Colour", "Single colour"])
    }

    /// 2.7.2: one icon, one button; three icons, three buttons.
    func test_2_7_2_buttonCountFollowsDeclaredIcons() {
        for count in [1, 3] {
            let chooser = ApplicationSuiteMenuBarIconChooser(
                icons: GlobalMenuFixture.menu(iconCount: count).icons, chosenID: "colour")
            XCTAssertEqual(chooser.buttons.count, count)
        }
    }

    /// 2.7.3: each button shows its icon's image, the single-colour one as a template.
    func test_2_7_3_buttonsShowTheirIcons() throws {
        let chooser = try XCTUnwrap(general().host.dockAndMenuBarGroup).chooser
        XCTAssertEqual(chooser.buttons.map { $0.image?.isTemplate }, [false, true])
        XCTAssertEqual(chooser.buttons.map(\.imagePosition), [.imageAbove, .imageAbove])
    }

    /// 2.7.4, 2.7.5: clicking a button chooses it (the status item follows)
    /// and moves the border to it; no other button has one.
    func test_2_7_5_borderOnTheChosenButtonOnly() throws {
        let (host, _) = general()
        let chooser = try XCTUnwrap(host.dockAndMenuBarGroup).chooser
        func borders() -> [Bool] { chooser.buttons.map(ApplicationSuiteMenuBarIconChooser.hasBorder) }
        XCTAssertEqual(borders(), [true, false])
        chooser.buttons[1].performClick(nil)
        XCTAssertEqual(borders(), [false, true])
        XCTAssertEqual(host.presentation?.chosenIcon.id, "single-colour")
        XCTAssertEqual(statusItems.currentImage?.isTemplate, true)
        chooser.buttons[0].performClick(nil)
        XCTAssertEqual(borders(), [true, false])
    }

    /// 2.7.6, 2.7.7: the bordered button is the stored choice at launch.
    func test_2_7_7_storedChoiceIsBorderedAtLaunch() throws {
        store.menuBarIconID = "single-colour"
        let chooser = try XCTUnwrap(general().host.dockAndMenuBarGroup).chooser
        XCTAssertEqual(chooser.buttons.map(ApplicationSuiteMenuBarIconChooser.hasBorder), [false, true])
    }

    /// 2.7.9: each button's identifier and label.
    func test_2_7_9_buttonIdentifiersAndLabels() throws {
        let chooser = try XCTUnwrap(general().host.dockAndMenuBarGroup).chooser
        XCTAssertEqual(
            chooser.buttons.map { $0.accessibilityIdentifier() },
            ["settings.general.menu-bar-icon.colour", "settings.general.menu-bar-icon.single-colour"])
        XCTAssertEqual(chooser.buttons.map { $0.accessibilityLabel() }, ["Colour", "Single colour"])
    }

    /// 2.7.10: the menu bar switch off dims the chooser, keeping its
    /// choice; on again, it is enabled.
    func test_2_7_10_chooserDimsWithMenuBarOff() throws {
        let (host, _) = general()
        let group = try XCTUnwrap(host.dockAndMenuBarGroup)
        group.chooser.buttons[1].performClick(nil)
        group.menuBarRow.toggle.performClick(nil)
        XCTAssertFalse(group.chooser.isEnabled)
        XCTAssertTrue(group.chooser.buttons.allSatisfy { !$0.isEnabled })
        XCTAssertEqual(group.chooser.chosenID, "single-colour")
        group.menuBarRow.toggle.performClick(nil)
        XCTAssertTrue(group.chooser.isEnabled)
        XCTAssertEqual(statusItems.currentImage?.isTemplate, true)
    }
}
