import AppKit
import XCTest
import WebKit
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// The Developer menu (ADKitchen contract adweb-fixes-and-developer-mode,
/// criteria 4.1 to 4.3): in the bar before Window exactly while Developer Mode
/// is on, Safari's items in Safari's order with Safari's shortcuts, the easy
/// items working and the rest disabled. Asserted through the menu's items and
/// the store, never pixels.
@MainActor
final class BrowserDeveloperMenuTests: XCTestCase {

    // MARK: - Fixtures

    private func makeSettings() -> SettingsStore {
        UserSettings(
            with: InMemorySettingsStorageProvider(),
            secureSettingsProvider: InMemorySecureSettingsStorageProvider()
        )
    }

    private var shownDestinations: [BrowserDeveloperMenu.SettingsDestination] = []

    private func makeMenu(
        settings: SettingsStore,
        pane: WebBrowserPaneViewController? = nil,
        inspector: BrowserWebInspector = BrowserWebInspector(inspectorSelector: "_inspector"),
        applications: @escaping () -> [URL] = { [] },
        opened: (@MainActor @Sendable (URL, URL) -> Void)? = nil
    ) -> BrowserDeveloperMenu {
        BrowserDeveloperMenu(
            settings: settings,
            frontPane: { pane },
            showSettings: { [weak self] in self?.shownDestinations.append($0) },
            inspector: inspector,
            macName: "Test Mac",
            applications: applications,
            openWithApplication: opened ?? { _, _ in }
        )
    }

    /// File, Edit, View, Window, Help: the bar the menu goes into.
    private func makeBar() -> NSMenu {
        let bar = NSMenu()
        for (title, id) in [("ADWeb", "app"), ("File", "file"), ("Edit", "edit"), ("View", "view"),
                            ("Browser", "browser"), ("Window", "window"), ("Help", "help")] {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.submenu = NSMenu(title: title)
            item.setAccessibilityIdentifier("menu.\(id)")
            bar.addItem(item)
        }
        return bar
    }

    private func titles(_ bar: NSMenu) -> [String] { bar.items.map(\.title) }

    private func item(_ slug: String, in menu: BrowserDeveloperMenu) throws -> NSMenuItem {
        try XCTUnwrap(menu.menu.items.first { $0.accessibilityIdentifier() == "menu.developer.\(slug)" }, slug)
    }

    private func setMode(_ isOn: Bool, _ settings: SettingsStore) {
        settings.set(isOn, for: UserSettings.browserWebInspectorEnabled)
    }

    /// Lets the store's change reach the menu (delivered on the main queue).
    private func drain() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    // MARK: - 4.1 In the bar exactly while Developer Mode is on

    func test_4_1_modeOn_menuSitsDirectlyBeforeWindow() {
        let settings = makeSettings()
        setMode(true, settings)
        let bar = makeBar()
        let menu = makeMenu(settings: settings)
        menu.install(in: bar)
        XCTAssertEqual(titles(bar), ["ADWeb", "File", "Edit", "View", "Browser", "Developer", "Window", "Help"])
        XCTAssertEqual(bar.items[5].accessibilityIdentifier(), "menu.developer")
    }

    func test_4_1_modeOff_noDeveloperMenu() {
        let settings = makeSettings()
        setMode(false, settings)
        let bar = makeBar()
        makeMenu(settings: settings).install(in: bar)
        XCTAssertFalse(titles(bar).contains("Developer"))
    }

    func test_4_1_freshStore_defaultIsOff_noDeveloperMenu() {
        let bar = makeBar()
        makeMenu(settings: makeSettings()).install(in: bar)
        XCTAssertFalse(titles(bar).contains("Developer"))
    }

    func test_4_1_turningModeOnAndOff_addsAndRemovesLive() {
        let settings = makeSettings()
        let bar = makeBar()
        let menu = makeMenu(settings: settings)
        menu.install(in: bar)
        setMode(true, settings); drain()
        XCTAssertTrue(menu.isShown)
        XCTAssertEqual(titles(bar)[5], "Developer")
        setMode(false, settings); drain()
        XCTAssertFalse(menu.isShown)
        XCTAssertEqual(titles(bar), ["ADWeb", "File", "Edit", "View", "Browser", "Window", "Help"])
    }

