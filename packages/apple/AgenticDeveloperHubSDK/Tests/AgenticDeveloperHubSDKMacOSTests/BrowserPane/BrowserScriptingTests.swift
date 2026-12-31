import AppKit
import XCTest
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKUI
@testable import AgenticDeveloperHubSDKMacOS

/// applescript-read-write 6.1 and 6.2: the web browser's dictionary, tested
/// at the layer its commands call (`BrowserScripting`'s collections over
/// `BrowserScripting.Sources`), not through Cocoa Scripting itself.
@MainActor
final class BrowserScriptingTests: XCTestCase {

    // MARK: - Fakes

    /// A history store in memory, newest first, that a test can make fail.
    private final class FakeHistory: BrowserHistoryStoring, @unchecked Sendable {
        private let lock = NSLock()
        private var visits: [BrowserVisit] = []
        private var nextID: Int64 = 1
        var failure: (any Error)?

        @discardableResult
        func record(_ url: URL, title: String, at date: Date) async throws -> Int64 {
            return lock.withLock {
                let id = nextID
                nextID += 1
                visits.insert(BrowserVisit(id: id, url: url, title: title, visitedAt: date), at: 0)
                return id
            }
        }
        func updateTitle(ofVisit id: Int64, to title: String) async throws {}
        func remove(visit id: Int64) async throws {
            lock.withLock {
                visits.removeAll { $0.id == id }
            }
        }
        func removeVisits(before cutoff: Date) async throws {}
        func removeAll() async throws {
            lock.withLock {
                visits.removeAll()
            }
        }
        func recent(limit: Int, before: BrowserVisit?, excludingLocalFiles: Bool) async throws -> [BrowserVisit] {
            return try lock.withLock {
                if let failure { throw failure }
                let start = before.flatMap { last in visits.firstIndex { $0.id == last.id }.map { $0 + 1 } } ?? 0
                return Array(visits.dropFirst(start).prefix(limit))
            }
        }
        func search(_ text: String, limit: Int, excludingLocalFiles: Bool) async throws -> [BrowserVisit] { [] }
        func count() async throws -> Int {
            return lock.withLock {
                return visits.count
            }
        }
    }

    /// A hidden-items store in memory.
    private final class FakeHidden: BrowserHiddenItemsStoring, @unchecked Sendable {
        private let lock = NSLock()
        private var rows: [BrowserHiddenItem] = []
        private var nextID: Int64 = 1
        var refusesAdd = false

        var all: [BrowserHiddenItem] {
            return lock.withLock {
                return rows
            }
        }
        func items(list: BrowserHiddenItemList, for url: URL?) async throws -> [BrowserHiddenItem] {
            try await allItems(list: list)
        }
        func allItems(list: BrowserHiddenItemList) async throws -> [BrowserHiddenItem] {
            return lock.withLock {
                return rows.filter { $0.list == list }
            }
        }
        func enabledSelectors(list: BrowserHiddenItemList, for url: URL?) async throws -> [String] { [] }
        func isSiteSwitchOn(list: BrowserHiddenItemList, site: String) async throws -> Bool { true }
        func add(_ item: BrowserHiddenItem) async throws -> BrowserHiddenItem {
            if refusesAdd { throw CocoaError(.fileWriteNoPermission) }
            return lock.withLock {
                var stored = item
                stored.id = nextID
                nextID += 1
                rows.append(stored)
                return stored
            }
        }
        func setEnabled(_ id: Int64, _ isOn: Bool) async throws {
            lock.withLock {
                if let index = rows.firstIndex(where: { $0.id == id }) { rows[index].enabled = isOn }
            }
        }
        func remove(_ id: Int64) async throws {
            lock.withLock {
                rows.removeAll { $0.id == id }
            }
        }
        func setSiteSwitch(list: BrowserHiddenItemList, site: String, on isOn: Bool) async throws {}
    }

    /// An extension library holding what a test gives it.
    private final class FakeLibrary: ScriptableExtensionLibrary {
        var installed: [BrowserExtension]
        var refusesEnable = false
        var refusesRemove = false
        init(_ installed: [BrowserExtension]) { self.installed = installed }

