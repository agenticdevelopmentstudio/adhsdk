import XCTest
import AppKit
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// Which builder a new web browser window uses. A window asked for on Safari
/// by name (the browser tools' `open`) gets the host's Safari pane, so it
/// records its downloads and history like any other (contract
/// adbrowser-downloads, criterion 1.4: ADWeb hands every pane its download
/// history); the extension store keeps the bare pane.
@MainActor
final class WebBrowserWindowPaneBuilderTests: XCTestCase {

    private var savedMakePane: ((PaneStateStore, SettingsStore) -> WebBrowserPaneViewController)?
    private var savedMakeSafariPane: ((PaneStateStore, SettingsStore) -> SafariBrowserPaneViewController)?
    private var built: [String] = []

    override func setUp() async throws {
        savedMakePane = WebBrowserWindowController.makePane
        savedMakeSafariPane = WebBrowserWindowController.makeSafariPane
        built = []
    }

    override func tearDown() async throws {
        WebBrowserWindowController.makePane = savedMakePane
        WebBrowserWindowController.makeSafariPane = savedMakeSafariPane
    }

    private func settings() -> SettingsStore {
        UserSettings(with: InMemorySettingsStorageProvider(),
                     secureSettingsProvider: InMemorySecureSettingsStorageProvider())
    }

    private func installHooks() {
        WebBrowserWindowController.makePane = { [weak self] store, settings in
            self?.built.append("makePane")
            return SafariBrowserPaneViewController(store: store, settings: settings)
        }
        WebBrowserWindowController.makeSafariPane = { [weak self] store, settings in
            self?.built.append("makeSafariPane")
            return SafariBrowserPaneViewController(store: store, settings: settings)
        }
    }

    private func build(purpose: WebBrowserWindowController.Purpose, engine: BrowserEngineKind?) -> Bool {
        guard let builder = WebBrowserWindowController.paneBuilder(purpose: purpose, engine: engine) else {
            return false
        }
        _ = builder(EphemeralPaneStateStore(), settings())
        return true
    }

    func testAWindowAskedForOnSafariUsesTheHostsSafariPane() {
        installHooks()
        XCTAssertTrue(build(purpose: .browsing, engine: .safari))
        XCTAssertEqual(built, ["makeSafariPane"])
    }

    func testAWindowWithNoEngineNamedUsesMakePane() {
        installHooks()
        XCTAssertTrue(build(purpose: .browsing, engine: nil))
        XCTAssertEqual(built, ["makePane"])
    }

    func testWithNoSafariHookASafariWindowGetsTheBarePane() {
        installHooks()
        WebBrowserWindowController.makeSafariPane = nil
        XCTAssertTrue(build(purpose: .browsing, engine: .safari))
        XCTAssertEqual(built, [], "neither hook: the bare Safari pane")
    }

    func testTheSafariExtensionStoreKeepsTheBarePane() {
        installHooks()
        XCTAssertTrue(build(purpose: .safariExtensions, engine: nil))
        XCTAssertTrue(build(purpose: .safariExtensions, engine: .safari))
        XCTAssertEqual(built, [])
    }

    func testWithNoHostNothingOpensUnlessSafariIsNamed() {
        WebBrowserWindowController.makePane = nil
        WebBrowserWindowController.makeSafariPane = nil
        XCTAssertFalse(build(purpose: .browsing, engine: nil))
        XCTAssertTrue(build(purpose: .browsing, engine: .safari))
    }
}
