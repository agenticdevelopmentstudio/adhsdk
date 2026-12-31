import AppKit
import Combine
import XCTest
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// An engine that loads nothing: the test sets its page and title and tells
/// the pane what happened, as a real engine's callbacks would.
@MainActor
private final class ScriptedBrowserEngine: BrowserEngine {
    weak var delegate: BrowserEngineDelegate?
    var url: URL?
    var title: String?
    var isLoading = false
    var loadingChanges: AnyPublisher<Bool, Never> { Just(false).eraseToAnyPublisher() }
    let view = NSView()
    var viewportSize: CGSize { .zero }
    var canGoBack = false
    var canGoForward = false
    let consoleLog: BrowserConsoleLog
    var inputGate = BrowserInputGate.open
    var onInputDecision: ((BrowserInputChannel, String, Bool, Bool, String) -> Void)?
    var isActivationShieldActive = false
    var heldLoadURL: URL?
    private(set) var isTornDown = false

    init(consoleLog: BrowserConsoleLog) { self.consoleLog = consoleLog }

    func load(_ url: URL) {}
    func goBack() {}
    func goForward() {}
    func reload() {}
    func stopLoading() {}
    func teardown() { isTornDown = true }
    func setActivationShieldActive(_ active: Bool) { isActivationShieldActive = active }
    private(set) var hidesImages = false
    func setHidesImages(_ hides: Bool) { hidesImages = hides }
    private(set) var pageWordFilter: TextSubstitutionFilter?
    func setPageWordFilter(_ filter: TextSubstitutionFilter?) { pageWordFilter = filter }
    func applyCookiePolicy(acceptsCookies: Bool) {}
    func installAutomationRuntime() async throws {}
    func callAsyncFunction(body: String, arguments: [String: Any], world: BrowserScriptWorld) async throws -> Any? {
        nil
    }
    func snapshot(cssRect: CGRect?) async throws -> CGImage { throw CancellationError() }
    func nativeClick(atViewportX viewportX: Double, viewportY: Double) async throws {}

    /// The page `url`, titled `title`, committed and finished.
    func show(_ url: URL, titled title: String) {
        self.url = url
        self.title = title
        delegate?.browserEngineDidCommitNavigation(self)
        delegate?.browserEngineTitleDidChange(self)
        delegate?.browserEngineDidFinishNavigation(self)
    }
}

@MainActor
final class BrowserPaneTabTests: XCTestCase {
    private var engines: [ScriptedBrowserEngine] = []
    private var store: EphemeralPaneStateStore!

    override func setUp() async throws {
        try await super.setUp()
        engines = []
        store = EphemeralPaneStateStore()
    }

    private func makePane(storedTabs: StoredBrowserTabs? = nil) throws -> WebBrowserPaneViewController {
        if let storedTabs {
            let json = try XCTUnwrap(String(data: JSONEncoder().encode(storedTabs), encoding: .utf8))
            store.setPaneStateValue(json, forKey: WebBrowserPaneViewController.tabsKey)
        }
        let pane = WebBrowserPaneViewController(
            makeEngine: { [unowned self] configuration in
                let made = ScriptedBrowserEngine(consoleLog: configuration.consoleLog)
                engines.append(made)
                return made
            },
            engineKind: .safari,
            minimizedSymbol: "safari",
            store: store,
            settings: UserSettings(
                with: InMemorySettingsStorageProvider(),
                secureSettingsProvider: InMemorySecureSettingsStorageProvider()),
            history: nil,
            homeURL: WebBrowserPaneViewController.blankPage
        )
        _ = pane.view
        return pane
    }

    private var storedTabs: StoredBrowserTabs { WebBrowserPaneViewController.readStoredTabs(from: store) }

    private func frontEngine(of pane: WebBrowserPaneViewController) throws -> ScriptedBrowserEngine {
        try XCTUnwrap(pane.engine as? ScriptedBrowserEngine)
    }

    private let pageA = URL(string: "https://a.example/")!
    private let pageB = URL(string: "https://b.example/")!

    private var twoStoredTabs: StoredBrowserTabs {
        StoredBrowserTabs(
            tabs: [StoredBrowserTab(url: pageA.absoluteString, title: "A", hadHistory: false),
                   StoredBrowserTab(url: pageB.absoluteString, title: "B", hadHistory: false)],
            selectedIndex: 0)
    }