        func scriptableExtensions() -> [BrowserExtension] { installed }
        func setScriptableExtension(_ id: String, enabled: Bool) throws {
            if refusesEnable { throw CocoaError(.featureUnsupported) }
            guard let index = installed.firstIndex(where: { $0.id == id }) else { return }
            let old = installed[index]
            installed[index] = BrowserExtension(
                id: old.id, name: old.name, version: old.version, summary: old.summary, isEnabled: enabled,
                isFromWebStore: old.isFromWebStore, iconPNG: nil, optionsURL: nil)
        }
        func removeScriptableExtension(_ id: String) async throws {
            if refusesRemove { throw CocoaError(.fileWriteNoPermission) }
            installed.removeAll { $0.id == id }
        }
    }

    private static func ext(_ id: String, enabled: Bool = true) -> BrowserExtension {
        BrowserExtension(id: id, name: "Ext \(id)", version: "1.0", summary: "A test extension",
                         isEnabled: enabled, isFromWebStore: true, iconPNG: nil, optionsURL: nil)
    }

    private var saved = BrowserScripting.Sources()
    private var history = FakeHistory()
    private var hidden = FakeHidden()
    private var library = FakeLibrary([])

    override func setUp() {
        super.setUp()
        saved = BrowserScripting.sources
        history = FakeHistory()
        hidden = FakeHidden()
        library = FakeLibrary([Self.ext("alpha"), Self.ext("beta", enabled: false)])
        let history = history, hidden = hidden, library = library
        BrowserScripting.sources = BrowserScripting.Sources(
            windows: { [] }, openWindow: { _ in nil },
            history: { history }, hiddenItems: { hidden }, extensions: { library })
        BrowserScripting.removing = []
    }

    override func tearDown() {
        BrowserScripting.sources = saved
        BrowserScripting.removing = []
        super.tearDown()
    }

    private func isFailure(_ error: any Error, file: StaticString = #filePath, line: UInt = #line) {
        guard case ScriptingError.failed = error else {
            return XCTFail("expected a failed ScriptingError, got \(error)", file: file, line: line)
        }
    }

    private func isUnsupported(_ error: any Error, file: StaticString = #filePath, line: UInt = #line) {
        guard case ScriptingError.unsupported = error else {
            return XCTFail("expected an unsupported ScriptingError, got \(error)", file: file, line: line)
        }
    }

    // MARK: - Addresses

    func testAFullURLIsTakenAsItIs() throws {
        let url = try BrowserScripting.validURL("https://example.com/a?b=c", className: "t", operation: "made")
        XCTAssertEqual(url.absoluteString, "https://example.com/a?b=c")
        XCTAssertEqual(try BrowserScripting.validURL("about:blank", className: "t", operation: "made").scheme, "about")
    }

    func testAHostLikeWordGetsHTTPS() throws {
        let url = try BrowserScripting.validURL("  example.com ", className: "t", operation: "made")
        XCTAssertEqual(url.absoluteString, "https://example.com")
    }

    func testWordsThatAreNoAddressAreRefused() {
        for text in ["", "not an address", "plainword"] {
            XCTAssertThrowsError(try BrowserScripting.validURL(text, className: "t", operation: "made"),
                                 "“\(text)”") { isFailure($0) }
        }
    }

    // MARK: - Page tool answers

    func testTheFirstRefOfAFindAnswer() {
        let answer = "e12 button \"Sign in\"\ne14 link \"Sign up\""
        XCTAssertEqual(BrowserPageTools.firstRef(in: answer), "e12")
        XCTAssertNil(BrowserPageTools.firstRef(in: "no element matches"))
        XCTAssertNil(BrowserPageTools.firstRef(in: "e button"))
    }

    func testTheGenerationOfASnapshot() {
        let snapshot = "url: https://example.com\ntitle: Example\ngeneration: 7\n\n- document:"
        XCTAssertEqual(BrowserPageTools.generation(in: snapshot), 7)
        XCTAssertNil(BrowserPageTools.generation(in: "url: x\ntitle: y"))
    }

    // MARK: - Bounded waits

