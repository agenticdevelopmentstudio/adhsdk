import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AgenticDeveloperHubSDKUI
import AppKit
import XCTest

/// Criterion 2.4: a helper app is built from one starting type that gives
/// it the suite's parts. Everything runs under a scratch home into a
/// settings store of the test's own, never `UserSettings.shared`.
@MainActor
final class ApplicationSuiteAppTypeTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    private let suite = ApplicationSuiteFixture.definition(helpers: ["ADEmail", "ADWeb"])

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    private func helper(_ name: String = "ADEmail") -> ApplicationSuiteHelperAppDelegate {
        let helper = ApplicationSuiteHelperAppDelegate(
            definition: suite, helperName: name, environment: scratch.testHomeEnvironment)
        helper.holdsActivationProhibited = true
        return helper
    }

    private func open(_ helper: ApplicationSuiteAppDelegate) throws -> SettingsStore {
        let store = SettingsStore(
            with: InMemorySettingsStorageProvider(), secureSettingsProvider: InMemorySecureSettingsStorageProvider())
        try helper.openSuite(into: store, realHome: scratch.realHome)
        return store
    }

    /// 2.4.1: the helper type takes the definition and the helper's name.
    func test_2_4_1_helperTypeTakesDefinitionAndName() {
        let helper = helper()
        XCTAssertEqual(helper.definition, suite)
        XCTAssertEqual(helper.appName, "ADEmail")
    }

    /// 2.4.2: it opens the helper's suite settings and installs them, so a
    /// shared setting another member wrote reaches it.
    func test_2_4_2_sharedSettingFromAnotherMemberReachesTheHelper() throws {
        let helper = helper()
        let store = try open(helper)
        let host = try ApplicationSuiteSettings(
            definition: suite, appName: suite.host.name, environment: scratch.testHomeEnvironment,
            realHome: scratch.realHome)
        let theme = SuiteTestKey<String>(name: SharedSettingKeys.activeThemeID, defaultValue: "none")
        SettingsStore(with: host.provider, secureSettingsProvider: host.secureProvider).set("dusk", for: theme)
        XCTAssertEqual(store.get(theme), "dusk")
        XCTAssertNotNil(helper.settings)
    }

    /// 2.4.3: the helper's own database in the data area, apart from the host's.
    func test_2_4_3_helperHasItsOwnDatabase() throws {
        let helper = helper()
        _ = try open(helper)
        let area = try XCTUnwrap(helper.settings?.dataArea)
        let url = area.databaseURL(forApp: "ADEmail")
        XCTAssertTrue(url.path.hasPrefix(scratch.testHome.path))
        XCTAssertNotEqual(url, area.databaseURL(forApp: suite.host.name))
        XCTAssertNotNil(helper.database)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    /// 2.4.4: the helper has the definition and its own member, whose bundle
    /// id follows the scheme.
    func test_2_4_4_helperHasItsMemberEntry() throws {
        let member = try XCTUnwrap(helper().member)
        XCTAssertEqual(member.name, "ADEmail")
        XCTAssertEqual(member.bundleIdentifier, suite.expectedBundleIdentifier(forMemberNamed: "ADEmail"))
    }

    /// 2.4.5: a settings window with a General panel, opened by Settings….
    func test_2_4_5_helperHasASettingsWindowWithGeneral() throws {
        let helper = helper()
        helper.makeSettingsWindow()
        let window = try XCTUnwrap(helper.settingsWindow)
        XCTAssertTrue(window.settingPanels.contains { $0.descriptor.title == "General" })
        XCTAssertNotNil(helper.generalPanel)
        let menu = StandardMainMenu.make(helper.mainMenuConfiguration())
        let settings = try XCTUnwrap(item(in: menu, identifier: "menu.app.settings"))
        XCTAssertEqual(settings.action, #selector(ApplicationSuiteAppDelegate.showSettings(_:)))
        XCTAssertTrue(settings.target === helper)
    }

    /// 2.4.6: the standard main menu: About, Settings… (⌘,), Quit; Edit; Window; Help.
    func test_2_4_6_helperHasTheStandardMainMenu() throws {
        let menu = StandardMainMenu.make(helper().mainMenuConfiguration())
        XCTAssertEqual(menu.items.first?.submenu?.title, "ADEmail")
        for id in ["menu.app.about", "menu.app.settings", "menu.app.quit", "menu.edit", "menu.window", "menu.help"] {
            XCTAssertNotNil(item(in: menu, identifier: id), "the main menu lacks \(id)")
        }
        XCTAssertEqual(item(in: menu, identifier: "menu.app.settings")?.keyEquivalent, ",")
        XCTAssertNil(item(in: menu, identifier: "menu.applications"), "a helper has no Applications menu")
    }

    /// 2.4.7: no status item (the helper type has no presentation), and its
    /// General has no switches or chooser.
    func test_2_4_7_helperHasNoStatusItemOrSwitches() {
        let helper = helper()
        helper.startPresentation()
        XCTAssertFalse((helper as ApplicationSuiteAppDelegate) is ApplicationSuiteHostAppDelegate)
        let panel = helper.makeGeneralPanel()
        _ = panel.view
        let ids = allIdentifiers(under: panel.view)
        XCTAssertFalse(ids.contains { $0.hasPrefix("settings.general.show-in-") })
        XCTAssertFalse(ids.contains { $0.hasPrefix("settings.general.menu-bar-icon") })
    }

    /// 2.4.8: a helper asks for the regular policy (a Dock app).
    func test_2_4_8_helperIsARegularApp() {
        let helper = helper()
        helper.startPresentation()
        XCTAssertEqual(helper.requestedActivationPolicy, .regular)
    }

    /// 2.4.10: a name the definition does not hold fails with its error,
    /// before anything is installed; so does the host's name for the helper type.
    func test_2_4_10_unknownHelperNameFails() {
        for name in ["Nope", suite.host.name] {
            let helper = helper(name)
            XCTAssertThrowsError(try open(helper)) { error in
                XCTAssertEqual(error as? ApplicationSuiteSettings.OpenError, .unknownApp(name))
            }
            XCTAssertNil(helper.settings)
            XCTAssertNil(helper.database)
        }
    }

    private func item(in menu: NSMenu, identifier: String) -> NSMenuItem? {
        for item in menu.items {
            if item.accessibilityIdentifier() == identifier { return item }
            if let submenu = item.submenu, let found = self.item(in: submenu, identifier: identifier) {
                return found
            }
        }
        return nil
    }
}
