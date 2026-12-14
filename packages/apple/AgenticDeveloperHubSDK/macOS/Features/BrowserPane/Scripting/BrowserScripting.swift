import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase
import AppKit

/// The web browser's scripting: `browser window`, `browser tab`, `history
/// item`, `hidden item` and `extension`, registered by
/// `WebBrowserWindowsFeature.registerScripting(with:)` in every app that
/// composes it (the Kitchen and ADBrowser), with the commands in
/// `BrowserCommands.swift`.
///
/// Nothing here brings a window forward: a new window opens quietly
/// (`WebBrowserWindowController.openNew`), and selecting a tab changes the
/// window's front tab, never the app's front window.
///
/// The stores are read through a bounded wait (`ScriptBoundedResult`), never
/// touching the main actor on the way, so a store that does not answer fails
/// the script rather than hanging the app.
@MainActor
public enum BrowserScripting {

    /// The Cocoa keys, which are the sdef fragment's.
    public enum Key {
        public static let windows = "browserWindows"
        public static let tabs = "browserTabs"
        public static let history = "historyItems"
        public static let hidden = "hiddenItems"
        public static let extensions = "browserExtensions"
    }

    /// The class names, which are the sdef fragment's.
    public enum Class {
        public static let window = "browser window"
        public static let tab = "browser tab"
        public static let historyItem = "history item"
        public static let hiddenItem = "hidden item"
        public static let browserExtension = "extension"
    }

    /// The most visits a script is answered, newest first.
    public static let historyLimit = 1000

    // MARK: - Sources

    /// Where the collections read, so a test can hand in its own.
    @MainActor
    public struct Sources {
        public var windows: () -> [WebBrowserWindowController]
        public var openWindow: (_ isPrivate: Bool) -> WebBrowserWindowController?
        public var history: () -> (any BrowserHistoryStoring)?
        public var hiddenItems: () -> (any BrowserHiddenItemsStoring)?
        public var extensions: () -> (any ScriptableExtensionLibrary)?

        public init(
            windows: @escaping () -> [WebBrowserWindowController] = { WebBrowserWindowController.openWindows },
            openWindow: @escaping (Bool) -> WebBrowserWindowController? = {
                WebBrowserWindowController.openNew(purpose: $0 ? .privateBrowsing : .browsing)
            },
            history: @escaping () -> (any BrowserHistoryStoring)? = { BrowserHistoryWindowController.store },
            hiddenItems: @escaping () -> (any BrowserHiddenItemsStoring)? = { BrowserHiddenItemsStore.current },
            extensions: @escaping () -> (any ScriptableExtensionLibrary)? = { BrowserScripting.globalExtensions() }
        ) {
            self.windows = windows
            self.openWindow = openWindow
            self.history = history
            self.hiddenItems = hiddenItems
            self.extensions = extensions
        }
    }

    /// The sources every registration reads; a test replaces it.
    public static var sources = Sources()

    /// The global profile's extension library: nil before macOS 15.4 and in
    /// an app that installed no browser support.
    public static func globalExtensions() -> (any ScriptableExtensionLibrary)? {
        guard #available(macOS 15.4, *) else { return nil }
        return SafariExtensionHost.host(for: BrowserExtensionProfile.global)
    }

    // MARK: - Elements

    /// The web browser windows, oldest first, leaving out the extension
    /// store windows, which are the Settings topics' and not browsing.
    static func browserWindows() -> [WebBrowserWindowController] {
        sources.windows().filter { !$0.purpose.isExtensions }
    }

    static func windows() -> [ScriptableBrowserWindow] {
        browserWindows().map(ScriptableBrowserWindow.init(controller:))
    }

    static func window(uniqueID: String) -> ScriptableBrowserWindow? {
        browserWindows().first { $0.browserWindowID == uniqueID }.map(ScriptableBrowserWindow.init(controller:))
    }

    /// The window a `make` or a command means when it names none: the front
    /// browser window, else the newest.
    static func frontWindow() -> WebBrowserWindowController? {
        let all = browserWindows()
        // `NSApp` is nil until something makes the shared application (a bare test process).
        let ordered = (NSApp as NSApplication?)?.orderedWindows ?? []
        for window in ordered {
            if let match = all.first(where: { $0.window === window }) { return match }
        }
        return all.last
    }

    static func tabs() -> [ScriptableBrowserTab] {
        browserWindows().flatMap(ScriptableBrowserTab.tabs(of:))
    }