    // MARK: - A tab keeps its id across launches

    /// The tab strip's `tab-bar.select.<id>` and `tab-bar.close.<id>` carry the
    /// tab's id, so a restored tab must come back with the id it was stored under.
    func testARestoredTabKeepsTheIdItWasStoredUnder() throws {
        let idA = UUID(), idB = UUID()
        let pane = try makePane(storedTabs: StoredBrowserTabs(
            tabs: [StoredBrowserTab(url: pageA.absoluteString, title: "A", id: idA),
                   StoredBrowserTab(url: pageB.absoluteString, title: "B", id: idB)],
            selectedIndex: 0))
        XCTAssertEqual(pane.tabStrip.tabs(on: pane.tabStrip.primaryEdge).map(\.id), [idA, idB])
    }

    func testTheStoredListRecordsEachTabsId() throws {
        let pane = try makePane(storedTabs: twoStoredTabs)
        engines[0].show(pageA, titled: "Ay")
        let ids = pane.tabStrip.tabs(on: pane.tabStrip.primaryEdge).map(\.id)
        XCTAssertEqual(storedTabs.tabs.map(\.id), ids)
        XCTAssertEqual(Set(ids).count, 2)
    }

    /// A pane whose store keeps nothing (a web browser window's) names its tabs
    /// by their order of opening, so its strip's identifiers are the same on
    /// every launch; a closed tab's number is never given out again.
    func testAPaneThatKeepsNothingKeysItsTabsByOrderOfOpening() throws {
        let pane = try makePane(storedTabs: twoStoredTabs)
        XCTAssertEqual(pane.tabStrip.tabs(on: pane.tabStrip.primaryEdge).map(\.accessibilityScope),
                       ["browser-tab.1", "browser-tab.2"])
    }

    func testAPaneWhoseStoreKeepsItsTabsKeysThemByTheirStoredId() {
        XCTAssertNil(WebBrowserPaneViewController.tabKey(ordinal: 1, in: KeepingPaneStateStore()))
        XCTAssertEqual(WebBrowserPaneViewController.tabKey(ordinal: 3, in: EphemeralPaneStateStore()),
                       "browser-tab.3")
    }

    // MARK: - A rebuild keeps every tab's name

    func testARebuildKeepsTheNameOfATabBehindTheFrontOne() throws {
        let pane = try makePane(storedTabs: twoStoredTabs)
        XCTAssertEqual(engines.count, 2)
        // Tab B has loaded its page once, which drops the name it was stored under.
        engines[1].show(pageB, titled: "Bee")
        engines[0].show(pageA, titled: "Ay")

        pane.rebuildEngine()
        XCTAssertEqual(engines.count, 4)
        // The front tab's new engine commits its page, which stores the tab list.
        try frontEngine(of: pane).show(pageA, titled: "Ay")

        XCTAssertEqual(storedTabs.tabs.map(\.title), ["Ay", "Bee"])
        XCTAssertEqual(storedTabs.tabs.map(\.url), [pageA.absoluteString, pageB.absoluteString])
    }

    func testARebuildKeepsTheStoredNameOfATabNeverBroughtForward() throws {
        let pane = try makePane(storedTabs: twoStoredTabs)
        engines[0].show(pageA, titled: "Ay")
        pane.rebuildEngine()
        try frontEngine(of: pane).show(pageA, titled: "Ay")
        XCTAssertEqual(storedTabs.tabs.map(\.title), ["Ay", "B"])
    }

    // MARK: - A tab the person navigated is not its page's to close

    func testAPageInATabTheUserNavigatedCannotCloseIt() throws {
        let pane = try makePane(storedTabs: StoredBrowserTabs(
            tabs: [StoredBrowserTab(url: pageA.absoluteString, title: "A", hadHistory: false)], selectedIndex: 0))
        let front = try frontEngine(of: pane)
        front.show(pageA, titled: "Ay")
        front.canGoBack = true

        pane.browserEngineDidRequestClose(front)

        XCTAssertFalse(front.isTornDown)
        XCTAssertTrue(pane.engine === front)
        XCTAssertEqual(storedTabs.tabs.map(\.url), [pageA.absoluteString])
        XCTAssertEqual(storedTabs.tabs.map(\.title), ["Ay"])
    }