    func testABoundedResultAnswersItsValue() throws {
        let result = ScriptBoundedResult { 42 }
        XCTAssertEqual(try result.value(className: "t", operation: "read"), 42)
        // A second wait answers the same value.
        XCTAssertEqual(try result.value(className: "t", operation: "read"), 42)
    }

    func testABoundedResultThatThrowsIsAFailure() {
        let result = ScriptBoundedResult<Int> { throw CocoaError(.fileReadNoPermission) }
        XCTAssertThrowsError(try result.value(className: "t", operation: "read")) { isFailure($0) }
    }

    func testABoundedResultThatOutlastsItsLimitIsAFailure() {
        let result = ScriptBoundedResult<Int> {
            try await Task.sleep(for: .seconds(5))
            return 1
        }
        XCTAssertNil(result.wait(limit: .milliseconds(50)))
        XCTAssertThrowsError(try result.value(limit: .milliseconds(50), className: "t", operation: "read")) {
            isFailure($0)
        }
    }

    // MARK: - History

    func testHistoryItemsAreTheStoresNewestFirst() async throws {
        try await history.record(URL(string: "https://one.example")!, title: "One", at: Date(timeIntervalSince1970: 1))
        try await history.record(URL(string: "https://two.example")!, title: "Two", at: Date(timeIntervalSince1970: 2))
        let collection = BrowserScripting.historyCollection()
        let items = collection.elements().compactMap { $0 as? ScriptableHistoryItem }
        XCTAssertEqual(items.map(\.historyTitle), ["Two", "One"])
        XCTAssertEqual(items.first?.historyURL, "https://two.example")
        XCTAssertEqual(items.first?.visitDate, Date(timeIntervalSince1970: 2))
    }

    func testAHistoryItemIsFoundByItsIDAndAnyOtherIDFindsNothing() async throws {
        let id = try await history.record(URL(string: "https://one.example")!, title: "One", at: Date())
        let collection = BrowserScripting.historyCollection()
        XCTAssertNotNil(collection.element(uniqueID: String(id)))
        XCTAssertNil(collection.element(uniqueID: "999"))
        XCTAssertNil(collection.element(uniqueID: "not a number"))
        XCTAssertNil(collection.element(uniqueID: 12 as Any), "a non-text id answers nothing")
    }

    func testAVisitOlderThanTheListedOnesIsStillFoundByItsID() async throws {
        let oldest = try await history.record(URL(string: "https://old.example")!, title: "Old", at: Date())
        for index in 0..<(BrowserScripting.historyLimit + 5) {
            try await history.record(URL(string: "https://n\(index).example")!, title: "N", at: Date())
        }
        let collection = BrowserScripting.historyCollection()
        XCTAssertFalse(BrowserScripting.historyItems().contains { $0.visit.id == oldest }, "past the listed limit")
        XCTAssertNotNil(collection.element(uniqueID: String(oldest)))
        XCTAssertNil(collection.element(uniqueID: "999999"))
    }

    func testDeletingAHistoryItemRemovesItsVisit() async throws {
        try await history.record(URL(string: "https://one.example")!, title: "One", at: Date())
        let collection = BrowserScripting.historyCollection()
        let item = try XCTUnwrap(collection.elements().first)
        try XCTUnwrap(collection.delete)(item)
        let remaining = try await history.count()
        XCTAssertEqual(remaining, 0)
    }

    func testClearHistoryRemovesEveryVisit() async throws {
        try await history.record(URL(string: "https://one.example")!, title: "One", at: Date())
        try await history.record(URL(string: "https://two.example")!, title: "Two", at: Date())
        try BrowserScripting.clearHistory()
        let remaining = try await history.count()
        XCTAssertEqual(remaining, 0)
    }

    func testWithNoHistoryStoreThereAreNoItemsAndClearingIsRefused() {
        BrowserScripting.sources.history = { nil }
        XCTAssertTrue(BrowserScripting.historyItems().isEmpty)
        XCTAssertThrowsError(try BrowserScripting.clearHistory()) { isUnsupported($0) }
    }

