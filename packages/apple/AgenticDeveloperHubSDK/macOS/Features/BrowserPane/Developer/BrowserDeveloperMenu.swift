//
//  BrowserDeveloperMenu.swift
//  AgenticDeveloperHubSDK
//

import AppKit
import Combine
import OSLog
import SystemConfiguration
import UniformTypeIdentifiers
import WebKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS
import AgenticDeveloperHubSDKUI

/// A browser app's Developer menu, modelled on Safari's Develop menu: in the
/// menu bar directly before Window exactly while Developer Mode
/// (`UserSettings.browserWebInspectorEnabled`) is on, added and removed live
/// as the setting changes.
///
/// Safari's items in Safari's order and with Safari's shortcuts. The ones this
/// toolkit can honour work on the front tab (Open Page With, User Agent,
/// Connect Web Inspector, Show JavaScript Console, Show Page Source, Empty
/// Caches, Developer Settings…); the rest are shown disabled, as the Developer
/// settings panel shows its deferred items, so the menu reads as Safari's while
/// promising nothing it cannot deliver (`principle-of-least-astonishment`).
/// Which items are which, and why, is `docs/designs/adweb-developer-mode.md`
/// in ADKitchen. Get Safari Technology Preview is left out: it has no meaning
/// outside Safari.
///
/// For an app that is a browser (ADWeb), which installs it over its menu bar
/// (`install(in:)`); never part of `WebBrowserWindowsFeature`, so an app with
/// other windows gets no Developer menu (`separation-of-concerns`). Hold it for
/// as long as the menu bar is installed: its items target it weakly.
///
/// The menu does not auto-enable: every item's state is set by `refresh()`,
/// run when the menu is about to show and after each event the app handles,
/// so the enabled state accessibility reads is current even for a menu
/// nobody has opened.
@MainActor
public final class BrowserDeveloperMenu: NSObject, NSMenuDelegate {

    /// Where Developer Settings… and User Agent ▸ Custom… take the settings
    /// window.
    public enum SettingsDestination: Sendable {
        /// The Developer panel.
        case developer
        /// The panel holding the user agent picker.
        case userAgent
    }

    /// The menu's own identifier, `menu.developer`, and every item's slug,
    /// identified `menu.developer.<slug>`.
    public enum ItemID {
        public static let menu = "developer"
        public static let openPageWith = "open-page-with"
        public static let userAgent = "user-agent"
        /// The submenu titled with this Mac's name: a fixed slug, so the
        /// identifier never follows the computer's name.
        public static let thisMac = "this-mac"
        public static let inspectAppsAndDevices = "inspect-apps-and-devices"
        public static let serviceWorkers = "service-workers"
        public static let webExtensionBackgroundContent = "web-extension-background-content"
        public static let responsiveDesignMode = "enter-responsive-design-mode"
        public static let connectWebInspector = "connect-web-inspector"
        public static let showJavaScriptConsole = "show-javascript-console"
        public static let showPageSource = "show-page-source"
        public static let showPageResources = "show-page-resources"
        public static let startTimelineRecording = "start-timeline-recording"
        public static let startElementSelection = "start-element-selection"
        public static let emptyCaches = "empty-caches"
        public static let developerSettings = "developer-settings"
        public static let featureFlags = "feature-flags"
        /// User Agent's items, under `menu.developer.user-agent.`.
        public static let userAgentApp = "app"
        public static let userAgentSafari = "safari"
        public static let userAgentCustom = "custom"
    }

    /// One item of the menu as data: what the tests and the builder share.
    struct Entry: Equatable {
        enum Kind: Equatable {
            /// Works: enabled when the front tab allows it.
            case working
            /// Shown disabled: a Safari feature this toolkit does not build.
            case deferred
        }

        let title: String
        let slug: String
        let key: String
        let modifiers: NSEvent.ModifierFlags
        let isSubmenu: Bool
        let kind: Kind

        init(_ title: String, _ slug: String, key: String = "", modifiers: NSEvent.ModifierFlags = [],
             submenu: Bool = false, _ kind: Kind) {
            self.title = title
            self.slug = slug
            self.key = key
            self.modifiers = modifiers
            self.isSubmenu = submenu
            self.kind = kind
        }