    func testAPageCannotCloseATabBehindTheFrontOneThatTheUserNavigated() throws {
        let pane = try makePane(storedTabs: twoStoredTabs)
        engines[0].show(pageA, titled: "Ay")
        engines[1].show(pageB, titled: "Bee")
        engines[1].canGoBack = true
        pane.browserEngineDidRequestClose(engines[1])
        XCTAssertFalse(engines[1].isTornDown)
        XCTAssertEqual(storedTabs.tabs.count, 2)
    }

    // MARK: - The close rule across a relaunch

    /// The history is stored when it changes, with no save of any other kind
    /// after it, for a tab in front and one behind.
    func testANavigatedTabIsStillRefusedAfterARelaunch() throws {
        let before = try makePane(storedTabs: twoStoredTabs)
        engines[0].show(pageA, titled: "Ay")
        engines[1].show(pageB, titled: "Bee")
        XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [false, false])
        for engine in engines {
            engine.canGoBack = true
            before.browserEngineHistoryDidChange(engine)
        }
        XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [true, true])

        engines = []
        let after = try makePane()
        XCTAssertEqual(engines.count, 2)
        engines[0].show(pageA, titled: "Ay")
        engines[1].show(pageB, titled: "Bee")
        after.browserEngineDidRequestClose(engines[1])
        after.browserEngineDidRequestClose(engines[0])
        XCTAssertFalse(engines[0].isTornDown)
        XCTAssertFalse(engines[1].isTornDown)
        XCTAssertEqual(storedTabs.tabs.map(\.url), [pageA.absoluteString, pageB.absoluteString])
        XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [true, true], "and after the launch after that")
    }

    func testASinglePageTabMayStillCloseAfterARelaunch() throws {
        _ = try makePane(storedTabs: twoStoredTabs)
        engines[0].show(pageA, titled: "Ay")
        engines[1].show(pageB, titled: "Bee")

        engines = []
        let after = try makePane()
        engines[1].show(pageB, titled: "Bee")
        after.browserEngineDidRequestClose(engines[1])
        XCTAssertTrue(engines[1].isTornDown)
        XCTAssertEqual(storedTabs.tabs.map(\.url), [pageA.absoluteString])
    }

    /// A list stored before tabs kept their history still restores every tab,
    /// and its pages may not close them.
    func testAnOldTabListDecodesAndItsTabsAreRefused() throws {
        let id = UUID()
        store.setPaneStateValue(
            #"{"tabs":[{"url":"https://a.example/","title":"A","id":"\#(id.uuidString)"},"#
                + #"{"url":"https://b.example/"}],"selectedIndex":1}"#,
            forKey: WebBrowserPaneViewController.tabsKey)
        XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [nil, nil])
        let pane = try makePane()
        XCTAssertEqual(pane.tabIDs.first, id)
        XCTAssertTrue(pane.engine === engines[1])
        engines[1].show(pageB, titled: "Bee")
        pane.browserEngineDidRequestClose(engines[1])
        XCTAssertFalse(engines[1].isTornDown)
        XCTAssertEqual(storedTabs.tabs.map(\.url), [pageA.absoluteString, pageB.absoluteString])
        XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [true, true])
    }

    /// A pane stored before tabs kept only its address.
    func testAPaneStoredBeforeTabsIsRefusedToo() throws {
        store.setPaneStateValue(pageA.absoluteString, forKey: WebBrowserPaneViewController.addressKey)
        let pane = try makePane()
        engines[0].show(pageA, titled: "Ay")
        pane.browserEngineDidRequestClose(engines[0])
        XCTAssertFalse(engines[0].isTornDown)
        XCTAssertEqual(storedTabs.tabs.map(\.url), [pageA.absoluteString])
    }

    /// The new key does not stop the tab list's earlier shape from reading it.
    func testAnOlderBuildStillReadsTheNewTabList() throws {
        struct OldTab: Codable { var url: String?; var title: String?; var id: UUID? }
        struct OldTabs: Codable { var tabs: [OldTab]; var selectedIndex: Int }
        let data = try JSONEncoder().encode(twoStoredTabs)
        XCTAssertEqual(try JSONDecoder().decode(OldTabs.self, from: data).tabs.map(\.url),
                       [pageA.absoluteString, pageB.absoluteString])
    }

    /// The last tab, closed, is a blank one of the pane's own that starts over,
    /// in what is stored too.
    func testATabThatBecomesThePanesOwnStartsOver() throws {
        let before = try makePane(storedTabs: StoredBrowserTabs(
            tabs: [StoredBrowserTab(url: pageA.absoluteString, title: "A", hadHistory: true)], selectedIndex: 0))
        engines[0].show(pageA, titled: "Ay")
        XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [true])
        before.closeActiveTab()
        XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [false])

        engines = []
        let after = try makePane()
        engines[0].show(pageB, titled: "Bee")
        after.browserEngineDidRequestClose(engines[0])
        XCTAssertTrue(engines[0].isTornDown, "its one page may close it")
    }

    /// A pane with a popup tab in front that has been through two pages.
    private func paneWithANavigatedPopup() throws -> WebBrowserPaneViewController {
        let pane = try makePane(storedTabs: StoredBrowserTabs(
            tabs: [StoredBrowserTab(url: pageA.absoluteString, title: "A", hadHistory: false)], selectedIndex: 0))
        engines[0].show(pageA, titled: "Ay")
        let popup = ScriptedBrowserEngine(consoleLog: BrowserConsoleLog())
        XCTAssertTrue(pane.browserEngine(engines[0], didOpenPopup: popup))
        popup.show(pageB, titled: "Sign in")
        popup.canGoBack = true
        pane.browserEngineHistoryDidChange(popup)
        return pane
    }

    func testARestoredPopupTabIsThePanesOwn() throws {
        _ = try paneWithANavigatedPopup()
        engines = []
        let after = try makePane()
        let front = try frontEngine(of: after)
        front.show(pageB, titled: "Sign in")
        after.browserEngineDidRequestClose(front)
        XCTAssertFalse(front.isTornDown)
        XCTAssertEqual(storedTabs.tabs.count, 2)
    }

    func testARebuiltPopupTabIsThePanesOwn() throws {
        let pane = try paneWithANavigatedPopup()
        pane.rebuildEngine()
        let front = try frontEngine(of: pane)
        front.show(pageB, titled: "Sign in")
        pane.browserEngineDidRequestClose(front)
        XCTAssertFalse(front.isTornDown)
        XCTAssertEqual(storedTabs.tabs.count, 2)
    }

    func testEachCloseRequestIsLoggedWithItsHost() throws {
        let pane = try makePane(storedTabs: twoStoredTabs)
        engines[0].show(pageA, titled: "Ay")
        engines[0].canGoBack = true
        engines[1].show(pageB, titled: "Bee")
        pane.browserEngineDidRequestClose(engines[0])
        pane.browserEngineDidRequestClose(engines[1])
        let closes = pane.eventLog.entries.filter { $0.event.hasPrefix("close") }
        XCTAssertEqual(closes.map(\.event), ["close-refused", "close"])
        XCTAssertEqual(closes.map(\.channel), ["navigation", "navigation"])
        XCTAssertEqual(closes.map(\.detail), ["a.example", "b.example"])
    }

    func testAPopupClosesItselfAndItsOpenerComesForward() throws {
        let pane = try makePane(storedTabs: StoredBrowserTabs(
            tabs: [StoredBrowserTab(url: pageA.absoluteString, title: "A")], selectedIndex: 0))
        let opener = try frontEngine(of: pane)
        opener.show(pageA, titled: "Ay")
        let popup = ScriptedBrowserEngine(consoleLog: BrowserConsoleLog())
        XCTAssertTrue(pane.browserEngine(opener, didOpenPopup: popup))
        XCTAssertTrue(pane.engine === popup)
        popup.show(pageB, titled: "Sign in")
        XCTAssertEqual(storedTabs.tabs.count, 2)

        pane.browserEngineDidRequestClose(popup)

        XCTAssertTrue(popup.isTornDown)
        XCTAssertTrue(pane.engine === opener)
        XCTAssertEqual(storedTabs.tabs.map(\.url), [pageA.absoluteString])
    }
}

/// A store that says it keeps what it is given, as a project window's does.
@MainActor
private final class KeepingPaneStateStore: PaneStateStore {
    private var values: [String: String] = [:]
    func paneStateValue(forKey key: String) -> String? { values[key] }
    func setPaneStateValue(_ value: String?, forKey key: String) { values[key] = value }
}
