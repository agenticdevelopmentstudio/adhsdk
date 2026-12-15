import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Criterion 3.1: every app of a suite shows System and Appearance, each
/// with the suite's listed panels in a fixed order, then the app's own.
/// The windows are the ones the host and helper types build
/// (`makeSettingsWindow()`), under a scratch home, never shown.
@MainActor
final class ApplicationSuiteSettingsLayoutTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    private let system = ApplicationSuiteSettingsLayout.systemHeading
    private let appearance = ApplicationSuiteSettingsLayout.appearanceHeading

    private func helper(
        _ suite: ApplicationSuiteDefinition, name: String = "ADEmail",
        own: [any ComposableSettingsPanel] = [], ownHeadings: [String] = []
    ) -> ApplicationSuiteHelperAppDelegate {
        let helper = ApplicationSuiteHelperAppDelegate(
            definition: suite, helperName: name, environment: scratch.testHomeEnvironment)
        prepare(helper, own: own, ownHeadings: ownHeadings)
        return helper
    }

    private func host(_ suite: ApplicationSuiteDefinition) -> ApplicationSuiteHostAppDelegate {
        let host = ApplicationSuiteHostAppDelegate(
            definition: suite, globalMenu: nil, environment: scratch.testHomeEnvironment)
        prepare(host, own: [], ownHeadings: [])
        return host
    }

    private func prepare(
        _ app: ApplicationSuiteAppDelegate, own: [any ComposableSettingsPanel], ownHeadings: [String]
    ) {
        app.holdsActivationProhibited = true
        app.keyCommandRegistry = KeyCommandRegistry(hotkeys: InertHotkeyStore())
        app.additionalSettingsPanels = { own }
        app.additionalSettingsHeadings = ownHeadings
        app.makeSettingsWindow()
    }

    private func panel(_ title: String, heading: String? = nil, section: String? = nil) -> any ComposableSettingsPanel {
        ComposableSettings.SettingsPanelViewController(
            with: ComposableSettings.SettingsPanelDescriptor(title: title, section: section, heading: heading))
    }

    private func titles(_ heading: String, _ app: ApplicationSuiteAppDelegate) -> [String] {
        ApplicationSuiteSettingsLayout.titles(under: heading, in: app.settingsTopics)
    }

    private func headings(_ app: ApplicationSuiteAppDelegate) -> [String] {
        ApplicationSuiteSettingsLayout.sidebar(app.settingsTopics).map(\.heading)
    }

    /// 3.1.1: System first, its panels in the exact order.
    func test_3_1_1_systemHeadingFirstInOrder() {
        let app = helper(ApplicationSuiteFixture.definition(daemon: "ADHDaemon"))
        XCTAssertEqual(headings(app).first, system)
        XCTAssertEqual(titles(system, app), [
            "General", "Accounts", "AI Providers", "Daemon", "Keyboard Shortcuts", "Permissions", "Secrets"
        ])
        // The window's own list is the layout's, in the layout's order.
        XCTAssertEqual(app.settingsWindow?.settingPanels.map(\.descriptor.title),
                       app.settingsTopics.map(\.descriptor.title))
        XCTAssertEqual(app.settingsWindow?.viewController?.sortsPanelsByTitle, false)
    }

    /// 3.1.2: Secrets under System, after Permissions and before the app's
    /// own panels; never under a Features heading.
    func test_3_1_2_secretsUnderSystemAfterPermissions() {
        let own = [panel("Git", heading: system), panel("Terminals", heading: "Features")]
        let app = helper(ApplicationSuiteFixture.definition(), own: own)
        let list = titles(system, app)
        let secrets = try? XCTUnwrap(list.firstIndex(of: "Secrets"))
        XCTAssertEqual(list.firstIndex(of: "Permissions").map { $0 + 1 }, secrets)
        XCTAssertEqual(list.firstIndex(of: "Git").map { $0 - 1 }, secrets)
        XCTAssertFalse(titles("Features", app).contains("Secrets"))
        XCTAssertEqual(app.settingsTopics.filter { $0.descriptor.title == "Secrets" }.count, 1)
    }

    /// 3.1.3: with a daemon, Daemon between AI Providers and Keyboard Shortcuts.
    func test_3_1_3_daemonBetweenAIProvidersAndKeyboard() throws {
        let list = titles(system, helper(ApplicationSuiteFixture.definition(daemon: "ADHDaemon")))
        let daemon = try XCTUnwrap(list.firstIndex(of: "Daemon"))
        XCTAssertEqual(list[daemon - 1], "AI Providers")
        XCTAssertEqual(list[daemon + 1], "Keyboard Shortcuts")
    }

    /// 3.1.4: no daemon, no Daemon row and no gap.
    func test_3_1_4_noDaemonNoRow() {
        let app = helper(ApplicationSuiteFixture.definition(daemon: nil))
        XCTAssertEqual(titles(system, app), [
            "General", "Accounts", "AI Providers", "Keyboard Shortcuts", "Permissions", "Secrets"
        ])
        XCTAssertNil(app.listedSettingsPanels[.daemon])
        XCTAssertFalse(app.settingsTopics.contains { $0.descriptor.title.isEmpty })
    }

    /// 3.1.5: Appearance after System: General, Spacing, Themes.
    func test_3_1_5_appearanceAfterSystemInOrder() {
        let app = helper(ApplicationSuiteFixture.definition())
        XCTAssertEqual(Array(headings(app).prefix(2)), [system, appearance])
        XCTAssertEqual(titles(appearance, app), ["General", "Spacing", "Themes"])
    }

    /// 3.1.6: an app with no own panels shows exactly the two lists.
    func test_3_1_6_noOwnPanelsOnlyTwoHeadings() {
        let suite = ApplicationSuiteFixture.definition()
        for app in [host(suite) as ApplicationSuiteAppDelegate, helper(suite)] {
            XCTAssertEqual(headings(app), [system, appearance], app.appName)
            XCTAssertEqual(app.settingsTopics.count,
                           ApplicationSuiteSettingsLayout(definition: suite, appName: app.appName).listedPanels.count)
        }
    }

    /// 3.1.7: own panels under System come after Secrets.
    func test_3_1_7_ownSystemPanelsAfterSecrets() {
        let own = [panel("VSC Extensions", heading: system), panel("Git", heading: system),
                   panel("Notifications", heading: system)]
        let list = titles(system, helper(ApplicationSuiteFixture.definition(), own: own))
        XCTAssertEqual(Array(list.prefix(6)), [
            "General", "Accounts", "AI Providers", "Keyboard Shortcuts", "Permissions", "Secrets"
        ])
        XCTAssertEqual(Array(list.suffix(3)), ["Git", "Notifications", "VSC Extensions"])
    }

    /// 3.1.8: own headings after System and Appearance, spelled as the app
    /// spells them, in the app's order.
    func test_3_1_8_ownHeadingsAfterListedOnes() {
        let own = [panel("Chat", heading: "AI"), panel("Terminals", heading: "Features"),
                   panel("Editor", heading: "Features")]
        let app = helper(ApplicationSuiteFixture.definition(), own: own, ownHeadings: ["Features", "AI"])
        XCTAssertEqual(headings(app), [system, appearance, "Features", "AI"])
        XCTAssertEqual(titles("Features", app), ["Editor", "Terminals"])
        XCTAssertEqual(titles("AI", app), ["Chat"])
    }

    /// 3.1.9: an own panel titled like a listed one neither replaces nor
    /// moves it.
    func test_3_1_9_sameTitleOwnPanelKeepsListedOne() throws {
        let ownGeneral = panel("General", heading: system)
        let app = helper(ApplicationSuiteFixture.definition(), own: [ownGeneral])
        let list = titles(system, app)
        XCTAssertEqual(list.first, "General")
        XCTAssertEqual(list.last, "General")
        let listed = try XCTUnwrap(app.listedSettingsPanels[.general])
        XCTAssertTrue(app.settingsTopics.first === listed)
        XCTAssertTrue(listed === app.generalPanel)
        XCTAssertFalse(ownGeneral === listed)
    }

    /// 3.1.10: the host and a helper build the same System and Appearance
    /// lists from the layout they install.
    func test_3_1_10_hostAndHelperSameLists() {
        let suite = ApplicationSuiteFixture.definition()
        let hostApp = host(suite)
        let helperApp = helper(suite, own: [panel("Mail", heading: system)])
        let listed = { (app: ApplicationSuiteAppDelegate, heading: String) in
            self.titles(heading, app).filter { title in
                app.listedSettingsPanels.values.contains {
                    $0.descriptor.title == title && $0.descriptor.heading == heading
                }
            }
        }
        XCTAssertEqual(listed(hostApp, system), listed(helperApp, system))
        XCTAssertEqual(listed(hostApp, appearance), listed(helperApp, appearance))
        XCTAssertFalse(listed(hostApp, system).isEmpty)
    }

    /// 3.1.11: the host and a helper agree on Daemon, with and without one.
    func test_3_1_11_hostAndHelperAgreeOnDaemon() {
        for daemon in ["ADHDaemon", nil] as [String?] {
            let suite = ApplicationSuiteFixture.definition(daemon: daemon)
            let hostHas = titles(system, host(suite)).contains("Daemon")
            let helperHas = titles(system, helper(suite)).contains("Daemon")
            XCTAssertEqual(hostHas, daemon != nil)
            XCTAssertEqual(helperHas, daemon != nil)
        }
    }

    /// An own panel naming no heading is filed under the app's name, and a
    /// panel naming a section is a row of that section's topic.
    func test_3_1_ownPanelWithoutHeadingUnderAppName() {
        let own = [panel("Sample"), panel("Inbox", heading: "Mail", section: "Accounts"),
                   panel("Outbox", heading: "Mail", section: "Accounts")]
        let app = helper(ApplicationSuiteFixture.definition(), own: own)
        XCTAssertEqual(titles("ADEmail", app), ["Sample"])
        XCTAssertEqual(titles("Mail", app), ["Accounts"])
    }
}