    func test_4_1_toggledSeveralTimes_neverADuplicate() {
        let settings = makeSettings()
        let bar = makeBar()
        let menu = makeMenu(settings: settings)
        menu.install(in: bar)
        for isOn in [true, false, true, true, false, true] {
            setMode(isOn, settings); drain()
            menu.updatePresence()
            XCTAssertEqual(titles(bar).filter { $0 == "Developer" }.count, isOn ? 1 : 0)
        }
    }

    func test_4_1_otherMenusKeepTheirOrder() {
        let settings = makeSettings()
        setMode(true, settings)
        let bar = makeBar()
        makeMenu(settings: settings).install(in: bar)
        XCTAssertEqual(titles(bar).filter { $0 != "Developer" },
                       ["ADWeb", "File", "Edit", "View", "Browser", "Window", "Help"])
    }

    // MARK: - 4.2 Safari's items, order, shortcuts and identifiers

    func test_4_2_itemsInSafarisOrder_withSeparatorsBetweenGroups() {
        let menu = makeMenu(settings: makeSettings())
        let shown = menu.menu.items.map { $0.isSeparatorItem ? "-" : $0.title }
        XCTAssertEqual(shown, [
            "Open Page With", "User Agent", "-",
            "Test Mac", "Inspect Apps and Devices", "-",
            "Service Workers", "Web Extension Background Content", "-",
            "Enter Responsive Design Mode", "-",
            "Connect Web Inspector", "Show JavaScript Console", "Show Page Source", "Show Page Resources", "-",
            "Start Timeline Recording", "Start Element Selection", "-",
            "Empty Caches", "-",
            "Developer Settings…", "Feature Flags…"
        ])
    }

    func test_4_2_submenuItems() throws {
        let menu = makeMenu(settings: makeSettings())
        for slug in ["open-page-with", "user-agent", "this-mac", "service-workers",
                     "web-extension-background-content"] {
            XCTAssertNotNil(try item(slug, in: menu).submenu, slug)
        }
    }

    func test_4_2_shortcutsAreSafaris() throws {
        let menu = makeMenu(settings: makeSettings())
        let expected: [(String, String, NSEvent.ModifierFlags)] = [
            ("enter-responsive-design-mode", "r", [.control, .command]),
            ("connect-web-inspector", "i", [.option, .shift, .command]),
            ("show-javascript-console", "c", [.option, .command]),
            ("show-page-source", "u", [.option, .command]),
            ("show-page-resources", "a", [.option, .command]),
            ("start-timeline-recording", "t", [.option, .shift, .command]),
            ("start-element-selection", "c", [.shift, .command]),
            ("empty-caches", "e", [.option, .command])
        ]
        for (slug, key, modifiers) in expected {
            let found = try item(slug, in: menu)
            XCTAssertEqual(found.keyEquivalent, key, slug)
            XCTAssertEqual(found.keyEquivalentModifierMask.intersection(.deviceIndependentFlagsMask), modifiers, slug)
        }
    }

    func test_4_2_otherItemsHaveNoShortcut() throws {
        let menu = makeMenu(settings: makeSettings())
        for slug in ["open-page-with", "user-agent", "this-mac", "inspect-apps-and-devices", "service-workers",
                     "web-extension-background-content", "developer-settings", "feature-flags"] {
            XCTAssertEqual(try item(slug, in: menu).keyEquivalent, "", slug)
        }
    }

    func test_4_2_noSafariTechnologyPreviewItem() {
        let menu = makeMenu(settings: makeSettings())
        XCTAssertFalse(menu.menu.items.contains { $0.title.localizedCaseInsensitiveContains("Technology Preview") })
    }

