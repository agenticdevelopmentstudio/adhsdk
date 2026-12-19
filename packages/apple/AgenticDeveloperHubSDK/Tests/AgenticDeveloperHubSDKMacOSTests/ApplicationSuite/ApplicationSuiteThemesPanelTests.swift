import AgenticDeveloperHubSDKCore
import AppKit
import Combine
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Criteria 13.3 and 13.6: the suite's Appearance › Themes panel, over the
/// suite's settings under a scratch home, with every write recorded.
///
/// - 13.3: a theme chosen in another app (a write to the shared defaults and
///   a new change stamp, which is what another process's choice is) moves
///   the open list's selection, and the window still re-themes.
/// - 13.6: building and drawing the panel writes no setting; choosing a
///   theme in it writes `theme.active_theme_id` once.
@MainActor
final class ApplicationSuiteThemesPanelTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    private var settings: ApplicationSuiteSettings!
    private var recorder: RecordingSettingsProvider!
    private var previousStore: UserSettings!
    private var window: NSWindow?
    private let suite = ApplicationSuiteFixture.definition()

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
        settings = try ApplicationSuiteSettings(
            definition: suite, appName: "ADEmail", environment: scratch.testHomeEnvironment)
        recorder = RecordingSettingsProvider(wrapping: settings.provider)
        previousStore = UserSettings.shared
        UserSettings.shared = UserSettings()
        UserSettings.shared.installSettingsProvider(recorder)
        UserSettings.shared.installSecureSettingsProvider(settings.secureProvider)
    }

    override func tearDown() async throws {
        window?.orderOut(nil)
        window = nil
        UserSettings.shared = previousStore
        settings = nil
        recorder = nil
        scratch.remove()
        try await super.tearDown()
    }

    /// Two built-in themes that are not the active one, so a choice is a change.
    private var themes: (first: ColorTheme, second: ColorTheme) {
        let others = BuiltInThemes.all.filter { $0.id != UserSettings.activeThemeID.value }
        return (others[0], others[1])
    }

    /// The panel, built and drawn in a window ordered in behind everything,
    /// far off every display (so it is visible and its panels appear, as in
    /// a settings window), never ordered front and never key.
    private func drawnPanel() -> ThemeSettingsPanelViewController {
        let panel = ThemeSettingsPanelViewController()
        let window = NSWindow(
            contentRect: NSRect(x: -20_000, y: -20_000, width: 900, height: 700),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentViewController = panel
        window.orderBack(nil)
        window.layoutIfNeeded()
        panel.view.layoutSubtreeIfNeeded()
        panel.view.displayIfNeeded()
        self.window = window
        spin()
        return panel
    }

    private func spin(_ seconds: TimeInterval = 0.2) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    /// Waits until `condition` holds, turning the run loop, up to `timeout`.
    private func wait(_ timeout: TimeInterval = 3, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            spin(0.05)
        }
        return condition()
    }

    /// What another process does: writes the shared key straight to the
    /// suite's defaults, then a new change stamp. Nothing in this process is
    /// told directly; the stamp's observer must carry it.
    private func chooseInAnotherProcess(_ id: String) {
        let defaults = settings.sharedPreferences.defaults
        defaults.set(id, forKey: SharedSettingKeys.activeThemeID)
        defaults.set(UUID().uuidString, forKey: ApplicationSuiteSharedPreferences.changeStampKey)
    }

    /// 13.6 (a): building and drawing Themes writes no setting, shared or
    /// the app's own, and leaves the stored values as they were.
    func test_13_6_a_drawingThePanelWritesNothing() {
        let sharedBefore = settings.sharedPreferences.defaults.dictionaryRepresentation()
            .filter { SharedSettingKeys.applicationSuite.contains($0.key) }
        recorder.writes.removeAll()
        let panel = drawnPanel()
        panel.view.needsLayout = true
        panel.view.layoutSubtreeIfNeeded()
        panel.view.display()
        spin()
        XCTAssertEqual(recorder.writes, [], "drawing the Themes panel wrote settings")
        let sharedAfter = settings.sharedPreferences.defaults.dictionaryRepresentation()
            .filter { SharedSettingKeys.applicationSuite.contains($0.key) }
        XCTAssertEqual(NSDictionary(dictionary: sharedAfter), NSDictionary(dictionary: sharedBefore))
        XCTAssertEqual(panel.selectedThemeID, UserSettings.activeThemeID.value)
        XCTAssertEqual(panel.selectedPanel?.view.window?.isVisible, true, "the theme's panel never appeared")
    }

    /// 13.6 (b): choosing a theme in the panel writes `theme.active_theme_id`
    /// once, and nothing else.
    func test_13_6_b_choosingAThemeWritesItOnce() throws {
        let panel = drawnPanel()
        let target = themes.first
        let index = try XCTUnwrap(panel.panels.firstIndex {
            ($0 as? ThemeDetailPanelViewController)?.themeID == target.id
        })
        recorder.writes.removeAll()
        panel.selectPanel(at: index)
        spin()
        XCTAssertEqual(recorder.writes, [SharedSettingKeys.activeThemeID])
        XCTAssertEqual(UserSettings.activeThemeID.value, target.id)
        // Choosing it again writes nothing more.
        panel.selectPanel(at: index)
        spin()
        XCTAssertEqual(recorder.writes, [SharedSettingKeys.activeThemeID])
    }

    /// 13.3 (a): a theme chosen in another app, through the shared
    /// preferences' change stamp, moves the open list's selection to it
    /// without reopening the panel, and following it writes nothing back.
    func test_13_3_a_selectionFollowsAThemeChosenInAnotherApp() {
        let panel = drawnPanel()
        let target = themes.second
        XCTAssertNotEqual(panel.selectedThemeID, target.id)
        recorder.writes.removeAll()
        chooseInAnotherProcess(target.id)
        XCTAssertTrue(wait { panel.selectedThemeID == target.id },
                      "the selection stayed on \(panel.selectedThemeID ?? "nil")")
        XCTAssertEqual(panel.listViewController.selectedItem.map { $0.title }, target.name)
        XCTAssertEqual(UserSettings.activeThemeID.value, target.id)
        XCTAssertEqual(recorder.writes, [], "following another app's choice wrote settings back")
    }

    /// 13.3 (b): the window still re-themes: the theme manager the app runs
    /// follows the shared change to the chosen theme.
    func test_13_3_b_theWindowStillRethemes() {
        let manager = ThemeManager(storage: UserSettingsThemeStorage(), appearanceDriver: nil)
        _ = drawnPanel()
        let target = themes.first
        chooseInAnotherProcess(target.id)
        XCTAssertTrue(wait { manager.currentTheme.id == target.id },
                      "the theme manager stayed on \(manager.currentTheme.name)")
    }

    /// 13.3: an id with no row leaves the selection where it was.
    func test_13_3_unknownThemeLeavesTheSelection() {
        let panel = drawnPanel()
        let before = panel.selectedThemeID
        chooseInAnotherProcess("no-such-theme-\(UUID().uuidString)")
        XCTAssertTrue(wait { UserSettings.activeThemeID.value.hasPrefix("no-such-theme") })
        spin()
        XCTAssertEqual(panel.selectedThemeID, before)
    }

    /// 13.3: a custom theme chosen in another app is followed, whether it was
    /// in the list when it opened or made in that app after.
    func test_13_3_aCustomThemeChosenInAnotherAppIsFollowed() {
        let store = ThemeStore(storage: UserSettingsThemeStorage())
        let early = store.addNewTheme(basedOn: themes.first)
        let panel = drawnPanel()
        recorder.writes.removeAll()
        chooseInAnotherProcess(early.id)
        XCTAssertTrue(wait { panel.selectedThemeID == early.id },
                      "the selection stayed on \(panel.selectedThemeID ?? "nil")")

        // Made in "another app" once the list is open: the rows are rebuilt.
        var late = themes.second
        late.id = "custom-\(UUID().uuidString)"
        late.name = "Made Elsewhere"
        // Straight to the suite's provider, past this process's store, as
        // another app's write arrives.
        settings.provider.set(store.customThemes + [late], for: UserSettings.customThemes)
        chooseInAnotherProcess(late.id)
        XCTAssertTrue(wait { panel.selectedThemeID == late.id },
                      "the selection stayed on \(panel.selectedThemeID ?? "nil")")
        XCTAssertEqual(recorder.writes, [], "following another app's choice wrote settings back")
    }

    /// 13.3: a Themes panel opened after another app's choice shows it.
    func test_13_3_aReopenedPanelShowsTheCurrentTheme() {
        let target = themes.second
        chooseInAnotherProcess(target.id)
        XCTAssertTrue(wait { UserSettings.activeThemeID.value == target.id })
        recorder.writes.removeAll()
        let panel = drawnPanel()
        XCTAssertEqual(panel.selectedThemeID, target.id)
        XCTAssertEqual(recorder.writes, [])
    }

    /// 13.6: with no theme stored at all, drawing the panel writes no
    /// default.
    func test_13_6_noStoredThemeDrawsWithoutWritingADefault() {
        settings.sharedPreferences.defaults.removeObject(forKey: SharedSettingKeys.activeThemeID)
        XCTAssertFalse(UserSettings.shared.contains(UserSettings.activeThemeID))
        recorder.writes.removeAll()
        _ = drawnPanel()
        XCTAssertEqual(recorder.writes, [])
        XCTAssertNil(settings.sharedPreferences.defaults.object(forKey: SharedSettingKeys.activeThemeID))
    }
}

/// A settings provider that passes everything to the one it wraps and
/// records the name of every key set or removed, in order.
@MainActor
final class RecordingSettingsProvider: SettingsStorageProvider {
    private let wrapped: SettingsStorageProvider
    var writes: [String] = []

    init(wrapping wrapped: SettingsStorageProvider) {
        self.wrapped = wrapped
    }

    func get<Value: ValueType>(_ key: any StorableSetting<Value>) -> Value { wrapped.get(key) }

    func set<Value: ValueType>(_ value: Value, for key: any StorableSetting<Value>) {
        writes.append(key.name)
        wrapped.set(value, for: key)
    }

    func remove<Value: ValueType>(_ key: any StorableSetting<Value>) {
        writes.append(key.name)
        wrapped.remove(key)
    }

    func contains<Value: ValueType>(_ key: any StorableSetting<Value>) -> Bool { wrapped.contains(key) }

    func keys(withPrefix prefix: String) -> [String] { wrapped.keys(withPrefix: prefix) }

    var changes: AnyPublisher<String, Never> { wrapped.changes }
}