    func testAFailingHistoryStoreAnswersNoItems() {
        history.failure = CocoaError(.fileReadCorruptFile)
        XCTAssertTrue(BrowserScripting.historyItems().isEmpty)
    }

    func testHistoryItemPropertiesAreReadOnly() {
        let collection = BrowserScripting.historyCollection()
        for key in ["uniqueID", "historyTitle", "historyURL", "visitDate"] {
            XCTAssertEqual(collection.property(forKey: key)?.isWritable, false, key)
        }
        XCTAssertNil(collection.make, "history is made by browsing, never by a script")
    }

    // MARK: - Hidden items

    func testMakingAHiddenItemStoresItAndAnswersItsID() async throws {
        let collection = BrowserScripting.hiddenCollection()
        let made = try XCTUnwrap(collection.make)([
            "hiddenSelector": " .ad-banner ", "hiddenSite": "example.com", "hiddenLabel": "Banner"
        ])
        let item = try XCTUnwrap(made as? ScriptableHiddenItem)
        let refusal = await item.whenStored()
        XCTAssertNil(refusal)
        XCTAssertEqual(item.hiddenSelector, ".ad-banner")
        XCTAssertEqual(item.hiddenSite, "example.com")
        XCTAssertEqual(item.hiddenLabel, "Banner")
        XCTAssertFalse(item.hiddenForAgent)
        XCTAssertTrue(item.hiddenEnabled)
        XCTAssertEqual(item.uniqueID, "1")
        XCTAssertEqual(hidden.all.count, 1)
    }

    func testAHiddenItemForTheAgentGoesOnTheAgentsList() async throws {
        let made = try XCTUnwrap(BrowserScripting.hiddenCollection().make)([
            "hiddenSelector": "#secret", "hiddenForAgent": true
        ])
        _ = await (made as? ScriptableHiddenItem)?.whenStored()
        XCTAssertEqual(hidden.all.first?.list, .agent)
        XCTAssertEqual(hidden.all.first?.site, "*", "no site is every site")
    }

    func testAHiddenItemWithNoSelectorIsRefused() {
        XCTAssertThrowsError(try XCTUnwrap(BrowserScripting.hiddenCollection().make)(["hiddenSite": "x.com"])) {
            isFailure($0)
        }
    }

    func testAStoreThatRefusesTheRowFailsTheMake() async throws {
        hidden.refusesAdd = true
        let made = try XCTUnwrap(BrowserScripting.hiddenCollection().make)(["hiddenSelector": ".x"])
        let refusal = await (made as? ScriptableHiddenItem)?.whenStored()
        XCTAssertNotNil(refusal)
    }

    func testSettingEnabledWritesTheRow() async throws {
        let made = try XCTUnwrap(BrowserScripting.hiddenCollection().make)(["hiddenSelector": ".x"])
        let item = try XCTUnwrap(made as? ScriptableHiddenItem)
        _ = await item.whenStored()
        let enabled = try XCTUnwrap(BrowserScripting.hiddenCollection().property(forKey: "hiddenEnabled"))
        XCTAssertTrue(enabled.isWritable)
        try XCTUnwrap(enabled.apply)(item, false)
        XCTAssertFalse(item.hiddenEnabled, "the change shows at once")
        _ = await item.whenStored()
        XCTAssertEqual(hidden.all.first?.enabled, false)
    }

    func testAHiddenItemsSelectorAndSiteAreSetOnlyAtMake() async throws {
        let made = try XCTUnwrap(BrowserScripting.hiddenCollection().make)(["hiddenSelector": ".x"])
        let collection = BrowserScripting.hiddenCollection()
        for key in ["hiddenSite", "hiddenSelector", "hiddenLabel", "hiddenForAgent"] {
            let property = try XCTUnwrap(collection.property(forKey: key))
            XCTAssertThrowsError(try XCTUnwrap(property.apply)(made, "y"), key) {
                guard case ScriptingError.readOnlyProperty = $0 else { return XCTFail("\($0)") }
            }
        }
    }

