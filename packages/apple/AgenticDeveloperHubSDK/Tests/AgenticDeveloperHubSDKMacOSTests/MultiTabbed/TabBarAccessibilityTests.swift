import AgenticDeveloperHubSDKCore
import AppKit
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// A tab bar published one address per tab — the close button — so the
/// accessibility tree offered a way to destroy a tab and no way to choose one.
/// Every driven check that turns on *switching* tabs was therefore unwritable,
/// including the one the Document pane exists to satisfy: clicking between two
/// tabs holding different numbers of editors must not change the pane's width.
///
/// These pin the address, the press, and the one thing the press has to leave
/// behind — the close button that was there before it.
@MainActor
final class TabBarAccessibilityTests: XCTestCase {

    private func makeController() -> MultiTabbedViewController {
        let controller = MultiTabbedViewController()
        controller.loadViewIfNeeded()
        controller.view.frame = NSRect(x: 0, y: 0, width: 900, height: 600)
        return controller
    }

    private func makeContent() -> NSViewController {
        let content = NSViewController()
        content.view = NSView()
        return content
    }

    @discardableResult
    private func addTitleTab(
        _ title: String,
        id: UUID = UUID(),
        to controller: MultiTabbedViewController
    ) -> UUID {
        controller.addTab(.init(id: id, item: .title(title), viewController: makeContent()), on: .top)
        return id
    }

    /// Every view in the bar carrying an accessibility identifier, found by
    /// walking rather than by index: the bar's internal view nesting is its own
    /// business and is not what these tests are about.
    private func identified(in controller: MultiTabbedViewController) -> [String: NSView] {
        guard let bar = controller.tabBars[.top] else { return [:] }
        var found: [String: NSView] = [:]
        func walk(_ view: NSView) {
            let id = view.accessibilityIdentifier()
            if !id.isEmpty {
                found[id] = view
            }
            view.subviews.forEach(walk)
        }
        walk(bar)
        return found
    }

    private func tabElement(
        _ id: UUID,
        in controller: MultiTabbedViewController
    ) throws -> NSView {
        try XCTUnwrap(identified(in: controller)["tab-bar.select.\(id.uuidString)"],
                      "no addressable tab for \(id)")
    }

    // MARK: - The address

    func testEachTabIsAddressableByItsOwnIdentifier() throws {
        let controller = makeController()
        let first = addTitleTab("One", to: controller)
        let second = addTitleTab("Two", to: controller)

        let ids = Set(identified(in: controller).keys)

        XCTAssertTrue(ids.contains("tab-bar.select.\(first.uuidString)"))
        XCTAssertTrue(ids.contains("tab-bar.select.\(second.uuidString)"))
        XCTAssertNotEqual(first, second, "two tabs, two addresses")
    }

    func testATabIsAButtonLabelledByItsTitle() throws {
        let controller = makeController()
        let id = addTitleTab("Readme.md", to: controller)

        let tab = try tabElement(id, in: controller)

        XCTAssertTrue(tab.isAccessibilityElement())
        XCTAssertEqual(tab.accessibilityRole(), .button)
        XCTAssertEqual(tab.accessibilityTitle(), "Readme.md")
    }

    func testRetitlingATabRelabelsIt() throws {
        let controller = makeController()
        let id = addTitleTab("Untitled", to: controller)

        controller.renameTab(id: id, title: "Notes.md")

        XCTAssertEqual(try tabElement(id, in: controller).accessibilityTitle(), "Notes.md")
    }

    // MARK: - The press

    /// The whole point: a press selects, exactly as a click does, so a driven
    /// check can switch tabs without synthesizing a click at a screen point.
    func testPressingATabSelectsIt() throws {
        let controller = makeController()
        let first = addTitleTab("One", to: controller)
        let second = addTitleTab("Two", to: controller)
        XCTAssertEqual(controller.selectedTabID(on: .top), first, "the first tab starts selected")

        _ = try tabElement(second, in: controller).accessibilityPerformPress()

        XCTAssertEqual(controller.selectedTabID(on: .top), second)
    }

    /// A press that returned successfully and selected nothing would be
    /// indistinguishable from one that worked, so the selected tab has to say
    /// so where the driver can read it.
    func testTheSelectedTabSaysSoAndTheOthersSayTheyAreNot() throws {
        let controller = makeController()
        let first = addTitleTab("One", to: controller)
        let second = addTitleTab("Two", to: controller)

        XCTAssertEqual(try tabElement(first, in: controller).accessibilityValue() as? Bool, true)
        XCTAssertEqual(try tabElement(second, in: controller).accessibilityValue() as? Bool, false)

        controller.selectTab(id: second, on: .top)

        XCTAssertEqual(try tabElement(first, in: controller).accessibilityValue() as? Bool, false)
        XCTAssertEqual(try tabElement(second, in: controller).accessibilityValue() as? Bool, true)
    }

    // MARK: - What becoming an element must not cost

    /// An accessibility element's subviews stop being published in its place, so
    /// the close button had to be republished deliberately. `tab-bar.close.<id>`
    /// is an address that already existed; gaining one must not lose one.
    func testTheCloseButtonIsStillPublishedUnderTheTab() throws {
        let controller = makeController()
        let id = addTitleTab("One", to: controller)

        let tab = try tabElement(id, in: controller)
        let children = tab.accessibilityChildren() ?? []

        // One element, the button's own (its cell when the view is ignored),
        // never the ignored view above it carrying the same identifier again.
        XCTAssertEqual(
            children.map { ($0 as? NSAccessibilityProtocol)?.accessibilityIdentifier() },
            ["tab-bar.close.\(id.uuidString)"])
        let button = (children.first as? NSButton)
            ?? ((children.first as? NSCell)?.controlView as? NSButton)
        // tab-bar-view-044: the tooltip names the action.
        XCTAssertEqual(button?.toolTip, "Close Tab")
    }