    func test_4_2_everyItemIdentifiedUnderMenuDeveloper_unique() {
        let menu = makeMenu(settings: makeSettings())
        let ids = menu.menu.items.filter { !$0.isSeparatorItem }.map { $0.accessibilityIdentifier() }
        XCTAssertTrue(ids.allSatisfy { $0.hasPrefix("menu.developer.") }, "\(ids)")
        XCTAssertEqual(Set(ids).count, ids.count)
        let userAgent = menu.menu.items.first { $0.title == "User Agent" }?.submenu?.items ?? []
        XCTAssertEqual(userAgent.map { $0.accessibilityIdentifier() },
                       ["menu.developer.user-agent.safari", "menu.developer.user-agent.app",
                        "menu.developer.user-agent.custom"])
    }

    func test_4_2_thisMacIdentifierDoesNotFollowTheName() throws {
        let menu = makeMenu(settings: makeSettings())
        XCTAssertEqual(try item("this-mac", in: menu).title, "Test Mac")
        XCTAssertEqual(try item("this-mac", in: menu).accessibilityIdentifier(), "menu.developer.this-mac")
    }

    func test_4_2_shortcutsDoNotCollideWithBrowserMenus() {
        let browser = WebBrowserAppMenus()
        let others = (browser.file + browser.view + browser.window).filter { !$0.isSeparator }
        let developer = BrowserDeveloperMenu.layout(macName: "x").flatMap { $0 }.filter { !$0.key.isEmpty }
        for entry in developer {
            XCTAssertFalse(others.contains {
                $0.keyEquivalent == entry.key && $0.modifiers == entry.modifiers
            }, entry.title)
        }
    }

    // MARK: - 4.3 The easy items

    func test_4_3_openPageWith_listsBrowsersLeavingThisAppOut_onePerBundle() {
        let apps = [URL(fileURLWithPath: "/Applications/Safari.app"),
                    Bundle.main.bundleURL,
                    URL(fileURLWithPath: "/Applications/Safari.app")]
        let found = BrowserDeveloperMenu.browsers(applications: { apps })
        XCTAssertEqual(found.map(\.lastPathComponent), ["Safari.app"])
    }

    /// 4.3 (a), judge attempt 1: a Show Page Source tab's URL is a local text
    /// file, and the apps that open it are text editors. The list is the web
    /// browsers, found from an https URL and HTML, never from the tab's URL.
    func test_4_3_openPageWith_webBrowsers_needHTTPSAndHTML_notTheTabsURL() {
        let safari = URL(fileURLWithPath: "/Applications/Safari.app")
        let chrome = URL(fileURLWithPath: "/Applications/Google Chrome.app")
        let warp = URL(fileURLWithPath: "/Applications/Warp.app")
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        let xcode = URL(fileURLWithPath: "/Applications/Xcode.app")
        let iTerm = URL(fileURLWithPath: "/Applications/iTerm.app")
        let browserInfo: [String: Any] = ["CFBundleURLTypes": [["CFBundleURLSchemes": ["http", "https"]]]]
        let alternateInfo: [String: Any] = [
            "CFBundleURLTypes": [["CFBundleURLSchemes": ["http", "https"], "LSHandlerRank": "Alternate"]]
        ]
        let found = BrowserDeveloperMenu.webBrowsers(
            openingWeb: [safari, warp, iTerm, chrome],
            openingHTML: [textEdit, chrome, iTerm, xcode, safari],
            infoDictionary: { $0 == iTerm ? alternateInfo : browserInfo })
        XCTAssertEqual(found, [safari, chrome])
        XCTAssertEqual(BrowserDeveloperMenu.webBrowserProbeURL.scheme, "https")
    }

    /// 4.3 (a), the mini's check: iTerm opens https links and views HTML, but
    /// claims the links only as an alternate handler; it is not a browser.
    func test_4_3_openPageWith_claimsWebLinks_byHandlerRank() {
        func info(_ schemes: [String], rank: String?) -> [String: Any] {
            var type: [String: Any] = ["CFBundleURLSchemes": schemes]
            if let rank { type["LSHandlerRank"] = rank }
            return ["CFBundleURLTypes": [type]]
        }
        XCTAssertTrue(BrowserDeveloperMenu.claimsWebLinks(info(["http", "https"], rank: nil)))
        XCTAssertTrue(BrowserDeveloperMenu.claimsWebLinks(info(["HTTPS"], rank: "Default")))
        XCTAssertTrue(BrowserDeveloperMenu.claimsWebLinks(info(["https"], rank: "Owner")))
        XCTAssertFalse(BrowserDeveloperMenu.claimsWebLinks(info(["http", "https"], rank: "Alternate")))
        XCTAssertFalse(BrowserDeveloperMenu.claimsWebLinks(info(["https"], rank: "None")))
        XCTAssertFalse(BrowserDeveloperMenu.claimsWebLinks(info(["http"], rank: nil)))
        XCTAssertFalse(BrowserDeveloperMenu.claimsWebLinks([:]))
    }