    func testDeletingAHiddenItemRemovesItsRow() async throws {
        let made = try XCTUnwrap(BrowserScripting.hiddenCollection().make)(["hiddenSelector": ".x"])
        _ = await (made as? ScriptableHiddenItem)?.whenStored()
        let collection = BrowserScripting.hiddenCollection()
        let item = try XCTUnwrap(collection.element(uniqueID: "1"))
        try XCTUnwrap(collection.delete)(item)
        XCTAssertTrue(hidden.all.isEmpty)
    }

    // MARK: - Extensions

    func testExtensionsAreTheLibrarys() {
        let items = BrowserScripting.extensionCollection().elements().compactMap { $0 as? ScriptableBrowserExtension }
        XCTAssertEqual(items.map(\.uniqueID), ["alpha", "beta"])
        XCTAssertEqual(items.map(\.extensionEnabled), [true, false])
        XCTAssertEqual(items.first?.name, "Ext alpha")
        XCTAssertEqual(items.first?.extensionVersion, "1.0")
        XCTAssertEqual(items.first?.extensionFromWebStore, true)
    }

    func testSettingAnExtensionsEnabledGoesToTheLibrary() throws {
        let collection = BrowserScripting.extensionCollection()
        let beta = try XCTUnwrap(collection.element(uniqueID: "beta"))
        try XCTUnwrap(collection.property(forKey: "extensionEnabled")?.apply)(beta, true)
        XCTAssertEqual(library.installed.last?.isEnabled, true)
    }

    func testALibraryThatRefusesTheChangeFailsTheSet() throws {
        library.refusesEnable = true
        let collection = BrowserScripting.extensionCollection()
        let alpha = try XCTUnwrap(collection.element(uniqueID: "alpha"))
        XCTAssertThrowsError(try XCTUnwrap(collection.property(forKey: "extensionEnabled")?.apply)(alpha, false)) {
            isFailure($0)
        }
    }

