import AppKit
import Testing
@testable import AgenticDeveloperHubSDKMacOS

/// `MenuAccessibility` names every menu item from its path, so the
/// accessibility audit finds no item without an identifier and no identifier
/// twice in one menu bar. These read the built `NSMenu` directly; nothing is
/// installed as `NSApp.mainMenu`, so the tracking tests use status menus.
@MainActor
@Suite("MenuAccessibility")
struct MenuAccessibilityTests {

    // MARK: - Helpers

    private func item(_ title: String, id: String? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        if let id { item.setAccessibilityIdentifier(id) }
        return item
    }

    private func container(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let menu = NSMenu(title: title)
        items.forEach(menu.addItem)
        let holder = NSMenuItem()
        holder.title = title
        holder.submenu = menu
        return holder
    }

    /// Every non-separator item, depth-first, with its identifier.
    private func all(_ menu: NSMenu) -> [(NSMenuItem, String)] {
        var out: [(NSMenuItem, String)] = []
        for item in menu.items where !item.isSeparatorItem {
            out.append((item, item.accessibilityIdentifier()))
            if let submenu = item.submenu { out.append(contentsOf: all(submenu)) }
        }
        return out
    }

    private func mainBar() -> NSMenu {
        let bar = NSMenu()
        bar.addItem(container("Test App", [item("About Test App"), .separator(), item("Quit Test App")]))
        bar.addItem(container("File", [item("New Window"), item("Close Window")]))
        bar.addItem(container("Window", [item("Minimize"), item("Bring All to Front")]))
        return bar
    }

    // MARK: - One pass