    func test_4_3_openPageWith_noOtherBrowser_listsNone() {
        let found = BrowserDeveloperMenu.browsers(applications: { [Bundle.main.bundleURL] })
        XCTAssertTrue(found.isEmpty)
    }

    func test_4_3_openPageWith_disabledWithNoFrontTab() throws {
        // Installed with Developer Mode on, so the browsers are asked and the
        // list is not empty: the item is disabled for want of a page alone.
        let settings = makeSettings()
        setMode(true, settings)
        let menu = makeMenu(settings: settings, applications: {
            [URL(fileURLWithPath: "/Applications/Safari.app")]
        })
        menu.install(in: makeBar())
        menu.refresh()
        XCTAssertFalse(try item("open-page-with", in: menu).isEnabled)
    }

    // open-page-with-when-asked: Launch Services is asked when the menu is
    // put in the menu bar and each time the Developer menu opens, never on
    // the per-event refresh, a key-equivalent search or the submenu opening.
    func test_4_3_openPageWith_asksForBrowsersOnInsertionAndOpenOnly() throws {
        let settings = makeSettings()
        setMode(true, settings)
        var asked = 0
        let menu = makeMenu(settings: settings, applications: {
            asked += 1
            return [URL(fileURLWithPath: "/Applications/Safari.app")]
        })
        menu.install(in: makeBar())
        XCTAssertEqual(asked, 1)
        menu.refresh()
        menu.menuNeedsUpdate(menu.menu)
        XCTAssertEqual(asked, 1)
        let submenu = try XCTUnwrap(try item("open-page-with", in: menu).submenu)
        menu.menuWillOpen(submenu)
        XCTAssertEqual(asked, 1)
        menu.menuWillOpen(menu.menu)
        XCTAssertEqual(asked, 2)
    }

    func test_4_3_userAgent_checkmarksTheChoiceInUse_andChangesTheSetting() throws {
        let settings = makeSettings()
        let menu = makeMenu(settings: settings)
        menu.refresh()
        let items = try XCTUnwrap(try item("user-agent", in: menu).submenu?.items)
        XCTAssertEqual(items.map(\.state), [.on, .off, .off])
        menu.chooseUserAgent(items[1])
        XCTAssertEqual(settings.get(UserSettings.browserUserAgentChoice), .app)
        XCTAssertEqual(items.map(\.state), [.off, .on, .off])
        menu.chooseUserAgent(items[0])
        XCTAssertEqual(settings.get(UserSettings.browserUserAgentChoice), .safari)
        XCTAssertEqual(items.map(\.state), [.on, .off, .off])
        XCTAssertTrue(shownDestinations.isEmpty)
    }

    func test_4_3_userAgent_followsTheSettingsWindow() throws {
        let settings = makeSettings()
        let menu = makeMenu(settings: settings)
        settings.set(BrowserUserAgentChoice.app, for: UserSettings.browserUserAgentChoice)
        menu.refresh()
        let items = try XCTUnwrap(try item("user-agent", in: menu).submenu?.items)
        XCTAssertEqual(items.map(\.state), [.off, .on, .off])
    }

    func test_4_3_userAgent_existingCustomTextShowsAsCustom() throws {
        let settings = makeSettings()
        settings.set("Custom/1.0", for: UserSettings.browserCustomUserAgent)
        let menu = makeMenu(settings: settings)
        menu.refresh()
        let items = try XCTUnwrap(try item("user-agent", in: menu).submenu?.items)
        XCTAssertEqual(items.map(\.state), [.off, .off, .on])
    }