        static func == (lhs: Entry, rhs: Entry) -> Bool {
            lhs.title == rhs.title && lhs.slug == rhs.slug && lhs.key == rhs.key
                && lhs.modifiers == rhs.modifiers && lhs.isSubmenu == rhs.isSubmenu && lhs.kind == rhs.kind
        }
    }

    /// The menu, group by group (a separator between groups), in Safari's
    /// order. `macName` titles the third item.
    static func layout(macName: String) -> [[Entry]] {
        [
            [
                Entry("Open Page With", ItemID.openPageWith, submenu: true, .working),
                Entry("User Agent", ItemID.userAgent, submenu: true, .working)
            ],
            [
                Entry(macName, ItemID.thisMac, submenu: true, .deferred),
                Entry("Inspect Apps and Devices", ItemID.inspectAppsAndDevices, .deferred)
            ],
            [
                Entry("Service Workers", ItemID.serviceWorkers, submenu: true, .deferred),
                Entry("Web Extension Background Content", ItemID.webExtensionBackgroundContent,
                      submenu: true, .deferred)
            ],
            [
                Entry("Enter Responsive Design Mode", ItemID.responsiveDesignMode,
                      key: "r", modifiers: [.control, .command], .deferred)
            ],
            [
                Entry("Connect Web Inspector", ItemID.connectWebInspector,
                      key: "i", modifiers: [.option, .shift, .command], .working),
                Entry("Show JavaScript Console", ItemID.showJavaScriptConsole,
                      key: "c", modifiers: [.option, .command], .working),
                Entry("Show Page Source", ItemID.showPageSource,
                      key: "u", modifiers: [.option, .command], .working),
                Entry("Show Page Resources", ItemID.showPageResources,
                      key: "a", modifiers: [.option, .command], .deferred)
            ],
            [
                Entry("Start Timeline Recording", ItemID.startTimelineRecording,
                      key: "t", modifiers: [.option, .shift, .command], .deferred),
                Entry("Start Element Selection", ItemID.startElementSelection,
                      key: "c", modifiers: [.shift, .command], .deferred)
            ],
            [
                Entry("Empty Caches", ItemID.emptyCaches, key: "e", modifiers: [.option, .command], .working)
            ],
            [
                Entry("Developer Settings…", ItemID.developerSettings, .working),
                Entry("Feature Flags…", ItemID.featureFlags, .deferred)
            ]
        ]
    }

    /// This Mac's name as Safari titles its submenu: the computer name set in
    /// System Settings > General > Sharing, else the host's name.
    public static func currentMacName() -> String {
        if let name = SCDynamicStoreCopyComputerName(nil, nil) as String?, !name.isEmpty { return name }
        return Host.current().localizedName.flatMap { $0.isEmpty ? nil : $0 } ?? "This Mac"
    }

    static func identifier(_ slug: String) -> String { "menu.\(ItemID.menu).\(slug)" }

    // MARK: - Dependencies

    private let settings: SettingsStore
    private let frontPane: () -> WebBrowserPaneViewController?
    private let showSettings: (SettingsDestination) -> Void
    private let inspector: BrowserWebInspector
    private let applications: () -> [URL]
    private let openWithApplication: @MainActor (URL, URL) -> Void

    /// The top-level item that holds the menu; in the menu bar only while
    /// Developer Mode is on.
    public let menuItem: NSMenuItem
    let menu: NSMenu
    private let openPageWithMenu = NSMenu(title: "Open Page With")
    private let userAgentMenu = NSMenu(title: "User Agent")
    private var items: [String: NSMenuItem] = [:]
    private var userAgentItems: [BrowserUserAgentChoice: NSMenuItem] = [:]

    private weak var mainMenu: NSMenu?
    private var cancellables = Set<AnyCancellable>()
    /// The web browsers Open Page With lists, asked of Launch Services when
    /// the menu is put in the menu bar and each time it opens
    /// (`reloadOpenPageWithBrowsers`), never on the per-event refresh or a
    /// key-equivalent search: the list does not depend on the front page
    /// (`webBrowserProbeURL`). Asking at insertion keeps the item's enabled
    /// state current for accessibility before anyone opens the menu.
    private var openPageWithBrowsers: [URL] = []
    /// Whether the submenu's items were last built for a front page; they are
    /// rebuilt only when that changes or the browser list is asked again.
    private var openPageWithBuiltForPage: Bool?
    private var isRefreshing = false