    @Test("1.9.2: every main menu item gets an identifier from its path")
    func pathIdentifiers() {
        let bar = mainBar()
        MenuAccessibility.identify(bar, prefix: "menu", isMainMenu: true)
        let ids = Set(all(bar).map(\.1))
        #expect(ids == [
            "menu.app", "menu.app.about-test-app", "menu.app.quit-test-app",
            "menu.file", "menu.file.new-window", "menu.file.close-window",
            "menu.window", "menu.window.minimize", "menu.window.bring-all-to-front"
        ])
    }

    @Test("1.9.2: the first item is menu.app whatever the app is called")
    func appMenuByPlace() {
        let bar = NSMenu()
        bar.addItem(container("Renamed Product", [item("Hide Others")]))
        MenuAccessibility.identify(bar, prefix: "menu", isMainMenu: true)
        #expect(bar.items[0].accessibilityIdentifier() == "menu.app")
        #expect(bar.items[0].submenu?.items[0].accessibilityIdentifier() == "menu.app.hide-others")
    }

    @Test("1.9.2: an identifier a builder set is kept, and prefixes its children")
    func explicitIdentifiersKept() {
        let bar = NSMenu()
        bar.addItem(container("App", [item("Quit Test App", id: "menu.app.quit")]))
        let projects = container("Projects", [container("Add Project Panel", [item("Terminal")])])
        projects.submenu?.items[0].setAccessibilityIdentifier("menu.projects.panels")
        bar.addItem(projects)
        MenuAccessibility.identify(bar, prefix: "menu", isMainMenu: true)
        let ids = Set(all(bar).map(\.1))
        #expect(ids.contains("menu.app.quit"))
        #expect(ids.contains("menu.projects.panels"))
        #expect(ids.contains("menu.projects.panels.terminal"))
    }

    @Test("1.9.2: an identifier taken elsewhere in the tree gets a suffix, never a duplicate")
    func duplicatesSuffixed() {
        let bar = NSMenu()
        bar.addItem(container("App", []))
        bar.addItem(container("Window", [
            item("Center", id: "menu.window.center"),
            item("Center"),
            item("Untitled"),
            item("Untitled")
        ]))
        MenuAccessibility.identify(bar, prefix: "menu", isMainMenu: true)
        let ids = all(bar).map(\.1)
        #expect(Set(ids).count == ids.count)
        #expect(ids.contains("menu.window.center-2"))
        #expect(ids.contains("menu.window.untitled"))
        #expect(ids.contains("menu.window.untitled-2"))
    }

    @Test("1.9.2: an untitled item is named by its place, a separator not at all")
    func untitledAndSeparators() {
        let menu = NSMenu()
        menu.addItem(item("Open"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem())
        MenuAccessibility.identify(menu, prefix: "status-item", isMainMenu: false)
        #expect(menu.items[0].accessibilityIdentifier() == "status-item.open")
        #expect(menu.items[1].accessibilityIdentifier().isEmpty)
        #expect(menu.items[2].accessibilityIdentifier() == "status-item.item-3")
    }

    @Test("1.9.2: a status menu's items are status-item.<title>, with no app menu")
    func statusMenuPrefix() {
        let menu = NSMenu()
        menu.addItem(item("Quick Note"))
        menu.addItem(container("Recent", [item("First")]))
        MenuAccessibility.identify(menu, prefix: MenuAccessibility.statusItemPrefix, isMainMenu: false)
        #expect(menu.items[0].accessibilityIdentifier() == "status-item.quick-note")
        #expect(menu.items[1].accessibilityIdentifier() == "status-item.recent")
        #expect(menu.items[1].submenu?.items[0].accessibilityIdentifier() == "status-item.recent.first")
    }

    // MARK: - Items added later

    @Test("1.9.2: an item added to a tracked menu later gets an identifier")
    func addedLater() {
        let menu = NSMenu()
        menu.addItem(item("Open"))
        MenuAccessibility.track(statusMenu: menu)
        #expect(MenuAccessibility.shared.isTracking(menu))
        menu.addItem(item("Added Later"))
        #expect(menu.items[1].accessibilityIdentifier() == "status-item.added-later")
    }

    @Test("1.9.2: an item a delegate adds to a tracked submenu gets the submenu's prefix")
    func addedLaterInSubmenu() {
        let menu = NSMenu()
        menu.addItem(container("Window", []))
        MenuAccessibility.track(statusMenu: menu)
        let submenu = menu.items[0].submenu
        submenu?.addItem(item("Project One"))
        submenu?.insertItem(item("Fill"), at: 0)
        #expect(submenu?.items[1].accessibilityIdentifier() == "status-item.window.project-one")
        #expect(submenu?.items[0].accessibilityIdentifier() == "status-item.window.fill")
    }

    @Test("1.9.2: a rebuilt menu names its new items the same way")
    func rebuilt() {
        let menu = NSMenu()
        menu.addItem(item("Open"))
        MenuAccessibility.track(statusMenu: menu)
        menu.removeAllItems()
        menu.addItem(item("Open"))
        #expect(menu.items[0].accessibilityIdentifier() == "status-item.open")
    }

    @Test("1.9.2: a menu nobody tracks is left alone")
    func untrackedMenuUntouched() {
        let menu = NSMenu()
        menu.addItem(item("Context Item"))
        #expect(menu.items[0].accessibilityIdentifier().isEmpty)
    }

    // MARK: - The standard bar

    @Test("1.9.2: StandardMainMenu's bar has an identifier on every item and none twice")
    func standardBarComplete() {
        let bar = StandardMainMenu.make(.init(
            appName: "Test App",
            fileCommands: [MainMenuCommand("Open Thing…")],
            sections: [.init(title: "Notes", commands: [MainMenuCommand("Show Notes")])]
        ))
        let items = all(bar)
        #expect(items.filter { $0.1.isEmpty }.map { $0.0.title } == [])
        let ids = items.map(\.1)
        #expect(Set(ids).count == ids.count)
        #expect(bar.items.map { $0.accessibilityIdentifier() }
                == ["menu.app", "menu.file", "menu.edit", "menu.view", "menu.notes", "menu.window", "menu.help"])
        #expect(bar.items.allSatisfy { !$0.title.isEmpty })
    }
}