    static func tab(uniqueID: String) -> ScriptableBrowserTab? {
        guard let id = UUID(uuidString: uniqueID) else { return nil }
        guard let window = browserWindows().first(where: { $0.pane.tabIDs.contains(id) }) else { return nil }
        return ScriptableBrowserTab(tabID: id, window: window)
    }

    /// The shared history, newest first. Reported to the running command
    /// when the store fails or does not answer, and answered as none.
    static func historyItems() -> [ScriptableHistoryItem] {
        do {
            return try visits().map(ScriptableHistoryItem.init(visit:))
        } catch {
            report(error)
            return []
        }
    }

    static func visits() throws -> [BrowserVisit] {
        guard let store = sources.history() else { return [] }
        let limit = historyLimit
        return try ScriptBoundedResult {
            try await store.recent(limit: limit, before: nil, excludingLocalFiles: false)
        }.value(className: Class.historyItem, operation: "read")
    }

    /// The visit with `id`, however old: `every history item` stops at
    /// `historyLimit`, but an id a script kept still names its visit, so the
    /// lookup pages back through the store until it finds it or runs out.
    static func historyItem(id wanted: Int64) -> ScriptableHistoryItem? {
        guard let store = sources.history() else { return nil }
        let limit = historyLimit
        do {
            let visit = try ScriptBoundedResult { () async throws -> BrowserVisit? in
                var before: BrowserVisit?
                while true {
                    let page = try await store.recent(limit: limit, before: before, excludingLocalFiles: false)
                    if let found = page.first(where: { $0.id == wanted }) { return found }
                    guard page.count == limit, let last = page.last, last.id != before?.id else { return nil }
                    before = last
                }
            }.value(className: Class.historyItem, operation: "read")
            return visit.map(ScriptableHistoryItem.init(visit:))
        } catch {
            report(error)
            return nil
        }
    }

    static func hiddenItems() -> [ScriptableHiddenItem] {
        guard let store = sources.hiddenItems() else { return [] }
        do {
            let items = try ScriptBoundedResult {
                try await store.allItems(list: .user) + store.allItems(list: .agent)
            }.value(className: Class.hiddenItem, operation: "read")
            return items.map(ScriptableHiddenItem.init(item:))
        } catch {
            report(error)
            return []
        }
    }

    static func extensions() -> [ScriptableBrowserExtension] {
        guard let library = sources.extensions() else { return [] }
        return library.scriptableExtensions()
            .filter { !removing.contains($0.id) }
            .map(ScriptableBrowserExtension.init(info:))
    }

    /// Extensions a script deleted whose removal is still running: left out
    /// of every answer until it ends.
    static var removing: Set<String> = []

    static func report(_ error: any Error) {
        let scripting = error as? ScriptingError
            ?? .failed(class: "browser", operation: "read", reason: error.localizedDescription)
        scripting.report(to: NSScriptCommand.current())
    }

    // MARK: - Registration

    public static func register(with router: ScriptingRouter) {
        router.register(windowCollection())
        router.register(tabCollection())
        router.register(historyCollection())
        router.register(hiddenCollection())
        router.register(extensionCollection())
    }

    /// A property only `make` may give: any later set is refused.
    static func makeOnly<T>(_ key: String, as type: T.Type, className: String) -> ScriptableProperty {
        .readWrite(key, as: type, apply: { _, _ in
            throw ScriptingError.readOnlyProperty(class: className, key: key)
        })
    }

    static func windowCollection() -> ScriptableElementCollection {
        let className = Class.window
        return ScriptableElementCollection(
            key: Key.windows, className: className,
            elements: { windows() },
            lookup: { window(uniqueID: $0) },
            make: { properties in
                let isPrivate = properties["windowPrivate"] as? Bool ?? false
                guard let controller = sources.openWindow(isPrivate) else {
                    throw ScriptingError.failed(
                        class: className, operation: "made", reason: "this app has no web browser to put in it.")
                }
                return ScriptableBrowserWindow(controller: controller)
            },
            delete: { element in
                guard let controller = (element as? ScriptableBrowserWindow)?.controller else {
                    throw ScriptingError.unsupported(class: className, operation: "delete")
                }
                controller.closeBrowserWindow()
            },
            properties: [.readOnly("uniqueID"), .readOnly("name"),
                         makeOnly("windowPrivate", as: Bool.self, className: className)])
    }

