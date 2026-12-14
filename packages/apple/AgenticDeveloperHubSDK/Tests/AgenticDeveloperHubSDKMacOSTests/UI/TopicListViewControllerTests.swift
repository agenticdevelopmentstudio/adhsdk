import XCTest
import AppKit
@testable import AgenticDeveloperHubSDKMacOS

/// `preferredWidth` drives the content-sized settings sidebar: it must reflect
/// the widest row so every topic title is fully disclosed and the width is
/// deterministic (never a remembered drag).
@MainActor
final class TopicListViewControllerTests: XCTestCase {

    private func makeLoaded() -> TopicListViewController {
        let controller = TopicListViewController()
        _ = controller.view // force loadView so the outline exists
        return controller
    }

    func testPreferredWidthGrowsWithTheLongestTitle() {
        let controller = makeLoaded()

        controller.setItems([TopicListItem(id: "1", title: "Hi")])
        let narrow = controller.preferredWidth()

        controller.setItems([TopicListItem(id: "1", title: "A considerably longer topic title")])
        let wide = controller.preferredWidth()

        XCTAssertGreaterThan(wide, narrow,
            "the sidebar width must expand to fit the longest row")
    }

    func testPreferredWidthUsesTheWidestRowNotTheFirst() {
        let controller = makeLoaded()
        controller.setItems([
            TopicListItem(id: "1", title: "A"),
            TopicListItem(id: "2", title: "The widest row of them all"),
            TopicListItem(id: "3", title: "B")
        ])
        let widest = controller.preferredWidth()

        controller.setItems([TopicListItem(id: "1", title: "The widest row of them all")])
        let single = controller.preferredWidth()

        XCTAssertEqual(widest, single, accuracy: 0.5,
            "width must be driven by the widest row regardless of its position")
    }

    /// Every topic list's outline is `topic-list`, so a coverage walk finds the
    /// list itself and not only its rows' labels.
    func testTheOutlineIsIdentifiedAsTopicList() throws {
        let controller = makeLoaded()
        let outline = try XCTUnwrap(findOutline(in: controller.view))
        XCTAssertEqual(TopicListViewController.outlineAccessibilityIdentifier, "topic-list")
        XCTAssertEqual(outline.accessibilityIdentifier(), "topic-list")
    }

    /// A scoped list (a settings topic's own list inside Settings' sidebar)
    /// takes its scope on the outline too, so a window that shows both lists
    /// has two addresses rather than one id twice.
    func testAScopedListsOutlineCarriesItsScope() throws {
        let controller = makeLoaded()
        controller.itemAccessibilityPrefix = TopicListViewController.itemAccessibilityPrefix(scope: "AI Connections")
        let outline = try XCTUnwrap(findOutline(in: controller.view))
        XCTAssertEqual(outline.accessibilityIdentifier(), "topic-list.ai-connections")
        controller.itemAccessibilityPrefix = TopicListViewController.defaultItemAccessibilityPrefix
        XCTAssertEqual(outline.accessibilityIdentifier(), "topic-list")
        XCTAssertEqual(TopicListViewController.outlineIdentifier(forItemPrefix: "custom."), "topic-list")
    }

    func testPreferredWidthIsPositiveWhenEmpty() {
        let controller = makeLoaded()
        controller.setItems([])
        XCTAssertGreaterThan(controller.preferredWidth(), 0,
            "even an empty list reserves its chrome padding")
    }

    private func cell(_ controller: TopicListViewController, row: Int) throws -> NSTableCellView {
        let outline = try XCTUnwrap(findOutline(in: controller.view))
        let delegate = try XCTUnwrap(outline.delegate)
        let view = delegate.outlineView?(outline, viewFor: nil, item: outline.item(atRow: row) as Any)
        return try XCTUnwrap(view as? NSTableCellView)
    }

    private func findOutline(in view: NSView) -> NSOutlineView? {
        if let outline = view as? NSOutlineView { return outline }
        for sub in view.subviews { if let found = findOutline(in: sub) { return found } }
        return nil
    }

    private func badgeLabel(in cell: NSTableCellView) -> NSTextField? {
        cell.subviews.compactMap { $0 as? NSTextField }.first { $0 !== cell.textField }
    }

    private func isBold(_ field: NSTextField?) -> Bool {
        guard let font = field?.font else { return false }
        return NSFontManager.shared.traits(of: font).contains(.boldFontMask)
    }

