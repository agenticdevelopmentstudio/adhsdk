import Combine
import XCTest
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// The user agent each choice sends (contract adweb-fixes-and-developer-mode,
/// phase 1, criteria 1.1 and 1.2).
@MainActor
final class BrowserUserAgentTests: XCTestCase {

    private let prefix = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)"

    private func makeStore() -> SettingsStore {
        SettingsStore(
            with: UserDefaultsSettingsStorageProvider(
                defaults: UserDefaults(suiteName: "BrowserUserAgentTests-\(UUID().uuidString)")!
            )
        )
    }

    // 1.1.1, 1.1.5
    func testTheAppStringPutsTheTokenBeforeVersion() {
        XCTAssertEqual(
            BrowserUserAgent.string(for: .app, custom: "", appToken: "ADWeb/1.2.3", safariVersion: "26.1"),
            "\(prefix) ADWeb/1.2.3 Version/26.1 Safari/605.1.15"
        )
    }

    // 1.2.4
    func testTheSafariStringLeavesTheTokenOut() {
        XCTAssertEqual(
            BrowserUserAgent.string(for: .safari, custom: "", appToken: "ADWeb/1.2.3", safariVersion: "26.1"),
            "\(prefix) Version/26.1 Safari/605.1.15"
        )
    }

    // 1.2.10
    func testCustomTextIsSentAsTyped() {
        let typed = "  My Agent/1.0 (é) "
        XCTAssertEqual(
            BrowserUserAgent.string(for: .custom, custom: typed, appToken: "ADWeb/1", safariVersion: "26.1"),
            typed
        )
    }

    // 1.2.11, 1.2.12
    func testEmptyOrBlankCustomTextSendsSafarisString() {
        let safari = BrowserUserAgent.string(for: .safari, custom: "", appToken: "ADWeb/1", safariVersion: "26.1")
        for text in ["", "   ", "\n"] {
            XCTAssertEqual(
                BrowserUserAgent.string(for: .custom, custom: text, appToken: "ADWeb/1", safariVersion: "26.1"),
                safari
            )
        }
    }

    // 1.1.9
    func testNoSafariVersionLeavesTheVersionTokenOut() {
        XCTAssertEqual(
            BrowserUserAgent.string(for: .app, custom: "", appToken: "ADWeb/1", safariVersion: nil),
            "\(prefix) ADWeb/1 Safari/605.1.15"
        )
    }

    // 1.1.3
    func testSafariVersionIsReadFromTheInfoPlist() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).plist")
        let data = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleShortVersionString": "99.9"], format: .xml, options: 0
        )
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(BrowserUserAgent.safariVersion(infoPlist: url), "99.9")
        XCTAssertNil(BrowserUserAgent.safariVersion(infoPlist: url.appendingPathExtension("missing")))
    }

    // The cryptex fallback: a path that cannot be read gives way to the next.
    func testSafariVersionFallsBackToTheNextInfoPlist() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).plist")
        let data = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleShortVersionString": "26.2"], format: .xml, options: 0
        )
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let missing = url.appendingPathExtension("missing")
        XCTAssertEqual(BrowserUserAgent.safariVersion(infoPlists: [missing, url]), "26.2")
        XCTAssertNil(BrowserUserAgent.safariVersion(infoPlists: [missing]))
        XCTAssertEqual(BrowserUserAgent.safariInfoPlists.last?.path,
                       "/System/Cryptexes/App/System/Applications/Safari.app/Contents/Info.plist")
    }

    // 1.1.2
    func testTheAppTokenIsTheBundlesNameAndVersion() {
        let token = BrowserUserAgent.appToken()
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        XCTAssertTrue(token.hasSuffix("/\(version)"))
    }

    // 1.2.2, 1.2.18
    func testAFreshStoreChoosesSafari() {
        XCTAssertEqual(BrowserUserAgent.choice(in: makeStore()), .safari)
    }

    // 1.2.17
    func testALegacyCustomStringReadsAsCustom() {
        let store = makeStore()
        store.set("Legacy/1.0", for: UserSettings.browserCustomUserAgent)
        XCTAssertEqual(BrowserUserAgent.choice(in: store), .custom)
        XCTAssertEqual(BrowserUserAgent.current(in: store), "Legacy/1.0")
    }

    // 1.2.19
    func testAStoredChoiceWinsOverLingeringCustomText() {
        let store = makeStore()
        store.set("Legacy/1.0", for: UserSettings.browserCustomUserAgent)
        store.set(BrowserUserAgentChoice.app, for: UserSettings.browserUserAgentChoice)
        XCTAssertEqual(BrowserUserAgent.choice(in: store), .app)
        XCTAssertNil(BrowserUserAgent.customOverride(in: store))
    }

    // 1.2.13, 1.2.14: a pane reads through its layer to the Settings
    // window's choice, whose store its layer's `contains` does not answer for.
    func testAPaneLayerSeesTheGlobalChoice() {
        let global = makeStore()
        let pane = LayeredSettingsStore(overrides: InMemorySettingsStorageProvider(), fallback: global)
        global.set("Leftover/1", for: UserSettings.browserCustomUserAgent)
        global.set(BrowserUserAgentChoice.safari, for: UserSettings.browserUserAgentChoice)
        XCTAssertEqual(BrowserUserAgent.choice(in: pane), .safari)
        pane.set(BrowserUserAgentChoice.custom, for: UserSettings.browserUserAgentChoice)
        XCTAssertEqual(BrowserUserAgent.choice(in: pane), .custom)
        XCTAssertEqual(BrowserUserAgent.current(in: pane), "Leftover/1")
    }

    // A pane that kept its own custom string from before the picker gets
    // its own Custom choice once, so it still sends that string after the
    // Settings window stores a choice; reverting that choice later in the
    // pane's sheet makes it follow the global choice, and is never undone.
    func testAPanesPrePickerCustomTextIsAdoptedOnce() {
        let global = makeStore()
        let state = EphemeralPaneStateStore()
        let old = LayeredSettingsStore(overrides: PaneStateSettingsStorageProvider(store: state), fallback: global)
        old.set("PaneAgent/2", for: UserSettings.browserCustomUserAgent)
        global.set(BrowserUserAgentChoice.app, for: UserSettings.browserUserAgentChoice)

        let pane = ComposableTabsViewRegistry.paneSettings(over: state, fallback: global)
        XCTAssertEqual(BrowserUserAgent.choice(in: pane), .custom)
        XCTAssertEqual(BrowserUserAgent.current(in: pane), "PaneAgent/2")

        (pane as? LayeredSettingsStore)?.removeOverride(UserSettings.browserUserAgentChoice)
        let reopened = ComposableTabsViewRegistry.paneSettings(over: state, fallback: global)
        XCTAssertEqual(BrowserUserAgent.choice(in: reopened), .app)  // the global choice
    }

    // Text a pane overrides while the global choice is Custom follows a later
    // global choice: only a pre-picker string is adopted.
    func testAPanesCustomTextFollowsALaterGlobalChoice() {
        let global = makeStore()
        global.set(BrowserUserAgentChoice.custom, for: UserSettings.browserUserAgentChoice)
        let pane = ComposableTabsViewRegistry.paneSettings(over: EphemeralPaneStateStore(), fallback: global)
        pane.set("Typed/1", for: UserSettings.browserCustomUserAgent)
        XCTAssertEqual(BrowserUserAgent.current(in: pane), "Typed/1")
        global.set(BrowserUserAgentChoice.safari, for: UserSettings.browserUserAgentChoice)
        XCTAssertEqual(BrowserUserAgent.choice(in: pane), .safari)
    }

    // With no choice stored globally, reverting a pane's adopted Custom choice
    // still makes it follow the global setting: its own text is not read.
    func testARevertedAdoptedChoiceFollowsAGlobalStoreWithNoChoice() {
        let global = makeStore()
        let state = EphemeralPaneStateStore()
        let old = LayeredSettingsStore(overrides: PaneStateSettingsStorageProvider(store: state), fallback: global)
        old.set("PaneAgent/2", for: UserSettings.browserCustomUserAgent)
        let pane = ComposableTabsViewRegistry.paneSettings(over: state, fallback: global)
        XCTAssertEqual(BrowserUserAgent.choice(in: pane), .custom)
        (pane as? LayeredSettingsStore)?.removeOverride(UserSettings.browserUserAgentChoice)
        XCTAssertEqual(BrowserUserAgent.choice(in: pane), .safari)
        global.set("Global/1", for: UserSettings.browserCustomUserAgent)
        XCTAssertEqual(BrowserUserAgent.choice(in: pane), .custom)
    }

    // A pane's custom-text override hides the global text from its own
    // changes, but the global text decides while no choice is stored, so the
    // engines' change stream carries it.
    func testSettingChangesCarryTheGlobalCustomTextUnderAPaneOverride() {
        let global = makeStore()
        let state = EphemeralPaneStateStore()
        let pane = LayeredSettingsStore(overrides: PaneStateSettingsStorageProvider(store: state), fallback: global)
        pane.set("Pane/1", for: UserSettings.browserCustomUserAgent)
        var seen: [String] = []
        let subscription = BrowserUserAgent.settingChanges(of: pane).sink { seen.append($0) }
        global.set("Global/1", for: UserSettings.browserCustomUserAgent)
        XCTAssertEqual(seen, [UserSettings.browserCustomUserAgent.name])
        subscription.cancel()
    }
}