    static func tabCollection() -> ScriptableElementCollection {
        let className = Class.tab
        func pane(_ element: AnyObject) throws -> (WebBrowserPaneViewController, UUID) {
            guard let tab = element as? ScriptableBrowserTab, let pane = tab.pane, tab.isOpen else {
                throw ScriptingError.failed(class: className, operation: "changed", reason: "the tab was closed.")
            }
            return (pane, tab.tabID)
        }
        return ScriptableElementCollection(
            key: Key.tabs, className: className,
            elements: { tabs() },
            lookup: { tab(uniqueID: $0) },
            make: { properties in
                let window: WebBrowserWindowController?
                switch properties[ScriptingRouter.makeContainerKey] {
                case let container as ScriptableBrowserWindow: window = container.controller
                case nil: window = frontWindow()
                default: window = nil
                }
                guard let window else {
                    throw ScriptingError.failed(
                        class: className, operation: "made",
                        reason: "no browser window is open; make a browser window first.")
                }
                var url: URL?
                if let text = properties["tabURL"] as? String, !text.isEmpty {
                    url = try validURL(text, className: className, operation: "made")
                }
                let selects = properties["tabSelected"] as? Bool ?? false
                guard let engine = window.pane.openTab(url, inBackground: !selects),
                      let id = window.pane.tabID(for: engine) else {
                    throw ScriptingError.failed(class: className, operation: "made", reason: "the tab did not open.")
                }
                return ScriptableBrowserTab(tabID: id, window: window)
            },
            delete: { element in
                let (pane, id) = try pane(element)
                pane.closeTab(id: id)
            },
            properties: [
                .readOnly("uniqueID"), .readOnly("tabTitle"), .readOnly("tabLoading"), .readOnly("tabPrivate"),
                .readWrite("tabURL", as: String.self, apply: { element, value in
                    let (pane, id) = try pane(element)
                    let url = try validURL(value as? String ?? "", className: className, operation: "changed")
                    pane.load(url, inTab: id)
                }),
                .readWrite("tabSelected", as: Bool.self, apply: { element, value in
                    let (pane, id) = try pane(element)
                    guard value as? Bool == true else {
                        throw ScriptingError.failed(
                            class: className, operation: "changed",
                            reason: "select another tab instead; a window always shows one.")
                    }
                    pane.activateTab(id: id)
                })
            ])
    }