    /// - Parameters:
    ///   - settings: Where Developer Mode and the user agent choice are kept.
    ///   - frontPane: The pane the page items act on, asked each time.
    ///   - showSettings: Opens the settings window at a destination; the
    ///     host's, since the window is the host's.
    ///   - inspector: How the inspector items reach WebKit's inspector.
    ///   - applications: The installed web browsers (`NSWorkspace`); asked
    ///     without the front tab's URL, so the list never depends on what the
    ///     tab shows (a page-source tab's file URL would let text editors in).
    ///   - openWithApplication: Opens a URL (first) with an app (second).
    public init(
        settings: SettingsStore = UserSettings.shared,
        frontPane: @escaping () -> WebBrowserPaneViewController? = { BrowserDeveloperMenu.frontPane() },
        showSettings: @escaping (SettingsDestination) -> Void,
        inspector: BrowserWebInspector = BrowserWebInspector(),
        macName: String = BrowserDeveloperMenu.currentMacName(),
        applications: @escaping () -> [URL] = { BrowserDeveloperMenu.webBrowsers() },
        openWithApplication: @escaping @MainActor (URL, URL) -> Void = {
            BrowserDeveloperMenu.open($0, withApplicationAt: $1)
        }
    ) {
        self.settings = settings
        self.frontPane = frontPane
        self.showSettings = showSettings
        self.inspector = inspector
        self.applications = applications
        self.openWithApplication = openWithApplication
        self.menu = NSMenu(title: "Developer")
        self.menuItem = NSMenuItem(title: "Developer", action: nil, keyEquivalent: "")
        super.init()
        build(macName: macName)
    }

    // MARK: - Building

    private func build(macName: String) {
        menu.autoenablesItems = false
        menu.delegate = self
        menuItem.submenu = menu
        menuItem.accessibilityID("menu.\(ItemID.menu)")

        for (index, group) in Self.layout(macName: macName).enumerated() {
            if index > 0 { menu.addItem(.separator()) }
            for entry in group {
                let item = NSMenuItem(title: entry.title, action: action(for: entry.slug),
                                      keyEquivalent: entry.key)
                item.keyEquivalentModifierMask = entry.key.isEmpty ? [] : entry.modifiers
                item.target = self
                item.isEnabled = false
                item.accessibilityID(Self.identifier(entry.slug))
                if entry.isSubmenu {
                    item.submenu = submenu(for: entry)
                    // AppKit gives an item with a submenu `submenuAction:`; a
                    // deferred item has no action at all.
                    if entry.kind == .deferred { item.action = nil }
                }
                items[entry.slug] = item
                menu.addItem(item)
            }
        }
        buildUserAgentMenu()
        openPageWithMenu.autoenablesItems = false
        openPageWithMenu.delegate = self
    }

    private func submenu(for entry: Entry) -> NSMenu {
        switch entry.slug {
        case ItemID.openPageWith: return openPageWithMenu
        case ItemID.userAgent: return userAgentMenu
        default:
            // A deferred submenu: empty, behind a disabled item.
            let empty = NSMenu(title: entry.title)
            empty.autoenablesItems = false
            return empty
        }
    }

    private func action(for slug: String) -> Selector? {
        switch slug {
        case ItemID.connectWebInspector: #selector(connectWebInspector(_:))
        case ItemID.showJavaScriptConsole: #selector(showJavaScriptConsole(_:))
        case ItemID.showPageSource: #selector(showPageSource(_:))
        case ItemID.emptyCaches: #selector(emptyCaches(_:))
        case ItemID.developerSettings: #selector(showDeveloperSettings(_:))
        default: nil
        }
    }

