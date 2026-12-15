import AIPluginKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKUI
import AppKit
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Application-suite phase 5: an app that keeps its own delegate (ADCode and
/// the five helpers) joins its suite through `ApplicationSuiteMembership`,
/// and its settings window follows the suite's layout: System, then
/// Appearance, then the app's own headings. Everything here runs under a
/// scratch home, into an in-memory settings store and a key-command registry
/// with no global hotkeys, and nothing is shown.
@MainActor
final class ApplicationSuiteMembershipTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    private var store: SettingsStore!
    private var registry: KeyCommandRegistry!

    /// The phase 5 Kitchen: six helpers, no daemon yet (the daemon is phase 6's).
    private let kitchen = ApplicationSuiteFixture.definition(
        helpers: ["ADCode", "ADWeb", "ADEmail", "ADTerminal", "ADNotes", "ADGit"])

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
        store = SettingsStore(
            with: InMemorySettingsStorageProvider(), secureSettingsProvider: InMemorySecureSettingsStorageProvider())
        registry = KeyCommandRegistry(hotkeys: InertHotkeyStore())
    }

    override func tearDown() async throws {
        scratch.remove()
        scratch = nil
        store = nil
        registry = nil
        try await super.tearDown()
    }

    private func join(
        _ name: String, definition: ApplicationSuiteDefinition? = nil
    ) throws -> ApplicationSuiteMembership {
        try ApplicationSuiteMembership.open(
            definition: definition ?? kitchen, appName: name, environment: scratch.testHomeEnvironment,
            into: store, keyCommandRegistry: registry)
    }

    private func pluginManager() -> AIPluginManager {
        AIPluginManager(searchPaths: [], appName: "Test")
    }

    private func coordinator(
        _ suite: ApplicationSuiteMembership,
        own: [any ComposableSettingsPanel] = [],
        ownHeadingOrder: [String] = [],
        makeGeneral: (@MainActor () -> GeneralSettingsPanelViewController)? = nil
    ) -> ComposableSettings.AppCoordinator {
        suite.settingsCoordinator(
            listedPanels: suite.listedPanels(
                accounts: AccountRegistry(), privacyVault: nil, pluginManager: pluginManager(),
                makeGeneral: makeGeneral),
            ownPanels: own, ownHeadingOrder: ownHeadingOrder, commandRegistry: CommandRegistry())
    }

    private func sidebar(_ coordinator: ComposableSettings.AppCoordinator) -> [(heading: String, titles: [String])] {
        ApplicationSuiteSettingsLayout.sidebar(coordinator.settingsWindow.settingPanels)
    }

    private func panel(_ title: String) -> any ComposableSettingsPanel {
        ComposableSettings.SettingsPanelViewController(
            with: ComposableSettings.SettingsPanelDescriptor(title: title))
    }

    private static let system = ["General", "Accounts", "AI Providers", "Keyboard Shortcuts", "Permissions", "Secrets"]
    private static let appearance = ["General", "Spacing", "Themes"]

    // MARK: - 5.6 (a): System then Appearance, in every app

    /// 5.6.1–5.6.7, 5.6.11: each of the seven apps, joined as itself, shows
    /// System (General, Accounts, AI Providers, Keyboard Shortcuts,
    /// Permissions, Secrets) then Appearance (General, Spacing, Themes).
    func test_5_6_11_everyAppShowsSystemThenAppearance() throws {
        for name in ["Agentic Developer Kitchen", "ADCode", "ADWeb", "ADEmail", "ADTerminal", "ADNotes", "ADGit"] {
            let rows = sidebar(coordinator(try join(name)))
            XCTAssertEqual(rows.map(\.heading), ["System", "Appearance"], name)
            XCTAssertEqual(rows.first?.titles, Self.system, name)
            XCTAssertEqual(rows.last?.titles, Self.appearance, name)
        }
    }

    /// 5.6.14: no Daemon in System while the suite has no daemon; with one it
    /// sits after AI Providers.
    func test_5_6_14_daemonOnlyWithADaemonAfterAIProviders() throws {
        XCTAssertFalse(sidebar(coordinator(try join("ADCode"))).first?.titles.contains("Daemon") ?? true)
        let withDaemon = ApplicationSuiteFixture.definition(
            helpers: ["ADCode"], daemon: "ADHDaemon")
        let titles = sidebar(coordinator(try join("ADCode", definition: withDaemon))).first?.titles ?? []
        XCTAssertEqual(titles, ["General", "Accounts", "AI Providers", "Daemon", "Keyboard Shortcuts",
                                "Permissions", "Secrets"])
    }

    /// 5.6.10: an app's own panel is filed under Features after Appearance
    /// (ADTerminal's Terminal, ADWeb's Web Browser, ADEmail's Integrations).
    func test_5_6_10_ownPanelsGoUnderFeaturesAfterAppearance() throws {
        let terminal = ApplicationSuiteSettingsLayout.own(panel("Terminal Settings"), titled: "Terminal")
        let rows = sidebar(coordinator(try join("ADTerminal"), own: [terminal],
                                       ownHeadingOrder: [ApplicationSuiteSettingsLayout.featuresHeading]))
        XCTAssertEqual(rows.map(\.heading), ["System", "Appearance", "Features"])
        XCTAssertEqual(rows.last?.titles, ["Terminal"])
    }

    /// 5.6.16: an app with no own panels (the host, ADNotes, ADGit) shows
    /// nothing after Appearance.
    func test_5_6_16_noOwnPanelsMeansNothingAfterAppearance() throws {
        for name in ["ADNotes", "ADGit"] {
            XCTAssertEqual(sidebar(coordinator(try join(name))).map(\.heading), ["System", "Appearance"], name)
        }
    }

    /// A panel added after the window is built (`addPanel`) is the app's own
    /// and never displaces a listed one: with no heading it is filed under the
    /// app's name, after Appearance. This is why an app must not add a second
    /// AI Providers panel of its own.
    func test_5_6_16_aLatePanelIsFiledAsTheAppsOwn() throws {
        let settings = coordinator(try join("ADGit"))
        settings.addPanel(panel("LLM Providers"))
        let rows = sidebar(settings)
        XCTAssertEqual(rows.map(\.heading), ["System", "Appearance", "ADGit"])
        XCTAssertEqual(rows.first?.titles, Self.system, "the listed panels keep their place")
    }

    // MARK: - 5.3 (e): a helper's General and Appearance

    /// 5.3.11: a helper's System › General holds Launch at Login and Window
    /// Behavior and no Dock and Menu Bar group.
    func test_5_3_11_helperGeneralHasStartupAndWindowBehaviorOnly() throws {
        let listed = try join("ADWeb").listedPanels(
            accounts: AccountRegistry(), privacyVault: nil, pluginManager: pluginManager())
        let general = try XCTUnwrap(listed.make(.general))
        let texts = allTexts(under: general.view)
        XCTAssertTrue(texts.contains("Launch at Login"), "\(texts)")
        XCTAssertTrue(texts.contains("Window Behavior"), "\(texts)")
        XCTAssertFalse(texts.contains("Tab Behavior"), "\(texts)")
        let ids = allIdentifiers(under: general.view)
        for id in ["settings.general.show-in-dock", "settings.general.show-in-menu-bar",
                   "settings.general.menu-bar-icon.colour", "settings.general.menu-bar-icon.single-colour"] {
            XCTAssertFalse(ids.contains(id), "a helper's General shows \(id)")
        }
    }

    /// 5.3.12: ADCode's General (its own `makeGeneral`) keeps Tab Behavior.
    func test_5_3_12_aMakeGeneralKeepsTabBehavior() throws {
        let suite = try join("ADCode")
        let listed = suite.listedPanels(
            accounts: AccountRegistry(), privacyVault: nil, pluginManager: pluginManager(),
            makeGeneral: { GeneralSettingsPanelViewController(showsTabBehavior: true, appCardTitle: "ADCode") })
        let general = try XCTUnwrap(listed.make(.general))
        XCTAssertTrue(allTexts(under: general.view).contains("Tab Behavior"))
    }

    /// 5.3.9, 5.3.13: Appearance › General has no Menu Bar group in any app of
    /// the suite (the host's chooser is in System › General).
    func test_5_3_13_appearanceGeneralHasNoMenuBarGroup() throws {
        for name in ["Agentic Developer Kitchen", "ADCode", "ADNotes"] {
            let listed = try join(name).listedPanels(
                accounts: AccountRegistry(), privacyVault: nil, pluginManager: pluginManager())
            let appearance = try XCTUnwrap(listed.make(.appearanceGeneral))
            let texts = allTexts(under: appearance.view)
            XCTAssertFalse(texts.contains("Menu Bar"), "\(name): \(texts)")
            XCTAssertFalse(texts.contains { $0.localizedCaseInsensitiveContains("menu bar icon") },
                           "\(name): \(texts)")
        }
    }

    // MARK: - Settings… and the shared key commands

    /// Joining installs the suite's shared key commands, and Settings…
    /// (`menu.app.settings`) is bound to the shared command.
    func test_5_6_15_joiningInstallsTheSharedSectionAndBindsSettings() throws {
        let suite = try join("ADCode")
        XCTAssertTrue(registry.sections.contains { $0.isShared }, "the suite's shared section is installed")
        let menu = NSMenu()
        let appMenu = NSMenu()
        let settings = NSMenuItem(title: "Settings…", action: nil, keyEquivalent: ",")
        settings.setAccessibilityIdentifier("menu.app.settings")
        appMenu.addItem(settings)
        let top = NSMenuItem(title: "ADCode", action: nil, keyEquivalent: "")
        top.submenu = appMenu
        menu.addItem(top)
        XCTAssertTrue(suite.bindSettingsMenuItem(in: menu))
        XCTAssertFalse(suite.bindSettingsMenuItem(in: NSMenu()), "no Settings… item, nothing bound")
    }

    /// A settings coordinator from the suite is what Settings… shows.
    func testTheCoordinatorIsWhatSettingsShows() throws {
        let suite = try join("ADNotes")
        XCTAssertNil(suite.showSettings)
        _ = coordinator(suite)
        XCTAssertNotNil(suite.showSettings)
    }

    // MARK: - Joining from the bundle

    /// 5.1: a bundle's Info.plist names its suite with four keys; one that
    /// names none is no suite's.
    func testTheDefinitionIsReadFromTheInfoDictionary() throws {
        let info: [String: Any] = [
            ApplicationSuiteDefinition.InfoKey.identifier: ApplicationSuiteFixture.suiteID,
            ApplicationSuiteDefinition.InfoKey.hostName: ApplicationSuiteFixture.hostName,
            ApplicationSuiteDefinition.InfoKey.helperNames: "ADCode,ADWeb,ADEmail,ADTerminal,ADNotes,ADGit",
            ApplicationSuiteDefinition.InfoKey.appGroupIdentifier: ApplicationSuiteFixture.groupID
        ]
        let definition = try XCTUnwrap(ApplicationSuiteDefinition(infoDictionary: info))
        XCTAssertEqual(definition.id, ApplicationSuiteFixture.suiteID)
        XCTAssertEqual(definition.host.name, ApplicationSuiteFixture.hostName)
        XCTAssertEqual(definition.helpers.map(\.name), ["ADCode", "ADWeb", "ADEmail", "ADTerminal", "ADNotes", "ADGit"])
        XCTAssertEqual(definition.appGroupID, ApplicationSuiteFixture.groupID)
        XCTAssertNil(definition.daemon)
        XCTAssertEqual(definition.member(named: "ADCode")?.bundleIdentifier,
                       "com.agenticdevelopmentstudio.adkitchen.adcode")
        XCTAssertNil(ApplicationSuiteDefinition(infoDictionary: [:]))
    }

    /// An app outside every suite (a test bundle) joins nothing, and the
    /// required join refuses it.
    func testABundleNamingNoSuiteIsRefused() {
        guard ApplicationSuiteDefinition.mainBundle == nil else {
            return  // hosted in a suite app: nothing to refuse
        }
        XCTAssertNil(try ApplicationSuiteMembership.openMainBundle(
            environment: scratch.testHomeEnvironment, into: store, keyCommandRegistry: registry))
        XCTAssertThrowsError(try ApplicationSuiteMembership.openRequiredMainBundle(
            environment: scratch.testHomeEnvironment, into: store, keyCommandRegistry: registry)) {
            XCTAssertEqual($0 as? ApplicationSuiteMembership.JoinError, .bundleNamesNoSuite)
        }
    }

    // MARK: - Helpers

    private func allTexts(under view: NSView) -> [String] {
        let own: [String]
        if let field = view as? NSTextField {
            own = [field.stringValue]
        } else if let button = view as? NSButton {
            own = [button.title]
        } else {
            own = []
        }
        return own + view.subviews.flatMap(allTexts(under:))
    }
}