    func test_4_3_userAgent_customOpensTheSettingsAtThePicker() throws {
        let settings = makeSettings()
        let menu = makeMenu(settings: settings)
        let items = try XCTUnwrap(try item("user-agent", in: menu).submenu?.items)
        XCTAssertEqual(items.first?.title, "Safari")
        XCTAssertEqual(items.map(\.title).last, "Custom…")
        menu.chooseUserAgent(items[2])
        XCTAssertEqual(settings.get(UserSettings.browserUserAgentChoice), .custom)
        XCTAssertEqual(shownDestinations, [.userAgent])
    }

    func test_4_3_developerSettingsOpensTheDeveloperPanel() throws {
        let menu = makeMenu(settings: makeSettings())
        menu.refresh()
        XCTAssertTrue(try item("developer-settings", in: menu).isEnabled)
        menu.showDeveloperSettings(nil)
        XCTAssertEqual(shownDestinations, [.developer])
    }

    func test_4_3_inspectorItemsDisabled_whenWebKitDoesNotAnswerTheSelector() {
        let webView = WKWebView()
        let missing = BrowserWebInspector(inspectorSelector: "_noSuchInspector")
        XCTAssertNil(missing.inspector(of: webView))
        XCTAssertFalse(missing.canPerform(.show, on: webView))
        XCTAssertFalse(missing.canPerform(.showConsole, on: webView))
        XCTAssertFalse(missing.perform(.show, on: webView))
    }

    func test_4_3_inspectorAnswers_onAWebView_andNeedsDeveloperExtras() {
        let webView = WKWebView()
        let inspector = BrowserWebInspector(inspectorSelector: BrowserWebInspector.defaultInspectorSelector)
        XCTAssertNotNil(BrowserWebInspector.preferences(of: webView))
        XCTAssertTrue(webView.configuration.preferences.responds(
            to: NSSelectorFromString(BrowserWebInspector.developerExtrasSetter)))
        XCTAssertTrue(inspector.canPerform(.show, on: webView))
        XCTAssertTrue(inspector.canPerform(.showConsole, on: webView))
    }

    func test_4_3_developerExtras_turnedOffAgain() {
        let webView = WKWebView()
        let preferences = webView.configuration.preferences
        preferences.setValue(true, forKey: "developerExtrasEnabled")
        XCTAssertEqual(preferences.value(forKey: "developerExtrasEnabled") as? Bool, true)
        XCTAssertTrue(BrowserWebInspector.turnOffDeveloperExtras(of: webView))
        XCTAssertEqual(preferences.value(forKey: "developerExtrasEnabled") as? Bool, false)
        XCTAssertFalse(BrowserWebInspector.turnOffDeveloperExtras(of: NSObject()))
    }

    func test_4_3_inspectorItemsDisabled_whenTheInspectorDoesNotAnswerTheAction() {
        // An object whose "inspector" (its description string) answers neither
        // `show` nor `showConsole`.
        let inspector = BrowserWebInspector(inspectorSelector: "description")
        let object = NSObject()
        XCTAssertFalse(inspector.canPerform(.show, on: object))
        XCTAssertFalse(inspector.perform(.showConsole, on: object))
    }

    func test_4_3_inspectorItemsDisabled_withNoFrontTab() throws {
        let menu = makeMenu(settings: makeSettings())
        menu.refresh()
        XCTAssertFalse(try item("connect-web-inspector", in: menu).isEnabled)
        XCTAssertFalse(try item("show-javascript-console", in: menu).isEnabled)
        XCTAssertFalse(try item("show-page-source", in: menu).isEnabled)
    }

    func test_4_3_inspectorSelector_debugOverrideFromEnvironment() {
        #if DEBUG
        XCTAssertEqual(BrowserWebInspector.configuredInspectorSelector(
            environment: [BrowserWebInspector.selectorEnvironmentKey: "_x"]), "_x")
        #endif
        XCTAssertEqual(BrowserWebInspector.configuredInspectorSelector(environment: [:]), "_inspector")
    }