    func testADeletedExtensionIsGoneAtOnce() async throws {
        let collection = BrowserScripting.extensionCollection()
        let alpha = try XCTUnwrap(collection.element(uniqueID: "alpha"))
        try XCTUnwrap(collection.delete)(alpha)
        XCTAssertNil(collection.element(uniqueID: "alpha"), "left out while its removal runs")
        for _ in 0..<500 where !BrowserScripting.removing.isEmpty {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(library.installed.map(\.id), ["beta"])
    }

    func testADeletedExtensionAnswersWithItsRemoval() async throws {
        let collection = BrowserScripting.extensionCollection()
        let alpha = try XCTUnwrap(collection.element(uniqueID: "alpha") as? ScriptableBrowserExtension)
        try XCTUnwrap(collection.delete)(alpha)
        let error = await alpha.whenStored()
        XCTAssertNil(error)
        XCTAssertEqual(library.installed.map(\.id), ["beta"])
    }

    func testAFailedRemovalFailsTheDelete() async throws {
        library.refusesRemove = true
        let collection = BrowserScripting.extensionCollection()
        let alpha = try XCTUnwrap(collection.element(uniqueID: "alpha") as? ScriptableBrowserExtension)
        try XCTUnwrap(collection.delete)(alpha)
        let stored = await alpha.whenStored()
        let error = try XCTUnwrap(stored, "the delete reports the library's refusal")
        isFailure(error)
        XCTAssertNotNil(collection.element(uniqueID: "alpha"), "the extension is listed again")
    }

    func testWithNoLibraryThereAreNoExtensions() {
        BrowserScripting.sources.extensions = { nil }
        XCTAssertTrue(BrowserScripting.extensions().isEmpty)
    }

    // MARK: - Windows and tabs with no browser

    func testWithNoWindowsThereAreNoTabsAndMakingATabIsRefused() {
        XCTAssertTrue(BrowserScripting.windows().isEmpty)
        XCTAssertTrue(BrowserScripting.tabs().isEmpty)
        XCTAssertThrowsError(try XCTUnwrap(BrowserScripting.tabCollection().make)([:])) { isFailure($0) }
    }

    func testAnAppWithNoBrowserRefusesANewWindow() {
        XCTAssertThrowsError(try XCTUnwrap(BrowserScripting.windowCollection().make)(["windowPrivate": true])) {
            isFailure($0)
        }
    }

    func testPrivateIsGivenOnlyAtMake() throws {
        let property = try XCTUnwrap(BrowserScripting.windowCollection().property(forKey: "windowPrivate"))
        XCTAssertThrowsError(try XCTUnwrap(property.apply)(NSObject(), true)) {
            guard case ScriptingError.readOnlyProperty = $0 else { return XCTFail("\($0)") }
        }
    }

    func testATabIDThatIsNoUUIDFindsNothing() {
        XCTAssertNil(BrowserScripting.tab(uniqueID: "tab 1"))
        XCTAssertNil(BrowserScripting.tabCollection().element(uniqueID: 3 as Any))
    }

    // MARK: - Commands sent to a tab (responds-to)

    func testAHandlerRunsTheCommandForItsReceiverAndThenLetsGo() {
        let probe = TargetProbe(commandDescription: Self.probeDescription)
        // The direct parameter names a tab id; the receiver wins over it.
        probe.directParameter = UUID().uuidString
        XCTAssertFalse(BrowserCommandTarget.isRunningForReceiver)
        _ = BrowserCommandTarget.perform(probe, for: nil)
        XCTAssertEqual(probe.runs.count, 1)
        XCTAssertTrue(probe.runs[0].forReceiver)
        XCTAssertTrue(probe.runs[0].resolvedNone, "a receiver that is no open tab names none")
        XCTAssertFalse(BrowserCommandTarget.isRunningForReceiver)
    }

    func testANestedHandlerPutsTheOuterReceiverBack() {
        let inner = TargetProbe(commandDescription: Self.probeDescription)
        let outer = TargetProbe(commandDescription: Self.probeDescription)
        outer.nested = inner
        _ = BrowserCommandTarget.perform(outer, for: nil)
        XCTAssertEqual(inner.runs.count, 1)
        XCTAssertTrue(outer.runs[0].forReceiver)
        XCTAssertTrue(outer.afterNested ?? false, "the outer receiver is back after the inner command")
        XCTAssertFalse(BrowserCommandTarget.isRunningForReceiver)
    }

    func testWithNoReceiverTheCommandResolvesItsDirectParameter() {
        let probe = TargetProbe(commandDescription: Self.probeDescription)
        probe.directParameter = UUID().uuidString
        _ = probe.performDefaultImplementation()
        XCTAssertFalse(probe.runs[0].forReceiver)
        XCTAssertTrue(probe.runs[0].resolvedNone, "no window holds that tab")
    }

    func testAPageCommandSentToSeveralTabsIsRefusedOnce() {
        let command = SeveralReceiversNavigate(commandDescription: Self.probeDescription)
        XCTAssertTrue(BrowserCommandTarget.hasSeveralReceivers(command))
        XCTAssertFalse(BrowserCommandTarget.hasSeveralReceivers(
            TargetProbe(commandDescription: Self.probeDescription)))
    }

    private static let probeDescription = NSScriptCommandDescription(
        suiteName: "BrowserScriptingTests", commandName: "probe",
        dictionary: ["CommandClass": "NSScriptCommand", "AppleEventCode": "prbe", "AppleEventClassCode": "tstS"])!
}

/// Records what `BrowserCommandTarget.directTab` resolves when it runs, and
/// whether it ran for a handler's receiver.
private final class TargetProbe: MainActorScriptCommandBase {
    struct Run { let forReceiver: Bool; let resolvedNone: Bool }
    var runs: [Run] = []
    var nested: TargetProbe?
    var afterNested: Bool?

    override func performMain() -> Any? {
        runs.append(Run(forReceiver: BrowserCommandTarget.isRunningForReceiver,
                        resolvedNone: BrowserCommandTarget.directTab(of: self) == nil))
        if let nested {
            _ = BrowserCommandTarget.perform(nested, for: nil)
            afterNested = BrowserCommandTarget.isRunningForReceiver
        }
        return nil
    }
}

/// A command whose receivers are two tabs, as `navigate every browser tab` evaluates.
private final class SeveralReceiversNavigate: MainActorScriptCommandBase {
    override var evaluatedReceivers: Any? { [NSObject(), NSObject()] }
}

/// The pane's tabs by id, which `browser tab` holds on to.
@MainActor
final class BrowserPaneTabIDTests: XCTestCase {