    /// A hosted tab's bar content is a view controller the host supplied, with
    /// identifiers of its own that callers already address. The tab is a tab
    /// button like any other (tab-bar-view **hosted-item-is-a-tab-button**),
    /// and what the host put inside it is republished as the button's
    /// children, so its identifiers still reach the tree.
    func testAHostedTabIsATabButtonThatKeepsTheHostsContent() throws {
        let controller = makeController()
        let hosted = NSViewController()
        let label = NSTextField(labelWithString: "feature/branch").accessibilityID("hosted.label")
        hosted.view = NSView().accessibilityID("hosted.content")
        hosted.view.addSubview(label)
        let id = UUID()
        controller.addTab(
            .init(id: id, item: .viewController(hosted), viewController: makeContent()),
            on: .top)

        let views = identified(in: controller)

        let tab = try XCTUnwrap(views["tab-bar.select.\(id.uuidString)"],
                                "a hosted tab is addressable as a tab button")
        XCTAssertTrue(tab.isAccessibilityElement())
        XCTAssertEqual(tab.accessibilityRole(), .button)
        XCTAssertEqual(tab.accessibilityTitle(), "feature/branch", "titled by its first text")
        XCTAssertNotNil(views["hosted.content"], "the host's own identifier survives")
        let children = tab.accessibilityChildren() ?? []
        XCTAssertTrue(children.contains { ($0 as? NSView) === label || ($0 as? NSCell)?.controlView === label },
                      "the host's labels are the button's children")
    }
    // MARK: - Stable across launches (applescript-read-write 1.9)

    /// A tab given a fixed key is addressed by it, not by its id, so a tab whose
    /// id is made fresh each time it is built keeps its identifiers on the next
    /// launch.
    func testATabWithAKeyIsAddressedByTheKey() throws {
        let controller = makeController()
        let id = UUID()
        controller.addTab(.init(id: id, item: .title("Preview"), viewController: makeContent(),
                                accessibilityKey: "notations-pane.preview"), on: .top)
        let ids = Set(identified(in: controller).keys)
        XCTAssertTrue(ids.contains("tab-bar.select.notations-pane.preview"))
        XCTAssertTrue(ids.contains("tab-bar.close.notations-pane.preview"))
        XCTAssertFalse(ids.contains("tab-bar.select.\(id.uuidString)"), "the key replaces the id")
    }

    /// The same keyed tab built in a second controller — the next launch —
    /// carries the same identifiers, although its id is new.
    func testAKeyedTabKeepsItsIdentifiersAcrossTwoBuilds() {
        func build() -> Set<String> {
            let controller = makeController()
            controller.addTab(.init(item: .title("Markdown"), viewController: makeContent(),
                                    accessibilityKey: "markdown-pane.markdown"), on: .top)
            return Set(identified(in: controller).keys.filter { $0.hasPrefix("tab-bar.") })
        }
        XCTAssertEqual(build(), build())
    }

    /// No key: the id, as before, which is stable for a tab whose id is persisted.
    func testATabWithoutAKeyIsAddressedByItsID() {
        let tab = MultiTabbedViewController.Tab(title: "One", viewController: makeContent())
        XCTAssertEqual(tab.accessibilityScope, tab.id.uuidString)
        let keyed = MultiTabbedViewController.Tab(title: "One", viewController: makeContent(),
                                                  accessibilityKey: "k")
        XCTAssertEqual(keyed.accessibilityScope, "k")
    }

    /// The Markdown pane's two tabs are keyed by surface, never by their
    /// per-instance ids.
    func testTheMarkdownPaneKeysItsTabsBySurface() {
        XCTAssertEqual(MarkdownPaneViewController.tabKeyPrefix(forLayoutID: "notations-pane.layout"), "notations-pane")
        XCTAssertEqual(MarkdownPaneViewController.tabKeyPrefix(forLayoutID: "document.markdown-layout"),
                       "document.markdown")
        XCTAssertEqual(MarkdownPaneViewController.tabKeyPrefix(forLayoutID: "custom"), "custom")
        let first = MarkdownPaneViewController(accessibilityID: "notations-pane.layout")
        let second = MarkdownPaneViewController(accessibilityID: "notations-pane.layout")
        XCTAssertEqual(first.markdownTabKey, "notations-pane.markdown")
        XCTAssertEqual(first.previewTabKey, "notations-pane.preview")
        XCTAssertEqual(first.markdownTabKey, second.markdownTabKey)
        XCTAssertEqual(MarkdownPaneViewController().previewTabKey, "markdown-pane.preview")
    }

    /// A host that can show several Markdown editors in one window passes its
    /// own prefix, so each editor's tabs carry their own keys.
    func testAHostNamedPrefixKeysTheTabsPerEditor() {
        let first = MarkdownPaneViewController(accessibilityID: "document.A.markdown-layout",
                                               tabKeyPrefix: "document.A")
        let second = MarkdownPaneViewController(accessibilityID: "document.B.markdown-layout",
                                                tabKeyPrefix: "document.B")
        XCTAssertEqual(first.markdownTabKey, "document.A.markdown")
        XCTAssertEqual(first.previewTabKey, "document.A.preview")
        XCTAssertEqual(second.markdownTabKey, "document.B.markdown")
        XCTAssertNotEqual(first.previewTabKey, second.previewTabKey)
    }
}
