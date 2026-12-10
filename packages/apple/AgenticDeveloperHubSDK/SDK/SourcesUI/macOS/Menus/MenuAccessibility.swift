import AppKit

/// Gives every item of the main menu and of a status item's menu an
/// accessibility identifier from its path, and keeps doing so for the items
/// added later — by the app's own menu delegates, and by AppKit, which fills
/// the Window menu with the open windows, Services with the services, and Edit
/// and Window with system commands of its own after the bar is installed.
///
/// The scheme is `<prefix>.<top>.<item>[.<sub>…]`: each segment is the item's
/// title in kebab case (`AccessibilityID.slug`), under the identifier of the
/// item whose submenu holds it. The main menu's prefix is `menu`, and its
/// first item, which AppKit always treats as the application menu, is
/// `menu.app` whatever the app is called, so the identifiers survive a rename.
/// A status item's menu has the prefix `status-item`.
///
/// An identifier a builder already set is never replaced: the builders spell
/// the ones a script depends on (`menu.app.quit` for "Quit ADKitchen"), and
/// this only fills in what they left out. An item whose derived identifier is
/// already taken anywhere in the same menu tree gets `-2`, `-3`…, because the
/// accessibility audit wants identifiers unique in each window, and a menu bar
/// is one. An item with no title at all is named by its place (`item-3`).
/// Separators get nothing: they are not interactive.
///
/// ```swift
/// NSApp.mainMenu = bar
/// MenuAccessibility.track(mainMenu: bar)
/// statusItem.menu = menu
/// MenuAccessibility.track(statusMenu: menu)
/// ```
///
/// Tracking watches `NSMenu.didAddItemNotification` and
/// `NSMenu.didChangeItemNotification` for every menu, and acts on the ones
/// whose topmost supermenu is a tracked root or is `NSApp.mainMenu`.
@MainActor
public final class MenuAccessibility {

    /// The main menu's prefix.
    public static let mainMenuPrefix = "menu"

    /// A status item's menu's prefix.
    public static let statusItemPrefix = "status-item"

    /// The application menu's segment, in place of its title.
    public static let appMenuSegment = "app"

    public static let shared = MenuAccessibility()

    private struct Root {
        weak var menu: NSMenu?
        let prefix: String
        let isMainMenu: Bool
    }

    private var roots: [Root] = []
    private var observers: [NSObjectProtocol] = []
    private var isIdentifying = false

    private init() {}

    // MARK: - Tracking

    /// Identifies the main menu's items now and every item added to it later.
    /// Call it after installing the bar as `NSApp.mainMenu`.
    public static func track(mainMenu: NSMenu) {
        shared.track(mainMenu, prefix: mainMenuPrefix, isMainMenu: true)
    }

    /// Identifies a status item's menu's items now and every item added later.
    public static func track(statusMenu: NSMenu, prefix: String = statusItemPrefix) {
        shared.track(statusMenu, prefix: prefix, isMainMenu: false)
    }

    /// Whether `menu` is a root this tracks (its own entry, not the main menu
    /// fallback). For tests.
    public func isTracking(_ menu: NSMenu) -> Bool {
        roots.contains { $0.menu === menu }
    }

    private func track(_ menu: NSMenu, prefix: String, isMainMenu: Bool) {
        roots.removeAll { $0.menu == nil || $0.menu === menu }
        roots.append(Root(menu: menu, prefix: prefix, isMainMenu: isMainMenu))
        startObserving()
        identifyRoot(menu, prefix: prefix, isMainMenu: isMainMenu)
    }

    private func startObserving() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        for name in [NSMenu.didAddItemNotification, NSMenu.didChangeItemNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { note in
                // Posted on the main thread (queue: .main), where the menu lives.
                nonisolated(unsafe) let menu = note.object as? NSMenu
                MainActor.assumeIsolated {
                    guard let menu else { return }
                    MenuAccessibility.shared.menuChanged(menu)
                }
            })
        }
    }

    /// An item was added to `menu` or one of its items changed: identify the
    /// tree it belongs to, if that tree is tracked.
    func menuChanged(_ menu: NSMenu) {
        guard !isIdentifying else { return }
        var top = menu
        while let parent = top.supermenu { top = parent }
        roots.removeAll { $0.menu == nil }
        if let root = roots.first(where: { $0.menu === top }) {
            identifyRoot(top, prefix: root.prefix, isMainMenu: root.isMainMenu)
        } else if let main = NSApp?.mainMenu, main === top {
            identifyRoot(top, prefix: Self.mainMenuPrefix, isMainMenu: true)
        }
    }

    private func identifyRoot(_ menu: NSMenu, prefix: String, isMainMenu: Bool) {
        isIdentifying = true
        defer { isIdentifying = false }
        Self.identify(menu, prefix: prefix, isMainMenu: isMainMenu)
    }

    // MARK: - One pass

    /// Gives every item of `menu` and its submenus that has no identifier one
    /// from its path, once, without tracking. `isMainMenu` names the first
    /// item `<prefix>.app`.
    public static func identify(_ menu: NSMenu, prefix: String, isMainMenu: Bool) {
        var used = identifiers(in: menu)
        identify(menu, prefix: prefix, appMenuFirst: isMainMenu, used: &used)
    }

    /// Every identifier in `menu` and its submenus.
    public static func identifiers(in menu: NSMenu) -> Set<String> {
        var found: Set<String> = []
        for item in menu.items {
            let identifier = item.accessibilityIdentifier()
            if !identifier.isEmpty { found.insert(identifier) }
            if let submenu = item.submenu { found.formUnion(identifiers(in: submenu)) }
        }
        return found
    }

    /// The segment an item's identifier is made from: its title, else its
    /// submenu's, attributed or accessibility title, in kebab case; else its
    /// place, counted from 1.
    /// The title `NSMenuItem()` gives an item made without one.
    private static let untitledPlaceholder = "NSMenuItem"

    public static func segment(for item: NSMenuItem, at index: Int) -> String {
        // `NSMenuItem()` titles itself with its class name (macOS 27.2), which
        // names nothing the user sees, so that title counts as none.
        let title = item.title == untitledPlaceholder ? "" : item.title
        let candidates = [
            title,
            item.submenu?.title ?? "",
            item.attributedTitle?.string ?? "",
            item.accessibilityLabel() ?? ""
        ]
        for candidate in candidates {
            let slug = AccessibilityID.slug(candidate)
            if !slug.isEmpty { return slug }
        }
        return "item-\(index + 1)"
    }

    private static func identify(_ menu: NSMenu, prefix: String, appMenuFirst: Bool,
                                 used: inout Set<String>) {
        for (index, item) in menu.items.enumerated() where !item.isSeparatorItem {
            var identifier = item.accessibilityIdentifier()
            if identifier.isEmpty {
                let segment = appMenuFirst && index == 0 ? appMenuSegment : segment(for: item, at: index)
                identifier = unique("\(prefix).\(segment)", in: used)
                item.setAccessibilityIdentifier(identifier)
                used.insert(identifier)
            }
            if let submenu = item.submenu {
                identify(submenu, prefix: identifier, appMenuFirst: false, used: &used)
            }
        }
    }

    private static func unique(_ base: String, in used: Set<String>) -> String {
        guard used.contains(base) else { return base }
        var counter = 2
        while used.contains("\(base)-\(counter)") { counter += 1 }
        return "\(base)-\(counter)"
    }
}