    private var engines: [FakeBrowserEngine] = []

    private func makePane() -> WebBrowserPaneViewController {
        let pane = WebBrowserPaneViewController(
            makeEngine: { [unowned self] configuration in
                let engine = FakeBrowserEngine(configuration: configuration)
                engines.append(engine)
                return engine
            },
            engineKind: .safari,
            minimizedSymbol: "safari",
            store: EphemeralPaneStateStore(),
            settings: UserSettings(
                with: InMemorySettingsStorageProvider(),
                secureSettingsProvider: InMemorySecureSettingsStorageProvider()),
            history: nil,
            homeURL: WebBrowserPaneViewController.blankPage
        )
        _ = pane.view
        return pane
    }

    func testEveryTabHasAnIDInBarOrderAndTheFrontOneIsActive() {
        let pane = makePane()
        pane.newTab(nil)
        XCTAssertEqual(pane.tabIDs.count, 2)
        XCTAssertEqual(pane.activeTabID, pane.tabIDs.last)
        XCTAssertEqual(pane.tabID(for: pane.engine), pane.activeTabID)
    }

    func testActivatingATabByIDBringsItForward() throws {
        let pane = makePane()
        pane.newTab(nil)
        let first = try XCTUnwrap(pane.tabIDs.first)
        XCTAssertTrue(pane.activateTab(id: first))
        XCTAssertEqual(pane.activeTabID, first)
        XCTAssertFalse(pane.activateTab(id: UUID()), "an unknown tab is refused")
    }

    func testLoadingInATabByIDLoadsThatTabsEngine() throws {
        let pane = makePane()
        pane.newTab(nil)
        let first = try XCTUnwrap(pane.tabIDs.first)
        let url = URL(string: "https://example.com/")!
        XCTAssertTrue(pane.load(url, inTab: first))
        let engine = try XCTUnwrap(pane.engine(forTab: first) as? FakeBrowserEngine)
        XCTAssertEqual(engine.loads.last, url)
        XCTAssertEqual(pane.activeTabID, pane.tabIDs.last, "loading a background tab does not bring it forward")
        XCTAssertFalse(pane.load(url, inTab: UUID()))
    }

    func testClosingATabByIDRemovesIt() throws {
        let pane = makePane()
        pane.newTab(nil)
        let first = try XCTUnwrap(pane.tabIDs.first)
        XCTAssertTrue(pane.closeTab(id: first))
        XCTAssertFalse(pane.tabIDs.contains(first))
        XCTAssertNil(pane.engine(forTab: first))
        XCTAssertNil(pane.url(ofTab: first))
        XCTAssertNil(pane.title(ofTab: first))
        XCTAssertFalse(pane.closeTab(id: first))
    }

    /// applescript-read-write 6.9: with full keyboard access on, the browser's
    /// toolbar buttons take the keyboard focus, as a plain NSButton does not.
    func testTheToolbarButtonsJoinTheKeyLoopWithFullKeyboardAccess() {
        let old = FullKeyboardAccess.override
        FullKeyboardAccess.override = true
        defer { FullKeyboardAccess.override = old }
        let pane = makePane()
        // A fresh pane has no history, so Back and Forward start disabled, and
        // a disabled control is skipped by the key loop as AppKit's own are.
        XCTAssertFalse(pane.backButton.isEnabled)
        XCTAssertFalse(pane.backButton.acceptsFirstResponder, "a disabled Back is not a stop")
        // With history they are enabled, and then Tab reaches them like the rest.
        pane.backButton.isEnabled = true
        pane.forwardButton.isEnabled = true
        for button in [pane.backButton, pane.forwardButton, pane.reloadButton, pane.newTabButton,
                       pane.menuButton, pane.privacyButton, pane.privacySettingsButton, pane.secretsButton] {
            // Each is declared a KeyboardReachableButton, so the type is the compiler's check.
            XCTAssertTrue(button.acceptsFirstResponder, button.accessibilityIdentifier())
        }
    }
}