    private func buildUserAgentMenu() {
        userAgentMenu.autoenablesItems = false
        let appName = BrowserUserAgent.appToken().split(separator: "/").first.map(String.init) ?? "App"
        let entries: [(String, BrowserUserAgentChoice, String)] = [
            ("Safari", .safari, ItemID.userAgentSafari),
            (appName, .app, ItemID.userAgentApp),
            ("Custom…", .custom, ItemID.userAgentCustom)
        ]
        for (title, choice, slug) in entries {
            let item = NSMenuItem(title: title, action: #selector(chooseUserAgent(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = choice.rawValue
            item.accessibilityID(Self.identifier("\(ItemID.userAgent).\(slug)"))
            userAgentItems[choice] = item
            userAgentMenu.addItem(item)
        }
    }

    // MARK: - In the menu bar while Developer Mode is on

    /// Puts the menu in `mainMenu` while Developer Mode is on, and keeps it
    /// following the setting, and its items following the front tab.
    public func install(in mainMenu: NSMenu) {
        self.mainMenu = mainMenu
        cancellables.removeAll()
        settings.changes
            .filter { $0 == UserSettings.browserWebInspectorEnabled.name }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.updatePresence() } }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSApplication.didUpdateNotification)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.refreshIfShown() } }
            .store(in: &cancellables)
        updatePresence()
    }

    /// Whether the menu is in the menu bar.
    public var isShown: Bool { menuItem.menu != nil }

    /// Adds the menu directly before Window when Developer Mode is on, and
    /// removes it when it is off. Idempotent: never a second copy.
    func updatePresence() {
        guard let mainMenu else { return }
        let wanted = settings.get(UserSettings.browserWebInspectorEnabled)
        if !wanted {
            if let owner = menuItem.menu { owner.removeItem(menuItem) }
            logger.notice("developer menu shown: false")
            return
        }
        if let owner = menuItem.menu, owner !== mainMenu { owner.removeItem(menuItem) }
        if menuItem.menu == nil {
            mainMenu.insertItem(menuItem, at: Self.insertionIndex(in: mainMenu))
            reloadOpenPageWithBrowsers()
        } else {
            // Already there: keep it directly before Window if the bar moved.
            let index = mainMenu.index(of: menuItem)
            let windowIndex = Self.windowMenuIndex(in: mainMenu)
            if let windowIndex, index != windowIndex - 1 {
                mainMenu.removeItem(menuItem)
                mainMenu.insertItem(menuItem, at: Self.insertionIndex(in: mainMenu))
            }
        }
        refresh()
        logger.notice("developer menu shown: true")
    }

    /// The Window menu's index: the item holding `NSApp.windowsMenu`, else
    /// the one identified `menu.window`, else the one titled Window.
    static func windowMenuIndex(in mainMenu: NSMenu) -> Int? {
        if let windows = NSApp?.windowsMenu,
           let index = mainMenu.items.firstIndex(where: { $0.submenu === windows }) {
            return index
        }
        if let index = mainMenu.items.firstIndex(where: { $0.accessibilityIdentifier() == "menu.window" }) {
            return index
        }
        return mainMenu.items.firstIndex(where: { $0.title == "Window" || $0.submenu?.title == "Window" })
    }

    /// Directly before Window; at the end, before Help, if there is no Window.
    static func insertionIndex(in mainMenu: NSMenu) -> Int {
        if let index = windowMenuIndex(in: mainMenu) { return index }
        if let help = mainMenu.items.firstIndex(where: { $0.submenu?.title == "Help" }) { return help }
        return mainMenu.numberOfItems
    }

    // MARK: - State

    private func refreshIfShown() {
        guard isShown else { return }
        refresh()
    }

    /// Sets every item's enabled state, User Agent's checkmark and Open Page
    /// With's list from the front tab and the settings. Changes only what
    /// differs, so running it after every event costs nothing visible.
    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let webView = frontWebView()
        let pageURL = webView?.url.flatMap { Self.isPage($0) ? $0 : nil }

        rebuildOpenPageWith(for: pageURL)

        for group in Self.layout(macName: "") {
            for entry in group {
                guard let item = items[entry.slug] else { continue }
                let enabled: Bool
                switch entry.kind {
                case .deferred:
                    enabled = false
                case .working:
                    enabled = isEnabled(entry.slug, webView: webView, pageURL: pageURL)
                }
                if item.isEnabled != enabled { item.isEnabled = enabled }
            }
        }

        // The choice in use in the tab in front: a pane can hold its own.
        let choice = BrowserUserAgent.choice(in: frontPane()?.paneSettings ?? settings)
        for (itemChoice, item) in userAgentItems {
            let state: NSControl.StateValue = itemChoice == choice ? .on : .off
            if item.state != state { item.state = state }
            if !item.isEnabled { item.isEnabled = true }
        }
    }

    private func isEnabled(_ slug: String, webView: WKWebView?, pageURL: URL?) -> Bool {
        switch slug {
        case ItemID.openPageWith:
            return pageURL != nil && !openPageWithMenu.items.isEmpty
        case ItemID.userAgent, ItemID.emptyCaches, ItemID.developerSettings:
            return true
        case ItemID.connectWebInspector:
            return webView.map { inspector.canPerform(.show, on: $0) } ?? false
        case ItemID.showJavaScriptConsole:
            return webView.map { inspector.canPerform(.showConsole, on: $0) } ?? false
        case ItemID.showPageSource:
            return pageURL != nil
        default:
            return false
        }
    }

    /// A URL that is a page: anything but an empty tab's `about:` address.
    static func isPage(_ url: URL) -> Bool {
        url.scheme?.lowercased() != "about"
    }

    private func frontWebView() -> WKWebView? {
        (frontPane()?.engine as? WebKitBrowserEngine)?.webView
    }

    /// The key window's pane, else the front-most browser window's: under
    /// quiet presentation no window is key, and the front tab is still the
    /// front window's.
    public static func frontPane() -> WebBrowserPaneViewController? {
        if let pane = WebBrowserPaneViewController.keyPane() { return pane }
        for window in NSApp.orderedWindows {
            if let controller = window.windowController as? WebBrowserWindowController {
                return controller.pane
            }
        }
        return WebBrowserWindowController.openWindows.first?.pane
    }

    // MARK: - Open Page With

    /// The web browsers `applications` gives, this app left out, each once
    /// (the first copy of a bundle identifier, the one the system prefers),
    /// by name. Every web browser opens the front tab's URL, whatever it is:
    /// an http(s) page, or a page-source tab's local file.
    static func browsers(applications: () -> [URL],
                         excluding ownBundleID: String? = Bundle.main.bundleIdentifier) -> [URL] {
        var seen = Set<String>()
        var result: [URL] = []
        for app in applications() {
            let id = Bundle(url: app)?.bundleIdentifier ?? app.path
            if let ownBundleID, id == ownBundleID { continue }
            if app.standardizedFileURL == Bundle.main.bundleURL.standardizedFileURL { continue }
            guard seen.insert(id).inserted else { continue }
            result.append(app)
        }
        return result.sorted { displayName(of: $0).localizedStandardCompare(displayName(of: $1)) == .orderedAscending }
    }

    /// The URL web browsers are found by: an https address, never the front
    /// tab's own URL, which for a page-source tab is a local text file that
    /// every text editor opens.
    static let webBrowserProbeURL = URL(string: "https://example.com/")!

    /// The installed web browsers: the apps that open an https URL as a
    /// handler of their own rank (not `Alternate` or `None`) and also open
    /// HTML documents. The front tab plays no part, so a page-source tab lists
    /// the same browsers as a web page; an app that only claims `https` links
    /// (a chat app), claims them only as an alternate (a terminal such as
    /// iTerm, which also views HTML), or only opens HTML files (a text editor)
    /// is left out.
    public static func webBrowsers() -> [URL] {
        let workspace = NSWorkspace.shared
        return webBrowsers(
            openingWeb: workspace.urlsForApplications(toOpen: webBrowserProbeURL),
            openingHTML: workspace.urlsForApplications(toOpen: .html),
            infoDictionary: { Bundle(url: $0)?.infoDictionary })
    }

    /// The apps in `openingWeb` that are also in `openingHTML` and whose
    /// Info.plist claims https links as a browser does, in `openingWeb`'s
    /// order (the system's preference).
    static func webBrowsers(openingWeb: [URL], openingHTML: [URL],
                            infoDictionary: (URL) -> [String: Any]?) -> [URL] {
        let html = Set(openingHTML.map(\.standardizedFileURL))
        return openingWeb.filter {
            html.contains($0.standardizedFileURL) && claimsWebLinks(infoDictionary($0) ?? [:])
        }
    }

    /// Whether an app's Info.plist declares the https scheme in a URL type
    /// whose `LSHandlerRank` is a browser's: absent (the default), `Default`
    /// or `Owner`. `Alternate` and `None` say the app takes links only when
    /// asked, as a terminal does.
    static func claimsWebLinks(_ info: [String: Any]) -> Bool {
        let types = info["CFBundleURLTypes"] as? [[String: Any]] ?? []
        return types.contains { type in
            let schemes = (type["CFBundleURLSchemes"] as? [String] ?? []).map { $0.lowercased() }
            guard schemes.contains("https") else { return false }
            let rank = type["LSHandlerRank"] as? String ?? "Default"
            return rank != "Alternate" && rank != "None"
        }
    }

    static func displayName(of app: URL) -> String {
        let name = FileManager.default.displayName(atPath: app.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    private func rebuildOpenPageWith(for url: URL?) {
        let hasPage = url != nil
        guard openPageWithBuiltForPage != hasPage else { return }
        openPageWithBuiltForPage = hasPage
        openPageWithMenu.removeAllItems()
        guard hasPage else { return }
        for app in openPageWithBrowsers {
            let name = Self.displayName(of: app)
            let item = NSMenuItem(title: name, action: #selector(openPage(with:)), keyEquivalent: "")
            item.target = self
            item.representedObject = app
            item.isEnabled = true
            let icon = NSWorkspace.shared.icon(forFile: app.path)
            icon.size = NSSize(width: 16, height: 16)
            item.image = icon
            item.accessibilityID(Self.identifier("\(ItemID.openPageWith).\(AccessibilityID.slug(name))"))
            openPageWithMenu.addItem(item)
        }
    }

    /// Opens `url` with the app at `application`, without bringing anything
    /// forward under quiet presentation.
    public static func open(_ url: URL, withApplicationAt application: URL) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = !QuietWindowPresentation.isEnabled
        NSWorkspace.shared.open([url], withApplicationAt: application, configuration: configuration) { _, error in
            if let error {
                BrowserDeveloperMenu.logger.error(
                    "open page with failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: - NSMenuDelegate

    public func menuNeedsUpdate(_ menu: NSMenu) {
        refresh()
    }

    /// Asks Launch Services for the browsers again when the Developer menu
    /// really opens (so an app installed or removed since is seen):
    /// `menuNeedsUpdate` also runs whenever AppKit searches the menu bar for
    /// a key equivalent. The Open Page With submenu's items are rebuilt
    /// here, while that submenu is still closed; in the opening Developer
    /// menu only item states change (Open Page With is enabled once the list
    /// has browsers), never its structure.
    public func menuWillOpen(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        reloadOpenPageWithBrowsers()
        refresh()
    }

    /// Asks Launch Services for the browsers and has the next refresh
    /// rebuild the (closed) submenu from them.
    private func reloadOpenPageWithBrowsers() {
        openPageWithBrowsers = Self.browsers(applications: applications)
        openPageWithBuiltForPage = nil
    }

    // MARK: - Actions

    @objc func openPage(with sender: NSMenuItem) {
        guard let app = sender.representedObject as? URL,
              let url = frontWebView()?.url, Self.isPage(url)
        else { return }
        logger.notice(
            "open page with \(Self.displayName(of: app), privacy: .public): \(url.absoluteString, privacy: .public)")
        openWithApplication(url, app)
    }

    @objc func chooseUserAgent(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let choice = BrowserUserAgentChoice(rawValue: raw)
        else { return }
        settings.set(choice, for: UserSettings.browserUserAgentChoice)
        // A front pane with a choice of its own would ignore the global one,
        // so the choice is stored in that pane too and takes effect in the
        // tab in front.
        if let layer = frontPane()?.paneSettings, layer.hasOverride(UserSettings.browserUserAgentChoice) {
            layer.set(choice, for: UserSettings.browserUserAgentChoice)
        }
        logger.notice("user agent choice: \(choice.rawValue, privacy: .public)")
        refresh()
        if choice == .custom { showSettings(.userAgent) }
    }

    @objc func connectWebInspector(_ sender: Any?) {
        performInspector(.show)
    }

    @objc func showJavaScriptConsole(_ sender: Any?) {
        performInspector(.showConsole)
    }

    private func performInspector(_ action: BrowserWebInspector.Action) {
        guard let webView = frontWebView() else { return }
        let sent = inspector.perform(action, on: webView)
        let outcome = sent ? "sent" : "unavailable"
        let page = webView.url?.absoluteString ?? ""
        let name = action.rawValue
        logger.notice(
            "web inspector \(name, privacy: .public): \(outcome, privacy: .public) for \(page, privacy: .public)")
        guard sent else { return }
        // What WebKit says a moment later, read through the same checked
        // route, so a check can see the inspector came up.
        Task { @MainActor [weak self, weak webView] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, let webView, let object = self.inspector.inspector(of: webView) else { return }
            let visible = Self.flag(object, "isVisible")
            let connected = Self.flag(object, "isConnected")
            self.logger.notice(
                "web inspector state: visible \(visible, privacy: .public), connected \(connected, privacy: .public)")
        }
    }

    /// A Boolean property of an object read only when it answers it:
    /// "true", "false", or "unknown".
    static func flag(_ object: NSObject, _ name: String) -> String {
        guard object.responds(to: NSSelectorFromString(name)) else { return "unknown" }
        return (object.value(forKey: name) as? Bool).map { $0 ? "true" : "false" } ?? "unknown"
    }

    @objc func showPageSource(_ sender: Any?) {
        guard let pane = frontPane(), let webView = frontWebView(),
              let url = webView.url, Self.isPage(url)
        else { return }
        webView.createWebArchiveData { [weak self, weak pane] result in
            MainActor.assumeIsolated {
                guard let self else { return }
                do {
                    let text = try BrowserPageSource.text(fromWebArchive: result.get())
                    let file = try BrowserPageSource.write(text, for: url, in: BrowserPageSource.defaultDirectory)
                    pane?.openInNewTab(file)
                    let page = url.absoluteString
                    let size = text.utf8.count
                    let path = file.path
                    self.logger.notice(
                        "page source of \(page, privacy: .public): \(size) bytes in \(path, privacy: .public)")
                } catch {
                    let page = url.absoluteString
                    let reason = String(describing: error)
                    self.logger.error("page source of \(page, privacy: .public) failed: \(reason, privacy: .public)")
                }
            }
        }
    }

    /// The disk and memory caches of the default data store, and of the
    /// front tab's store when it is another; cookies, local storage and every
    /// other kind of website data stay.
    @objc func emptyCaches(_ sender: Any?) {
        var stores = [WKWebsiteDataStore.default()]
        if let front = frontWebView()?.configuration.websiteDataStore, front !== stores[0] {
            stores.append(front)
        }
        Task { @MainActor [logger] in
            for (index, store) in stores.enumerated() {
                let report = await Self.emptyCaches(of: store)
                let which = index == 0 ? "default" : "front tab"
                logger.notice("empty caches (\(which, privacy: .public) store): \(report, privacy: .public)")
            }
        }
    }

    /// The website data types Empty Caches removes.
    static let cacheTypes: Set<String> = [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache]
    /// The types it must leave, counted before and after for the log.
    static let keptTypes: Set<String> = [WKWebsiteDataTypeCookies, WKWebsiteDataTypeLocalStorage]

    /// Removes `store`'s caches and says what it held before and after.
    static func emptyCaches(of store: WKWebsiteDataStore) async -> String {
        let cachesBefore = await store.dataRecords(ofTypes: cacheTypes).count
        let keptBefore = await store.dataRecords(ofTypes: keptTypes).count
        await store.removeData(ofTypes: cacheTypes, modifiedSince: .distantPast)
        let cachesAfter = await store.dataRecords(ofTypes: cacheTypes).count
        let keptAfter = await store.dataRecords(ofTypes: keptTypes).count
        return "cache records \(cachesBefore) -> \(cachesAfter), "
            + "cookie and local storage records \(keptBefore) -> \(keptAfter)"
    }

    @objc func showDeveloperSettings(_ sender: Any?) {
        showSettings(.developer)
    }
}

extension BrowserDeveloperMenu: Loggable {
    public static nonisolated let logger = makeLogger()
}