    func test_4_3_emptyCaches_alwaysEnabled() throws {
        let menu = makeMenu(settings: makeSettings())
        menu.refresh()
        XCTAssertTrue(try item("empty-caches", in: menu).isEnabled)
        XCTAssertEqual(BrowserDeveloperMenu.cacheTypes,
                       [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache])
        XCTAssertTrue(BrowserDeveloperMenu.cacheTypes.isDisjoint(with: BrowserDeveloperMenu.keptTypes))
    }

    func test_4_3_pageSource_readsTheArchivesMainResourceAsText() throws {
        let html = "<html><body>héllo</body></html>"
        let archive: [String: Any] = ["WebMainResource": [
            "WebResourceData": Data(html.utf8), "WebResourceTextEncodingName": "UTF-8",
            "WebResourceURL": "https://example.com/", "WebResourceMIMEType": "text/html"
        ]]
        let data = try PropertyListSerialization.data(fromPropertyList: archive, format: .binary, options: 0)
        XCTAssertEqual(try BrowserPageSource.text(fromWebArchive: data), html)
    }

    func test_4_3_pageSource_unreadableArchiveThrows() {
        XCTAssertThrowsError(try BrowserPageSource.text(fromWebArchive: Data("nope".utf8)))
    }

    func test_4_3_pageSource_refusesAMainResourceThatIsNotText() throws {
        let archive: [String: Any] = ["WebMainResource": [
            "WebResourceData": Data([0x89, 0x50, 0x4E, 0x47]), "WebResourceURL": "https://example.com/a.png",
            "WebResourceMIMEType": "image/png"
        ]]
        let data = try PropertyListSerialization.data(fromPropertyList: archive, format: .binary, options: 0)
        XCTAssertThrowsError(try BrowserPageSource.text(fromWebArchive: data)) { error in
            XCTAssertEqual(error as? BrowserPageSource.Failure, .notText("image/png"))
        }
    }

    func test_4_3_pageSource_textTypes() {
        for type in ["text/html", "text/plain; charset=utf-8", "application/xhtml+xml",
                     "application/json", "application/javascript", "image/svg+xml", nil] {
            XCTAssertTrue(BrowserPageSource.isText(mimeType: type), String(describing: type))
        }
        for type in ["image/png", "application/pdf", "application/octet-stream", "video/mp4"] {
            XCTAssertFalse(BrowserPageSource.isText(mimeType: type), type)
        }
    }

    func test_4_3_pageSource_writesATextFileNamedForTheHost() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = try BrowserPageSource.write("<p>x</p>", for: URL(string: "https://example.com/a"), in: directory)
        XCTAssertEqual(file.lastPathComponent, "example.com Source.txt")
        let bytes = try Data(contentsOf: file)
        XCTAssertEqual(bytes.prefix(3), BrowserPageSource.utf8ByteOrderMark)
        XCTAssertEqual(String(data: bytes.dropFirst(3), encoding: .utf8), "<p>x</p>")
    }

    // MARK: - 4.4 The bigger items are disabled

    func test_4_4_deferredItemsDisabled() throws {
        let menu = makeMenu(settings: makeSettings())
        menu.refresh()
        for slug in ["this-mac", "inspect-apps-and-devices", "service-workers", "web-extension-background-content",
                     "enter-responsive-design-mode", "show-page-resources", "start-timeline-recording",
                     "start-element-selection", "feature-flags"] {
            XCTAssertFalse(try item(slug, in: menu).isEnabled, slug)
            XCTAssertNil(try item(slug, in: menu).action, slug)
            XCTAssertEqual(try item(slug, in: menu).submenu?.items.count ?? 0, 0, slug)
        }
    }

    func test_4_4_layoutKinds_matchTheDocument() {
        let working = BrowserDeveloperMenu.layout(macName: "x").flatMap { $0 }
            .filter { $0.kind == .working }.map(\.slug)
        XCTAssertEqual(working, ["open-page-with", "user-agent", "connect-web-inspector",
                                 "show-javascript-console", "show-page-source", "empty-caches",
                                 "developer-settings"])
    }
}
