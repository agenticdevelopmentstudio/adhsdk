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
    func testEmptyOrBlankCustomTextSendsTheAppString() {
        let app = BrowserUserAgent.string(for: .app, custom: "", appToken: "ADWeb/1", safariVersion: "26.1")
        for text in ["", "   ", "\n"] {
            XCTAssertEqual(
                BrowserUserAgent.string(for: .custom, custom: text, appToken: "ADWeb/1", safariVersion: "26.1"),
                app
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

    // 1.1.2
    func testTheAppTokenIsTheBundlesNameAndVersion() {
        let token = BrowserUserAgent.appToken()
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        XCTAssertTrue(token.hasSuffix("/\(version)"))
    }

    // 1.2.2, 1.2.18
    func testAFreshStoreChoosesTheApp() {
        XCTAssertEqual(BrowserUserAgent.choice(in: makeStore()), .app)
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
}