    /// `text` as a page address: a full URL, or a host-like word given
    /// `https://`, as the address bar would.
    static func validURL(_ text: String, className: String, operation: String) throws -> URL {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), let scheme = url.scheme, !scheme.isEmpty,
           url.host != nil || scheme == "about" || scheme == "file" || scheme == "data" {
            return url
        }
        if !trimmed.isEmpty, !trimmed.contains(" "), trimmed.contains("."),
           let url = URL(string: "https://" + trimmed), url.host != nil {
            return url
        }
        throw ScriptingError.failed(
            class: className, operation: operation, reason: "“\(text)” is not a web address.")
    }

    static func historyCollection() -> ScriptableElementCollection {
        let className = Class.historyItem
        return ScriptableElementCollection(
            key: Key.history, className: className,
            elements: { historyItems() },
            lookup: { id in
                guard let wanted = Int64(id) else { return nil }
                return historyItem(id: wanted)
            },
            delete: { element in
                guard let visit = (element as? ScriptableHistoryItem)?.visit, let store = sources.history() else {
                    throw ScriptingError.unsupported(class: className, operation: "delete")
                }
                _ = try ScriptBoundedResult { try await store.remove(visit: visit.id) }
                    .value(className: className, operation: "deleted")
            },
            properties: ["uniqueID", "historyTitle", "historyURL", "visitDate"]
                .map { ScriptableProperty.readOnly($0) })
    }

    /// Every visit removed: `clear history`.
    static func clearHistory() throws {
        guard let store = sources.history() else {
            throw ScriptingError.unsupported(class: Class.historyItem, operation: "clear")
        }
        _ = try ScriptBoundedResult { try await store.removeAll() }
            .value(className: Class.historyItem, operation: "cleared")
    }

    static func hiddenCollection() -> ScriptableElementCollection {
        let className = Class.hiddenItem
        return ScriptableElementCollection(
            key: Key.hidden, className: className,
            elements: { hiddenItems() },
            lookup: { id in
                guard let wanted = Int64(id) else { return nil }
                return hiddenItems().first { $0.item.id == wanted }
            },
            make: { properties in
                guard let store = sources.hiddenItems() else {
                    throw ScriptingError.failed(
                        class: className, operation: "made", reason: "the hidden-items store is not open.")
                }
                let selector = (properties["hiddenSelector"] as? String ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !selector.isEmpty else {
                    throw ScriptingError.failed(
                        class: className, operation: "made", reason: "give the element to hide as “selector”.")
                }
                let site = (properties["hiddenSite"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let item = BrowserHiddenItem(
                    list: properties["hiddenForAgent"] as? Bool == true ? .agent : .user,
                    site: site.isEmpty ? "*" : site,
                    selector: selector,
                    scope: .thisItem,
                    label: properties["hiddenLabel"] as? String ?? selector,
                    enabled: properties["hiddenEnabled"] as? Bool ?? true)
                return ScriptableHiddenItem(adding: item, to: store)
            },
            delete: { element in
                guard let id = (element as? ScriptableHiddenItem)?.item.id, let store = sources.hiddenItems() else {
                    throw ScriptingError.unsupported(class: className, operation: "delete")
                }
                _ = try ScriptBoundedResult { try await store.remove(id) }
                    .value(className: className, operation: "deleted")
            },
            properties: [
                .readOnly("uniqueID"),
                makeOnly("hiddenSite", as: String.self, className: className),
                makeOnly("hiddenSelector", as: String.self, className: className),
                makeOnly("hiddenLabel", as: String.self, className: className),
                makeOnly("hiddenForAgent", as: Bool.self, className: className),
                .readWrite("hiddenEnabled", as: Bool.self, apply: { element, value in
                    guard let item = element as? ScriptableHiddenItem, let store = sources.hiddenItems() else {
                        throw ScriptingError.unsupported(class: className, operation: "change")
                    }
                    item.setEnabled(value as? Bool ?? true, in: store)
                })
            ])
    }

    static func extensionCollection() -> ScriptableElementCollection {
        let className = Class.browserExtension
        return ScriptableElementCollection(
            key: Key.extensions, className: className,
            elements: { extensions() },
            lookup: { id in extensions().first { $0.info.id == id } },
            delete: { element in
                guard let scriptable = element as? ScriptableBrowserExtension,
                      let library = sources.extensions() else {
                    throw ScriptingError.unsupported(class: className, operation: "delete")
                }
                let id = scriptable.info.id
                // Removal unloads the extension and deletes its data on the
                // main actor, which the script must not wait on here: the id
                // is left out of every answer until it ends, and the delete
                // command answers once it has, with its failure if it failed.
                removing.insert(id)
                scriptable.removal = Task { @MainActor in
                    defer { removing.remove(id) }
                    do {
                        try await library.removeScriptableExtension(id)
                        return nil
                    } catch {
                        return .failed(class: className, operation: "deleted", reason: error.localizedDescription)
                    }
                }
            },
            properties: [
                "uniqueID", "name", "extensionVersion", "extensionSummary", "extensionFromWebStore"
            ].map { ScriptableProperty.readOnly($0) } + [
                .readWrite("extensionEnabled", as: Bool.self, apply: { element, value in
                    guard let id = (element as? ScriptableBrowserExtension)?.info.id,
                          let library = sources.extensions() else {
                        throw ScriptingError.unsupported(class: className, operation: "change")
                    }
                    do {
                        try library.setScriptableExtension(id, enabled: value as? Bool ?? true)
                    } catch {
                        throw ScriptingError.failed(
                            class: className, operation: "changed", reason: error.localizedDescription)
                    }
                })
            ])
    }
}

/// What the `extension` class reads and writes: the global profile's
/// library (`SafariExtensionHost`), or a test's.
@MainActor
public protocol ScriptableExtensionLibrary: AnyObject {
    func scriptableExtensions() -> [BrowserExtension]
    func setScriptableExtension(_ id: String, enabled: Bool) throws
    func removeScriptableExtension(_ id: String) async throws
}

@available(macOS 15.4, *)
extension SafariExtensionHost: ScriptableExtensionLibrary {
    public func scriptableExtensions() -> [BrowserExtension] { extensions() }
    public func setScriptableExtension(_ id: String, enabled: Bool) throws { try setEnabled(id, enabled) }
    public func removeScriptableExtension(_ id: String) async throws { try await remove(id) }
}