    /// topic-list-030: a badge trails the label; an emphasized label is bold.
    func testBadgeAndEmphasisAreRendered() throws {
        let controller = makeLoaded()
        controller.setItems([
            TopicListItem(id: "1", title: "main", badge: "↑2 ↓1", isEmphasized: true),
            TopicListItem(id: "2", title: "dev")
        ])

        let main = try cell(controller, row: 0)
        let mainBadge = try XCTUnwrap(badgeLabel(in: main))
        XCTAssertEqual(mainBadge.stringValue, "↑2 ↓1")
        XCTAssertFalse(mainBadge.isHidden)
        XCTAssertEqual(mainBadge.accessibilityIdentifier(), "topic-list.item.main.badge")
        XCTAssertTrue(isBold(main.textField))

        let dev = try cell(controller, row: 1)
        XCTAssertEqual(badgeLabel(in: dev)?.isHidden, true)
        XCTAssertFalse(isBold(dev.textField))
    }

    /// Phase 5 (5.9): a row's icon is decoration; VoiceOver read its symbol
    /// description ("CPU chip") after the title it sits left of.
    func testARowsIconIsNotAnAccessibilityElement() throws {
        let controller = makeLoaded()
        controller.setItems([
            TopicListItem(id: "1", title: "Claude",
                          icon: NSImage(systemSymbolName: "cpu", accessibilityDescription: nil))
        ])
        let row = try cell(controller, row: 0)
        let icon = try XCTUnwrap(row.imageView)
        XCTAssertFalse(icon.isAccessibilityElement())
        XCTAssertEqual(row.textField?.stringValue, "Claude")
        let children = row.accessibilityChildren() ?? []
        XCTAssertFalse(children.contains { ($0 as? NSView) === icon },
                       "the cell still lists its icon as an element")
        XCTAssertFalse(children.contains { ($0 as? NSCell)?.controlView === icon },
                       "the cell still lists its icon's cell as an element")
        let navigation = row.accessibilityChildrenInNavigationOrder() ?? []
        XCTAssertFalse(navigation.contains { ($0 as? NSView) === icon },
                       "VoiceOver's navigation order still reaches the icon")
    }

    /// 1.9: no two rows of one list share an identifier. A repeated title is
    /// qualified by its section; a unique one keeps its plain id.
    func testRepeatedTitlesGetDistinctIdentifiers() throws {
        let sections = [
            TopicListSection(title: nil, items: [
                TopicListItem(id: "1", title: "General"),
                TopicListItem(id: "2", title: "Appearance")]),
            TopicListSection(title: "Coding Partner", items: [
                TopicListItem(id: "3", title: "General")]),
            TopicListSection(title: nil, items: [
                TopicListItem(id: "4", title: "General")])
        ]
        XCTAssertEqual(TopicListViewController.itemAccessibilityIDs(for: sections), [
            "topic-list.item.general",
            "topic-list.item.appearance",
            "topic-list.item.coding-partner.general",
            "topic-list.item.general-2"
        ])

        let controller = makeLoaded()
        controller.setSections(sections)
        let partnerGeneral = try cell(controller, row: 3)
        XCTAssertEqual(partnerGeneral.textField?.accessibilityIdentifier(),
                       "topic-list.item.coding-partner.general")
    }

    /// 1.9: two lists in one window (the Settings sidebar and the Themes
    /// topic's list of themes) both had a Terminal row, and both called it
    /// `topic-list.item.terminal`. A scoped list names its rows under its
    /// own prefix, so the two no longer share an address.
    func testAScopedListNamesItsRowsUnderItsPrefix() throws {
        let sections = [TopicListSection(title: nil, items: [
            TopicListItem(id: "1", title: "Terminal"),
            TopicListItem(id: "2", title: "Dark")])]
        XCTAssertEqual(
            TopicListViewController.itemAccessibilityIDs(
                for: sections, prefix: TopicListViewController.itemAccessibilityPrefix(scope: "Themes")),
            ["topic-list.themes.item.terminal", "topic-list.themes.item.dark"])

        let controller = makeLoaded()
        controller.setSections(sections)
        controller.itemAccessibilityPrefix = TopicListViewController.itemAccessibilityPrefix(scope: "Themes")
        let terminal = try cell(controller, row: 0)
        XCTAssertEqual(terminal.textField?.accessibilityIdentifier(), "topic-list.themes.item.terminal",
                       "changing the prefix renames rows already on screen")
    }

    func testItemAccessibilityPrefixForAScope() {
        XCTAssertEqual(TopicListViewController.itemAccessibilityPrefix(scope: "AI Coding Partner"),
                       "topic-list.ai-coding-partner.item.")
        XCTAssertEqual(TopicListViewController.itemAccessibilityPrefix(scope: ""),
                       TopicListViewController.defaultItemAccessibilityPrefix,
                       "a scope with nothing to slug keeps the default")
    }

