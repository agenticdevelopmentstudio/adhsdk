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
    var isLoading = false { didSet { if isLoading != oldValue { loading.send(isLoading) } } }
    private let loading = PassthroughSubject<Bool, Never>()
    var loadingChanges: AnyPublisher<Bool, Never> { loading.eraseToAnyPublisher() }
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

    private(set) var loads: [URL] = []
    func load(_ url: URL) { loads.append(url) }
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

    /// A load under way toward `url`, which WebKit names before it commits.
    func head(to url: URL) {
        isLoading = true
        self.url = url
        delegate?.browserEngineAddressDidChange(self)
    }

    /// The load under way ends with nothing told but this, as WebKit's does
    /// when it is stopped: the engine is back on `url`, the page it shows,
    /// and reports an address only when that is a change.
    func endLoad(on url: URL?) {
        let moved = url != self.url
        self.url = url
        isLoading = false
        if moved { delegate?.browserEngineAddressDidChange(self) }
    }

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
    private let pageC = URL(string: "https://c.example/")!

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

    // MARK: - A page the engine's history never held

    /// A pane restored with one tab that holds `pageA` and has held nothing else.
    private func paneRestoredOnPageA() throws -> WebBrowserPaneViewController {
        try makePane(storedTabs: StoredBrowserTabs(
            tabs: [StoredBrowserTab(url: pageA.absoluteString, title: "A", hadHistory: false)], selectedIndex: 0))
    }

    private func assertRefused(
        _ engine: ScriptedBrowserEngine, in pane: WebBrowserPaneViewController, line: UInt = #line
    ) {
        let count = pane.tabCount
        pane.browserEngineDidRequestClose(engine)
        XCTAssertFalse(engine.isTornDown, "its page closed the tab", line: line)
        XCTAssertEqual(pane.tabCount, count, line: line)
    }

    /// Relaunched offline, page A never loads and the person goes to page B:
    /// B is alone in the engine's history, but not in the tab's.
    func testANewAddressInARestoredTabWhosePageNeverLoadedIsRefused() throws {
        let pane = try paneRestoredOnPageA()
        pane.browserEngine(engines[0], didFailNavigationWith: URLError(.notConnectedToInternet))
        pane.load(pageB)
        engines[0].show(pageB, titled: "Bee")
        XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [true])
        assertRefused(engines[0], in: pane)
    }

    /// The same, with the app quit before page B loads either.
    func testANewAddressThatNeverLoadedIsStillRefusedAfterAnotherRelaunch() throws {
        let before = try makePane(storedTabs: twoStoredTabs)
        before.load(pageC)
        before.activateTab(engine: engines[1])
        XCTAssertEqual(storedTabs.tabs.map(\.url), [pageC.absoluteString, pageB.absoluteString])

        engines = []
        let after = try makePane()
        engines[0].show(pageC, titled: "Sea")
        assertRefused(engines[0], in: after)
    }

    func testAScriptLoadingAnotherPageIntoAWaitingTabIsRefused() throws {
        let pane = try makePane(storedTabs: twoStoredTabs)
        XCTAssertTrue(pane.load(pageC, inTab: pane.tabIDs[1]))
        engines[1].show(pageC, titled: "Sea")
        assertRefused(engines[1], in: pane)
    }

    /// An extension's `tabs.update` names the tab by its engine; the page it
    /// waited for does not come back over the new one.
    func testAnExtensionLoadingAnotherPageIntoAWaitingTabIsRefused() throws {
        let pane = try makePane(storedTabs: twoStoredTabs)
        pane.load(pageC, inTab: engines[1])
        engines[1].show(pageC, titled: "Sea")
        pane.activateTab(engine: engines[1])
        XCTAssertEqual(engines[1].loads, [pageC])
        assertRefused(engines[1], in: pane)
    }

    /// A rebuild moves the page on screen to an engine with no history.
    func testANewAddressBeforeARebuiltTabsPageLoadsIsRefused() throws {
        let pane = try paneRestoredOnPageA()
        engines[0].show(pageA, titled: "Ay")
        pane.rebuildEngine()
        pane.load(pageB)
        let front = try frontEngine(of: pane)
        front.show(pageB, titled: "Bee")
        assertRefused(front, in: pane)
    }

    /// The agent's navigation is one the tab was told to make, too.
    func testAnAgentsNewAddressInARestoredTabIsRefused() async throws {
        let pane = try paneRestoredOnPageA()
        _ = try? await pane.automation.open(pageB)
        XCTAssertEqual(engines[0].loads.last, pageB)
        engines[0].show(pageB, titled: "Bee")
        assertRefused(engines[0], in: pane)
    }

    private func assertItsPageMayCloseIt(
        _ pane: WebBrowserPaneViewController, line: UInt = #line
    ) throws {
        XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [false], line: line)
        let front = try frontEngine(of: pane)
        pane.browserEngineDidRequestClose(front)
        XCTAssertTrue(front.isTornDown, "its one page may close it", line: line)
    }

    /// Asking again for the page the tab holds, however its address is spelled.
    func testRetryingARestoredTabsOwnAddressIsNotANewPage() throws {
        let pane = try paneRestoredOnPageA()
        pane.browserEngine(engines[0], didFailNavigationWith: URLError(.notConnectedToInternet))
        pane.load(try XCTUnwrap(URL(string: "https://A.example")))
        engines[0].show(pageA, titled: "Ay")
        try assertItsPageMayCloseIt(pane)
    }

    func testARedirectOfARestoredTabsPageIsNotANewPage() throws {
        let pane = try paneRestoredOnPageA()
        engines[0].show(pageB, titled: "Bee")
        // And the page it led to is the one the tab holds from here on.
        pane.rebuildEngine()
        try frontEngine(of: pane).show(pageB, titled: "Bee")
        try assertItsPageMayCloseIt(pane)
    }

    /// A page that replaced its own address (`history.replaceState`) is the
    /// same page after a rebuild.
    func testAnAddressThePageReplacedIsNotANewPage() throws {
        let pane = try paneRestoredOnPageA()
        engines[0].show(pageA, titled: "Ay")
        engines[0].url = pageC
        pane.browserEngineAddressDidChange(engines[0])
        pane.rebuildEngine()
        try frontEngine(of: pane).show(pageC, titled: "Ay")
        try assertItsPageMayCloseIt(pane)
    }

    /// A mistyped first address never loaded, so the tab never held it.
    func testAFirstAddressThatNeverLoadedIsNotAPageTheTabHeld() throws {
        let pane = try makePane()
        pane.load(pageB)
        pane.browserEngine(engines[0], didFailNavigationWith: URLError(.cannotFindHost))
        pane.load(pageA)
        engines[0].show(pageA, titled: "Ay")
        try assertItsPageMayCloseIt(pane)
    }

    /// The tab's own page loading again after another address failed, or the
    /// other address leading back to it, is still the one page.
    func testTheTabsPageLoadingAgainAfterAnotherAddressFailedIsNotANewPage() throws {
        let pane = try paneRestoredOnPageA()
        engines[0].show(pageA, titled: "Ay")
        pane.load(pageB)
        pane.browserEngine(engines[0], didFailNavigationWith: URLError(.cannotFindHost))
        engines[0].show(pageA, titled: "Ay")
        try assertItsPageMayCloseIt(pane)
    }

    /// Nor is an address that failed, or became a download, while the tab
    /// went on holding its page.
    func testAnAddressThatNeverReplacedTheTabsPageIsNotANewPage() throws {
        let pane = try paneRestoredOnPageA()
        engines[0].show(pageA, titled: "Ay")
        pane.load(pageB)
        pane.browserEngine(engines[0], didFailNavigationWith: URLError(.cannotFindHost))
        pane.load(pageC)
        pane.browserEngine(engines[0], download: "start", host: "c.example")
        pane.browserEngineDidFinishNavigation(engines[0])
        try assertItsPageMayCloseIt(pane)
    }

    /// A load that ended without committing, stopped or failed, leaves nothing
    /// behind: what the tab's page does next is its own doing.
    func testAPageReplacingItsAddressAfterAnotherLoadEndedIsNotANewPage() throws {
        for error in [nil, URLError(.cannotFindHost)] {
            engines = []
            let pane = try paneRestoredOnPageA()
            engines[0].show(pageA, titled: "Ay")
            pane.load(pageB)
            engines[0].head(to: pageB)
            engines[0].endLoad(on: pageA)
            if let error { pane.browserEngine(engines[0], didFailNavigationWith: error) }
            engines[0].url = pageC
            pane.browserEngineAddressDidChange(engines[0])
            pane.browserEngineDidFinishNavigation(engines[0])
            XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [false])
            pane.rebuildEngine()
            try frontEngine(of: pane).show(pageC, titled: "Ay")
            try assertItsPageMayCloseIt(pane)
        }
    }

    /// The same, the page going on by `location.replace`.
    func testAPageReplacedByItselfAfterAnotherLoadEndedIsNotANewPage() throws {
        let pane = try paneRestoredOnPageA()
        engines[0].show(pageA, titled: "Ay")
        pane.load(pageB)
        engines[0].head(to: pageB)
        engines[0].endLoad(on: pageA)
        engines[0].show(pageC, titled: "Sea")
        try assertItsPageMayCloseIt(pane)
    }

    /// Stored while the other address was loading, and again when it stopped.
    func testAStoppedLoadIsStoredAsThePageTheTabHolds() throws {
        let pane = try paneRestoredOnPageA()
        engines[0].show(pageA, titled: "Ay")
        pane.load(pageB)
        engines[0].head(to: pageB)
        pane.browserEngineDidFinishNavigation(engines[0])
        XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [true])
        engines[0].endLoad(on: pageA)
        XCTAssertEqual(storedTabs.tabs.map(\.url), [pageA.absoluteString])
        try assertItsPageMayCloseIt(pane)
    }

    /// A page that replaced its own address while it was still loading, and
    /// never finished.
    func testAPageReplacingItsAddressBeforeItsLoadIsStoppedIsNotANewPage() throws {
        let pane = try paneRestoredOnPageA()
        engines[0].head(to: pageA)
        pane.browserEngineDidCommitNavigation(engines[0])
        engines[0].url = pageC
        pane.browserEngineAddressDidChange(engines[0])
        engines[0].endLoad(on: pageC)
        XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [false])
        pane.rebuildEngine()
        try frontEngine(of: pane).show(pageC, titled: "Ay")
        try assertItsPageMayCloseIt(pane)
    }

    /// Part way through a redirect of the tab's page, a rebuild cannot tell
    /// where it was going from a link the person followed, so it refuses.
    func testARebuildDuringARedirectOfTheTabsPageIsRefused() throws {
        let pane = try paneRestoredOnPageA()
        pane.load(pageA)
        engines[0].head(to: pageB)
        pane.rebuildEngine()
        let front = try frontEngine(of: pane)
        XCTAssertEqual(front.loads, [pageB])
        front.show(pageB, titled: "Bee")
        assertRefused(front, in: pane)
    }

    /// The tab's own page was asked for again, and the person followed a link
    /// of it before that load was done.
    func testARebuildOnTheWayToALinkWhileThePageLoadsAgainIsRefused() throws {
        let pane = try paneRestoredOnPageA()
        engines[0].show(pageA, titled: "Ay")
        pane.load(pageA)
        engines[0].head(to: pageC)
        pane.rebuildEngine()
        let front = try frontEngine(of: pane)
        front.show(pageC, titled: "Sea")
        assertRefused(front, in: pane)
    }

    /// The same, stored on its way to the link's page and then relaunched.
    func testALinkStoredWhileThePageLoadsAgainIsRefusedAfterARelaunch() throws {
        let before = try paneRestoredOnPageA()
        engines[0].show(pageA, titled: "Ay")
        before.load(pageA)
        engines[0].head(to: pageC)
        before.browserEngineDidFinishNavigation(engines[0])
        XCTAssertEqual(storedTabs.tabs.map(\.url), [pageC.absoluteString])
        XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [true])

        engines = []
        let after = try makePane()
        engines[0].show(pageC, titled: "Sea")
        assertRefused(engines[0], in: after)
    }

    /// The everyday case: once its load is done, a page that was redirected,
    /// or replaced its own address, is stored as the tab's one page, whatever
    /// was stored on the way there.
    func testAFinishedPageIsStoredAsTheOnePageWhereverItsLoadLed() throws {
        for redirected in [true, false] {
            engines = []
            let before = try paneRestoredOnPageA()
            before.load(pageA)
            engines[0].head(to: redirected ? pageC : pageA)
            before.browserEngineDidFinishNavigation(engines[0])
            before.browserEngineDidCommitNavigation(engines[0])
            engines[0].url = pageC
            before.browserEngineAddressDidChange(engines[0])
            engines[0].endLoad(on: pageC)
            XCTAssertEqual(storedTabs.tabs.map(\.url), [pageC.absoluteString])
            XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [false])

            engines = []
            let after = try makePane()
            engines[0].show(pageC, titled: "Sea")
            try assertItsPageMayCloseIt(after)
        }
    }

    /// A rebuild while the tab is on its way to another page, told to go there
    /// or following a link of its page's, whatever that page redirects to.
    func testARebuildOnTheWayToAnotherPageIsRefused() throws {
        for told in [true, false] {
            engines = []
            let pane = try paneRestoredOnPageA()
            engines[0].show(pageA, titled: "Ay")
            if told { pane.load(pageB) }
            engines[0].head(to: pageC)
            pane.rebuildEngine()
            let front = try frontEngine(of: pane)
            front.show(pageC, titled: "Sea")
            assertRefused(front, in: pane)
        }
    }

    /// WebKit reports the load a newer one replaced as ended after the newer
    /// one was asked for; the tab is still on its way to another page.
    func testAReplacedLoadsEndDoesNotHideTheNewOne() throws {
        let pane = try paneRestoredOnPageA()
        engines[0].show(pageA, titled: "Ay")
        pane.load(pageB)
        engines[0].head(to: pageB)
        pane.load(pageC)
        engines[0].endLoad(on: pageA)
        engines[0].head(to: pageC)
        pane.rebuildEngine()
        let front = try frontEngine(of: pane)
        front.show(pageC, titled: "Sea")
        assertRefused(front, in: pane)
    }

    // MARK: - A download in a tab whose page never loaded

    private var file: URL { URL(string: "https://a.example/report.zip")! }

    /// The load of `url` in `engine`, which shows no page, becomes a download.
    /// WebKit says so while it still names the file, and then names nothing;
    /// Chromium never names it.
    private func download(
        _ url: URL, in engine: ScriptedBrowserEngine, of pane: WebBrowserPaneViewController, named: Bool
    ) {
        if named { engine.head(to: url) }
        pane.browserEngine(engine, download: "start", host: "a.example")
        if named { engine.endLoad(on: nil) }
    }

    /// The tab goes back to the page it held, so the next one is its second.
    func testADownloadInAWaitingTabLeavesItOnThePageItHeld() throws {
        for named in [true, false] {
            engines = []
            let before = try makePane(storedTabs: StoredBrowserTabs(
                tabs: [StoredBrowserTab(url: pageB.absoluteString, title: "B", hadHistory: false),
                       StoredBrowserTab(url: pageA.absoluteString, title: "A", hadHistory: false)], selectedIndex: 0))
            XCTAssertTrue(before.load(file, inTab: before.tabIDs[1]))
            download(file, in: engines[1], of: before, named: named)
            XCTAssertEqual(storedTabs.tabs.map(\.url), [pageB.absoluteString, pageA.absoluteString])
            XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [false, false])

            engines = []
            let after = try makePane()
            XCTAssertTrue(after.load(pageC, inTab: after.tabIDs[1]))
            engines[1].show(pageC, titled: "Sea")
            assertRefused(engines[1], in: after)
        }
    }

    /// In front, the pane's own address follows, and so does a rebuild.
    func testADownloadInTheFrontTabLeavesThePaneOnThePageItHeld() throws {
        for named in [true, false] {
            engines = []
            let pane = try paneRestoredOnPageA()
            pane.load(file)
            store.setPaneStateValue(file.absoluteString, forKey: WebBrowserPaneViewController.addressKey)
            download(file, in: engines[0], of: pane, named: named)
            XCTAssertEqual(storedTabs.tabs.map(\.url), [pageA.absoluteString])
            XCTAssertEqual(
                store.paneStateValue(forKey: WebBrowserPaneViewController.addressKey), pageA.absoluteString)
            pane.rebuildEngine()
            XCTAssertEqual(try frontEngine(of: pane).loads, [pageA])
        }
    }

    /// The held address is itself the download now: a relaunch must not fetch
    /// it again, and the tab, left blank, did hold it.
    func testAHeldAddressThatBecomesADownloadLeavesANavigatedBlankTab() throws {
        for named in [true, false] {
            engines = []
            let before = try makePane(storedTabs: StoredBrowserTabs(
                tabs: [StoredBrowserTab(url: pageB.absoluteString, title: "B", hadHistory: false),
                       StoredBrowserTab(url: pageA.absoluteString, title: "A", hadHistory: false)], selectedIndex: 0))
            XCTAssertTrue(before.load(pageA, inTab: before.tabIDs[1]))
            download(pageA, in: engines[1], of: before, named: named)
            XCTAssertEqual(storedTabs.tabs.map(\.url), [pageB.absoluteString, nil])
            XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [false, true])
        }
    }

    /// A tab kept blank holds no page to go back to.
    func testADownloadInTheTabKeptBlankLeavesItBlank() throws {
        let pane = try paneRestoredOnPageA()
        engines[0].show(pageA, titled: "Ay")
        pane.closeActiveTab()
        engines[0].url = WebBrowserPaneViewController.blankPage
        pane.browserEngineDidCommitNavigation(engines[0])
        pane.load(file)
        pane.browserEngine(engines[0], download: "start", host: "a.example")
        XCTAssertEqual(storedTabs.tabs.map(\.url), [nil])
        XCTAssertEqual(storedTabs.tabs.map(\.hadHistory), [false])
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