    /// A nested settings panel scopes its own list by its title, so its rows
    /// never collide with the settings window's sidebar.
    func testANestedSettingsPanelScopesItsList() {
        let panel = ComposableSettings.SettingsPanelSplitViewController(
            with: ComposableSettings.SettingsPanelDescriptor(title: "Themes"))
        XCTAssertEqual(panel.listViewController.itemAccessibilityPrefix, "topic-list.themes.item.")
        XCTAssertEqual(ComposableSettings.SplitViewController().listViewController.itemAccessibilityPrefix,
                       "topic-list.item.", "the window's own sidebar keeps the plain prefix")
    }

    /// topic-list-031: the preferred width makes room for a badge.
    func testPreferredWidthIncludesTheBadge() {
        let controller = makeLoaded()
        controller.setItems([TopicListItem(id: "1", title: "main")])
        let plain = controller.preferredWidth()

        controller.setItems([TopicListItem(id: "1", title: "main", badge: "↑12 ↓34")])
        XCTAssertGreaterThan(controller.preferredWidth(), plain)
    }

    /// Review V13-c: a selection made before the view loads is not lost.
    func testASelectionMadeBeforeTheViewLoadsIsApplied() {
        let controller = TopicListViewController()
        var reported = 0
        controller.onSelect = { _ in reported += 1 }
        controller.setItems([TopicListItem(id: "1", title: "A"), TopicListItem(id: "2", title: "B")])
        controller.selectItem(withId: "2")
        controller.setItems([TopicListItem(id: "1", title: "A"), TopicListItem(id: "2", title: "Bee")])

        _ = controller.view

        XCTAssertEqual(controller.selectedItem?.id, "2")
        XCTAssertEqual(reported, 0, "a programmatic selection fires no callback")
    }

    // MARK: - Context menus and double-click

    private func menuWith(_ title: String) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: ""))
        return menu
    }

    private func loadedWithSections() -> TopicListViewController {
        let controller = makeLoaded()
        controller.setSections([
            TopicListSection(title: "Branches", items: [TopicListItem(id: "b1", title: "main")]),
            TopicListSection(title: "Tags", items: [TopicListItem(id: "t1", title: "v1")])
        ])
        return controller
    }

    /// topic-list-032: an item row's menu is itemMenuProvider's, a header row's is
    /// headerMenuProvider's, each given what the row shows.
    func testContextMenuAsksTheProviderForTheRowsKind() {
        let controller = loadedWithSections()
        var askedItems: [String] = []
        var askedHeaders: [String] = []
        controller.itemMenuProvider = { item in
            askedItems.append(item.id)
            return self.menuWith("item \(item.id)")
        }
        controller.headerMenuProvider = { title in
            askedHeaders.append(title)
            return title == "Tags" ? self.menuWith("header \(title)") : nil
        }

        XCTAssertNil(controller.contextMenu(forRow: 0), "the provider declined the Branches header")
        XCTAssertEqual(controller.contextMenu(forRow: 1)?.items.map(\.title), ["item b1"])
        XCTAssertEqual(controller.contextMenu(forRow: 2)?.items.map(\.title), ["header Tags"])
        XCTAssertEqual(controller.contextMenu(forRow: 3)?.items.map(\.title), ["item t1"])
        XCTAssertNil(controller.contextMenu(forRow: 4))
        XCTAssertNil(controller.contextMenu(forRow: -1))
        XCTAssertEqual(askedItems, ["b1", "t1"])
        XCTAssertEqual(askedHeaders, ["Branches", "Tags"])
    }

    /// A header's label offers its header's menu to AXShowMenu, which AppKit's group row
    /// does not: it asks headerMenuProvider for that header, and declines when it has none.
    func testAHeaderLabelOffersItsHeadersMenuToAccessibility() throws {
        let controller = loadedWithSections()
        var asked: [String] = []
        controller.headerMenuProvider = { title in
            asked.append(title)
            return nil
        }
        // Header cells are pooled, so each label is asked as soon as it is laid out.
        let branches = try XCTUnwrap(cell(controller, row: 0).textField as? TopicListHeaderLabel)
        XCTAssertFalse(branches.accessibilityPerformShowMenu())
        let tags = try XCTUnwrap(cell(controller, row: 2).textField as? TopicListHeaderLabel)
        XCTAssertNil(tags.menuProvider?())
        XCTAssertEqual(asked, ["Branches", "Tags"])
    }

    /// topic-list-033: with no providers set, no row has a menu.
    func testNoProvidersMeansNoMenus() {
        let controller = loadedWithSections()
        for row in 0..<4 { XCTAssertNil(controller.contextMenu(forRow: row)) }
    }

    /// topic-list-034: a double-clicked item row reaches onDoubleClick; a header row does not.
    func testDoubleClickReportsItemRowsOnly() {
        let controller = loadedWithSections()
        var clicked: [String] = []
        controller.onDoubleClick = { clicked.append($0.id) }
        for row in [0, 1, 2, 3, 9] { controller.doubleClick(row: row) }
        XCTAssertEqual(clicked, ["b1", "t1"])
    }

    /// topic-list-035: the outline view carries the menu the providers fill and sends its
    /// double-click to the list; opening the menu with no row clicked leaves it empty.
    func testOutlineCarriesTheMenuAndTheDoubleClick() throws {
        let controller = loadedWithSections()
        controller.itemMenuProvider = { _ in self.menuWith("unused") }
        let outline = try XCTUnwrap(findOutline(in: controller.view))
        let menu = try XCTUnwrap(outline.menu)
        XCTAssertTrue(outline.target === controller)
        XCTAssertNotNil(outline.doubleAction)
        controller.menuNeedsUpdate(menu)
        XCTAssertTrue(menu.items.isEmpty, "clickedRow is -1 outside a click")
    }

    // MARK: - Drag and drop

    private func pasteboard(with payload: String?) -> NSPasteboard {
        let board = NSPasteboard(name: NSPasteboard.Name("topic-list-test-\(UUID().uuidString)"))
        board.clearContents()
        if let payload { board.setString(payload, forType: TopicListViewController.itemPasteboardType) }
        return board
    }

    /// topic-list-036: an item row the provider gives a payload is dragged with it under
    /// the list's pasteboard type; a declined item, a header and a row outside give none.
    func testDragWritesThePayloadForDraggableItemsOnly() {
        let controller = loadedWithSections()
        XCTAssertNil(controller.pasteboardWriter(forRow: 1), "no provider, nothing is draggable")
        controller.dragPayloadProvider = { $0.id == "b1" ? "payload-\($0.id)" : nil }

        let writer = controller.pasteboardWriter(forRow: 1)
        XCTAssertEqual(writer?.string(forType: TopicListViewController.itemPasteboardType), "payload-b1")
        XCTAssertNil(controller.pasteboardWriter(forRow: 3), "the provider declined t1")
        XCTAssertNil(controller.pasteboardWriter(forRow: 0), "a header row is never dragged")
        XCTAssertNil(controller.pasteboardWriter(forRow: 7))
    }

    /// topic-list-037: a drop is offered only on an item row the validator accepts, and
    /// delivering it hands onDrop the payload and the row's item.
    func testDropIsValidatedAndDelivered() {
        let controller = loadedWithSections()
        let board = pasteboard(with: "refs/heads/x")
        XCTAssertFalse(controller.canDrop(pasteboard: board, onRow: 1), "no validator, no drop")

        var validated: [String] = []
        controller.dropValidator = { payload, target in
            validated.append("\(payload)>\(target.id)")
            return target.id == "b1"
        }
        var dropped: [String] = []
        controller.onDrop = { payload, target in dropped.append("\(payload)>\(target.id)") }

        XCTAssertTrue(controller.canDrop(pasteboard: board, onRow: 1))
        XCTAssertFalse(controller.canDrop(pasteboard: board, onRow: 3), "the validator refused t1")
        XCTAssertFalse(controller.canDrop(pasteboard: board, onRow: 0), "a header takes no drop")
        XCTAssertFalse(controller.canDrop(pasteboard: pasteboard(with: nil), onRow: 1), "no payload")
        XCTAssertFalse(controller.drop(pasteboard: board, onRow: 3))
        XCTAssertTrue(controller.drop(pasteboard: board, onRow: 1))
        XCTAssertEqual(dropped, ["refs/heads/x>b1"])
        XCTAssertTrue(validated.contains("refs/heads/x>t1"))
    }

    /// topic-list-038: the outline accepts the list's pasteboard type once loaded.
    func testOutlineRegistersForTheItemType() throws {
        let controller = loadedWithSections()
        let outline = try XCTUnwrap(findOutline(in: controller.view))
        XCTAssertTrue(outline.registeredDraggedTypes.contains(TopicListViewController.itemPasteboardType))
    }
}
