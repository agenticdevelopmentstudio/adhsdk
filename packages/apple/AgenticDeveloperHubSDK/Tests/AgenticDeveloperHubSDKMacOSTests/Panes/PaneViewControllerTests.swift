import AppKit
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

@MainActor
final class PaneViewControllerTests: XCTestCase {

    /// Windows created by `loadedPane` to give the pane's view a real window —
    /// `NSPopover.show` (the minimize picker) throws "view has no window"
    /// without one. Held here, the same way `ChatViewFocusTests` holds its own,
    /// and torn down after each test.
    private var windows: [NSWindow] = []

    override func tearDown() async throws {
        for window in windows { window.orderOut(nil) }
        windows = []
        try await super.tearDown()
    }

    /// Content that opts into everything, so each surface can be shown to be
    /// driven by the protocol.
    private final class RichContent: NSViewController,
        PaneTitleProviding, PaneAccessoryProviding, PaneOptionsProviding,
        PaneMinimizedRepresenting, PaneSearchable, PaneSelectionDescribing {

        var paneTitle = "Files" { didSet { onPaneTitleChange?() } }
        var onPaneTitleChange: (() -> Void)?
        var paneSelectionDescription: String? = "src/main.swift" {
            didSet { onPaneSelectionChange?() }
        }
        var onPaneSelectionChange: (() -> Void)?
        let paneSearchPlaceholder = "Filter files"
        private(set) var receivedQueries: [String] = []
        let accessory = NSButton()
        /// Held rather than built fresh per call, so a test can assert the pane
        /// hands back *these* rows and not merely two of something.
        let optionRows = [NSButton(), NSButton()]
        private(set) var optionRowsBuilt = 0

        func makePaneAccessoryViews() -> [NSView] { [accessory] }
        func makePaneOptionRows() -> [NSView] {
            optionRowsBuilt += 1
            return optionRows
        }
        var paneMinimizedSymbolName: String { "folder" }
        var paneMinimizedTooltip: String { "Files" }
        func paneSearch(for query: String) { receivedQueries.append(query) }
    }

    /// Content that opts into nothing — the reason every fallback exists.
    private final class BareContent: NSViewController {}

    private final class TestPane: PaneViewController {
        let content: NSViewController
        init(content: NSViewController, stateStore: PaneStateStore = EphemeralPaneStateStore()) {
            self.content = content
            super.init(stateStore: stateStore)
        }
        override func makeContentViewController() -> NSViewController? { content }
        override var fallbackTitle: String { "Untitled Pane" }
    }

    private final class SpyHost: PaneHost {
        var edges: Set<PaneEdge> = [.leading, .trailing]
        private(set) var closes = 0
        private(set) var zooms = 0
        private(set) var restores = 0
        private(set) var minimizeRequests: [PaneEdge] = []

        func paneDidRequestClose(_ pane: PaneViewController) { closes += 1 }
        func paneDidRequestZoom(_ pane: PaneViewController) { zooms += 1 }
        func paneDidRequestRestore(_ pane: PaneViewController) { restores += 1 }
        func paneDidRequestMinimize(_ pane: PaneViewController, to edge: PaneEdge) {
            minimizeRequests.append(edge)
        }
        func availableMinimizeEdges(for pane: PaneViewController) -> Set<PaneEdge> { edges }
    }

    private func loadedPane(
        content: NSViewController,
        store: PaneStateStore = EphemeralPaneStateStore()
    ) -> (TestPane, SpyHost) {
        let pane = TestPane(content: content, stateStore: store)
        let host = SpyHost()
        pane.host = host
        pane.loadViewIfNeeded()

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = pane.view
        windows.append(window)

        return (pane, host)
    }

    // MARK: - Mounting

    func testTheContentIsAChildAndTheTitleBarIsOnTop() {
        let (pane, _) = loadedPane(content: RichContent())
        XCTAssertTrue(pane.children.contains { $0 === pane.contentViewController })
        XCTAssertTrue(pane.view.subviews.contains { $0 === pane.titleBar })
        XCTAssertEqual(pane.view.accessibilityIdentifier(), "pane.\(pane.paneChromeID)")
    }

    /// Each pane is its own group, named by its title, so VoiceOver reads one
    /// pane through before the next instead of sorting both panes' controls
    /// together by position.
    func testThePaneIsAGroupNamedByItsTitle() {
        let (pane, _) = loadedPane(content: RichContent())
        XCTAssertTrue(pane.view.isAccessibilityElement())
        XCTAssertEqual(pane.view.accessibilityRole(), .group)
        XCTAssertEqual(pane.view.accessibilityLabel(), pane.titleBar.title)
        XCTAssertFalse(pane.titleBar.title.isEmpty)
    }

    // MARK: - Clamped to the container

    /// A pane whose split divides the width its container has passes that on to
    /// its chrome. The title bar's intrinsic widths reach the enclosing split
    /// through a required chain and land there as a floor — one per pane, so a
    /// tab holding four editors widens the pane the tab lives in.
    ///
    /// The gear is the ordering hazard: `installGear()` runs in `viewDidLoad`,
    /// after the flag was set, so a bar that only relaxed what it held at the
    /// time would let the gear back in.
    func testAClampedPanesChromeAsksForNoWidthOfItsOwn() {
        let pane = TestPane(content: RichContent())
        pane.clampsToContainer = true
        pane.loadViewIfNeeded()

        let yielding = NSLayoutConstraint.Priority(rawValue: 1)
        XCTAssertEqual(
            pane.titleBar.contentCompressionResistancePriority(for: .horizontal), yielding)
        XCTAssertEqual(
            pane.titleBar.controls.closeButton
                .contentCompressionResistancePriority(for: .horizontal),
            yielding,
            "the dots are the demand a narrow pane cannot satisfy")
        XCTAssertEqual(
            pane.titleBar.gearView?.contentCompressionResistancePriority(for: .horizontal),
            yielding,
            "the gear is installed after the flag is set")
    }

    /// The default, and why it is the default: a window's own pane asks the
    /// window for the width its chrome needs, because the window can grow.
    func testAnUnclampedPanesChromeKeepsItsWidthDemands() {
        let (pane, _) = loadedPane(content: RichContent())

        XCTAssertFalse(pane.clampsToContainer)
        XCTAssertGreaterThan(
            pane.titleBar.controls.closeButton
                .contentCompressionResistancePriority(for: .horizontal),
            NSLayoutConstraint.Priority(rawValue: 1))
    }

    // MARK: - Hidden title bar

    /// How far the content's top sits below the pane's top.
    private func contentTopGap(of pane: PaneViewController) throws -> CGFloat {
        pane.view.layoutSubtreeIfNeeded()
        let content = try XCTUnwrap(pane.contentViewController?.view)
        let frame = pane.view.convert(content.bounds, from: content)
        return pane.view.bounds.maxY - frame.maxY
    }

    /// Where the content's top sits with no title bar: the pane's own
    /// `contentInset` and the app-wide pane-content spacing the pane applies
    /// itself (`contentSpacingInsets`, 10pt by default from
    /// `UserSettings.paneContentSpacingTop`) — and nothing for the bar. Read
    /// back from the pane rather than spelled, because the spacing is a user
    /// setting and the test must not depend on what the machine has it set to.
    private func barlessTopGap(of pane: PaneViewController) -> CGFloat {
        pane.contentInset + pane.contentSpacingInsets.top
    }

    /// The bar is hidden *and* the content starts at the top: the bar's
    /// required height would otherwise leave a 26pt gap where it was. The
    /// pane-content spacing still holds the content off the top edge, as it
    /// does every other edge.
    func testAPaneWithoutATitleBarLaysItsContentFromTheTop() throws {
        let pane = TestPane(content: RichContent())
        pane.showsTitleBar = false
        pane.loadViewIfNeeded()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = pane.view
        windows.append(window)

        XCTAssertTrue(pane.titleBar.isHidden)
        XCTAssertEqual(try contentTopGap(of: pane), barlessTopGap(of: pane), accuracy: 0.5)
    }

    /// Stamped after the view loaded — which is when a split stamps a pane it
    /// already holds — the switch still re-lays the content, both ways.
    func testHidingTheTitleBarAfterLoadMovesTheContentUpAndBack() throws {
        let (pane, _) = loadedPane(content: RichContent())
        let withBar = try contentTopGap(of: pane)
        XCTAssertGreaterThan(withBar, barlessTopGap(of: pane), "the bar holds the content down")

        pane.showsTitleBar = false
        XCTAssertTrue(pane.titleBar.isHidden)
        XCTAssertEqual(try contentTopGap(of: pane), barlessTopGap(of: pane), accuracy: 0.5)

        pane.showsTitleBar = true
        XCTAssertFalse(pane.titleBar.isHidden)
        XCTAssertEqual(try contentTopGap(of: pane), withBar, accuracy: 0.5)
    }

    /// Restoring from a minimize puts the chrome back — but not a bar the pane
    /// was told not to have.
    func testRestoringDoesNotReShowAHiddenTitleBar() {
        let (pane, _) = loadedPane(content: RichContent())
        pane.showsTitleBar = false
        pane.setMinimized(to: .top)
        XCTAssertTrue(pane.titleBar.isHidden)
        pane.setMinimized(to: nil)
        XCTAssertTrue(pane.titleBar.isHidden)
    }

    // MARK: - Title

    func testTitleComesFromTheContentAndFollowsItsChanges() {
        let content = RichContent()
        let (pane, _) = loadedPane(content: content)
        XCTAssertEqual(pane.resolvedTitle, "Files")
        XCTAssertEqual(pane.titleBar.title, "Files")

        content.paneTitle = "Sources"
        XCTAssertEqual(pane.titleBar.title, "Sources",
                       "the pane installed its own callback rather than polling")
    }

    func testContentWithNoTitleFallsBackToTheSubclassesName() {
        let (pane, _) = loadedPane(content: BareContent())
        XCTAssertEqual(pane.resolvedTitle, "Untitled Pane")
        XCTAssertEqual(pane.titleBar.title, "Untitled Pane")
    }

    // MARK: - Accessories and options

    func testAccessoriesAndOptionRowsComeFromTheContent() {
        let content = RichContent()
        let (pane, _) = loadedPane(content: content)
        XCTAssertEqual(pane.titleBar.accessoryViews.count, 1)
        XCTAssertTrue(pane.titleBar.accessoryViews.first === content.accessory)

        // Only the content's own rows: spacing is app-wide, set in Settings,
        // never per pane. Asserted by identity, so two generic rows cannot
        // pass on the count alone.
        let rows = pane.makeOptionRows()
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(rows[0] === content.optionRows[0])
        XCTAssertTrue(rows[1] === content.optionRows[1])
    }

    func testBareContentGetsNoAccessoriesAndNoOptionRows() {
        let (pane, _) = loadedPane(content: BareContent())
        XCTAssertTrue(pane.titleBar.accessoryViews.isEmpty)
        XCTAssertTrue(pane.makeOptionRows().isEmpty)
    }

    func testTheGearIsInTheTitleBarsTrailingSlot() {
        let (pane, _) = loadedPane(content: RichContent())
        XCTAssertNotNil(pane.titleBar.gearView)
        XCTAssertFalse(pane.titleBar.gearView?.isHidden ?? true)
    }

    /// Content with option rows gets `Settings…`, the one way to reach them.
    func testAPaneWithOptionsHasSettings() {
        let (pane, _) = loadedPane(content: RichContent())

        let menu = pane.makeOptionsMenu()
        XCTAssertEqual(menu.items.count, 1)
        XCTAssertEqual(menu.items.first?.title, "Settings…")
        XCTAssertEqual(menu.items.first?.accessibilityIdentifier(), "pane.options.settings")
    }

    /// Deciding whether to show the gear never builds the rows: building them has side effects.
    func testTheGearIsDecidedWithoutBuildingTheRows() {
        let content = RichContent()
        let (pane, _) = loadedPane(content: content)
        pane.refreshGearVisibility()
        _ = pane.makeOptionsMenu()

        XCTAssertFalse(pane.titleBar.gearView?.isHidden ?? true)
        XCTAssertEqual(content.optionRowsBuilt, 0)
    }

    /// A pane with nothing to offer has an empty menu, so no gear: only UI
    /// that has content is shown.
    func testABarePaneHasNoGear() {
        let (pane, _) = loadedPane(content: BareContent())

        XCTAssertEqual(pane.makeOptionsMenu().numberOfItems, 0)
        XCTAssertFalse(pane.hasOptionsMenu)
        XCTAssertTrue(pane.titleBar.gearView?.isHidden ?? true)
    }

    /// A pane's own items make the menu; with no option rows there is no
    /// `Settings…` and so nothing to separate. Every item is enabled on its own
    /// say-so, since a menu raised from a button has nothing to validate it.
    func testAPanesOwnItemsWithoutOptionsHaveNoSettings() {
        final class ItemPane: PaneViewController {
            override func makeMenuItems() -> [NSMenuItem] {
                [NSMenuItem(title: "Move", action: nil, keyEquivalent: "")]
            }
        }

        let pane = ItemPane()
        pane.loadViewIfNeeded()

        let menu = pane.makeOptionsMenu()
        XCTAssertFalse(menu.autoenablesItems, "nothing validates a menu raised from a button")
        XCTAssertEqual(menu.items.map(\.title), ["Move"])
        XCTAssertFalse(pane.titleBar.gearView?.isHidden ?? true)
    }

    // MARK: - Requests go to the host

    func testCloseAndZoomAreRequestsNotActions() {
        let (pane, host) = loadedPane(content: BareContent())

        pane.titleBar.controls.closeButton.performClick(nil)
        XCTAssertEqual(host.closes, 1)

        pane.titleBar.controls.zoomButton.performClick(nil)
        XCTAssertEqual(host.zooms, 1)
        XCTAssertFalse(pane.isZoomed, "a click asks; only the host's answer changes state")
    }

    func testMinimizeOpensThePickerOverTheEdgesTheHostAllows() {
        let (pane, host) = loadedPane(content: BareContent())
        host.edges = [.top, .bottom]
        pane.titleBar.controls.minimizeButton.performClick(nil)

        let cross = try? XCTUnwrap(pane.minimizePicker?.crossView)
        XCTAssertEqual(cross?.availableEdges, [.top, .bottom])
        XCTAssertTrue(cross?.button(for: .top).isEnabled == true)
        XCTAssertTrue(cross?.button(for: .leading).isEnabled == false)
    }

    func testPickingAnEdgeAsksTheHostAndChangesNothingYet() {
        let (pane, host) = loadedPane(content: BareContent())
        pane.titleBar.controls.minimizeButton.performClick(nil)
        pane.minimizePicker?.crossView.button(for: .leading).performClick(nil)

        XCTAssertEqual(host.minimizeRequests, [.leading])
        XCTAssertNil(pane.minimizedEdge)
    }

    func testAPaneWithNowhereToGoShowsADisabledMinimizeControl() {
        let (pane, host) = loadedPane(content: BareContent())
        host.edges = []
        pane.refreshControlAvailability()
        XCTAssertFalse(pane.titleBar.controls.minimizeButton.isEnabled)
    }

    // MARK: - State the host hands back

    func testMinimizingSidewaysReplacesTheChromeWithARail() {
        let (pane, _) = loadedPane(content: RichContent())
        pane.setMinimized(to: .leading)

        XCTAssertEqual(pane.minimizedEdge, .leading)
        XCTAssertTrue(pane.titleBar.isHidden)
        let strip = pane.view.subviews.compactMap { $0 as? PaneMinimizedStripView }.first
        XCTAssertNotNil(strip)
        XCTAssertEqual(strip?.symbolName, "folder", "the rail draws the content's own glyph")
        XCTAssertEqual(strip?.tooltip, "Files")
    }

    func testMinimizingVerticallyLeavesTheTitleBarAndHidesTheContent() {
        let (pane, _) = loadedPane(content: RichContent())
        pane.setMinimized(to: .top)

        XCTAssertFalse(pane.titleBar.isHidden)
        XCTAssertTrue(pane.titleBar.controls.isMinimized)
        XCTAssertNil(pane.view.subviews.compactMap { $0 as? PaneMinimizedStripView }.first)
        XCTAssertTrue(pane.contentViewController?.view.isHidden == true)
    }

    func testRestoringPutsEverythingBack() {
        let (pane, _) = loadedPane(content: RichContent())
        pane.setMinimized(to: .leading)
        pane.setMinimized(to: nil)

        XCTAssertNil(pane.minimizedEdge)
        XCTAssertFalse(pane.titleBar.isHidden)
        XCTAssertFalse(pane.titleBar.controls.isMinimized)
        XCTAssertNil(pane.view.subviews.compactMap { $0 as? PaneMinimizedStripView }.first)
        XCTAssertTrue(pane.contentViewController?.view.isHidden == false)
    }

    /// The reachable path is a rebuild that moves the pane across its parent's
    /// slots: `reapplyPaneState()` re-resolves the edge from `isFirst` and
    /// hands the leaf the other horizontal edge, with no restore in between —
    /// so neither call takes the `guard edge.isHorizontal` teardown, and a
    /// strip that is merely re-shown keeps the dock constraint and the hairline
    /// side it was built with.
    func testFlippingTheRailToTheOtherSideRebuildsIt() throws {
        let (pane, _) = loadedPane(content: RichContent())

        pane.setMinimized(to: .leading)
        pane.view.layoutSubtreeIfNeeded()
        let first = try XCTUnwrap(pane.view.subviews.compactMap { $0 as? PaneMinimizedStripView }.first)
        XCTAssertEqual(first.frame.minX, 0, accuracy: 0.5, "docked to the pane's leading edge")

        pane.setMinimized(to: .trailing)
        pane.view.layoutSubtreeIfNeeded()
        let strips = pane.view.subviews.compactMap { $0 as? PaneMinimizedStripView }
        XCTAssertEqual(strips.count, 1, "the old rail was taken out, not left underneath")
        let second = try XCTUnwrap(strips.first)
        XCTAssertFalse(second === first,
                       "the rail is rebuilt for the new edge rather than re-shown")
        XCTAssertEqual(second.frame.maxX, pane.view.bounds.width, accuracy: 0.5,
                       "and it is docked to the trailing edge it was asked for")
    }

    func testRestoreFromTheRailAsksTheHost() {
        let (pane, host) = loadedPane(content: BareContent())
        pane.setMinimized(to: .trailing)
        let strip = pane.view.subviews.compactMap { $0 as? PaneMinimizedStripView }.first
        XCTAssertEqual(strip?.symbolName, PaneMinimizedStripView.defaultSymbolName,
                       "content with no minimized representation gets the generic glyph")
        XCTAssertEqual(strip?.tooltip, pane.resolvedTitle,
                       "and falls back to the pane's own title for the rail's tooltip")
        strip?.restoreButton.performClick(nil)
        XCTAssertEqual(host.restores, 1)
    }

    func testZoomStateFlipsTheGlyphOnly() {
        let (pane, _) = loadedPane(content: BareContent())
        pane.setZoomed(true)
        XCTAssertTrue(pane.isZoomed)
        XCTAssertTrue(pane.titleBar.controls.isZoomed)
    }

    /// The four pins that hold the content to its container, counted off the
    /// view they are installed on — deactivating removes them from it, so the
    /// count is the state.
    private func activeContentPins(of pane: TestPane) throws -> Int {
        let content = try XCTUnwrap(pane.contentViewController?.view)
        let container = try XCTUnwrap(content.superview)
        return container.constraints.filter {
            ($0.firstItem === content || $0.secondItem === content) && $0.isActive
        }.count
    }

    /// Hidden is not un-laid-out: content with its own minimum size goes on
    /// demanding it from a container squeezed to a rail's width, and the engine
    /// breaks whichever constraint it likes to get out.
    func testMinimizedContentIsTakenOutOfTheLayoutAndPutBack() throws {
        let (pane, _) = loadedPane(content: RichContent())
        XCTAssertEqual(try activeContentPins(of: pane), 4)

        pane.setMinimized(to: .leading)
        XCTAssertEqual(try activeContentPins(of: pane), 0,
                       "a rail-width container is asked to satisfy nothing")

        pane.setMinimized(to: .top)
        XCTAssertEqual(try activeContentPins(of: pane), 0,
                       "the same for the shapes that keep the title bar")

        pane.setMinimized(to: nil)
        XCTAssertEqual(try activeContentPins(of: pane), 4,
                       "and they are back before the content is visible again")
    }

    /// `setMinimized` can arrive before the pane has ever been shown — a host
    /// re-applying a remembered layout to a tab nobody has opened. Touching
    /// `view` there loads it, and `viewDidLoad` re-enters the same method
    /// through `restorePersistedState()`: the inner call builds the rail
    /// `minimizedStrip` keeps, and the outer call adds a second one that
    /// nothing tracks and no restore can remove.
    func testMinimizingBeforeTheViewLoadsLeavesOneRailNotTwo() {
        let pane = TestPane(content: RichContent())
        pane.setMinimized(to: .leading)
        XCTAssertFalse(pane.isViewLoaded, "asking for the appearance must not build the view")

        pane.loadViewIfNeeded()
        let strips = pane.view.subviews.compactMap { $0 as? PaneMinimizedStripView }
        XCTAssertEqual(strips.count, 1)
        XCTAssertEqual(pane.minimizedEdge, .leading, "and the edge survived the deferral")
        XCTAssertTrue(pane.titleBar.isHidden)

        // The one rail that exists is the one the pane can still take away.
        pane.setMinimized(to: nil)
        XCTAssertTrue(pane.view.subviews.compactMap { $0 as? PaneMinimizedStripView }.isEmpty)
    }

    // MARK: - Persistence

    func testMinimizeAndZoomAreWrittenThroughTheStore() {
        let store = EphemeralPaneStateStore()
        let (pane, _) = loadedPane(content: BareContent(), store: store)

        pane.setMinimized(to: .bottom)
        XCTAssertEqual(store.paneStateValue(forKey: PaneStateKey.minimizeEdge), "bottom")

        pane.setZoomed(true)
        XCTAssertEqual(store.paneStateValue(forKey: PaneStateKey.zoomed), "1")
    }

    /// Restoring deletes rather than writing a "no" — see `PaneStateStore`.
    func testRestoringAndUnzoomingDeleteTheirKeys() {
        let store = EphemeralPaneStateStore()
        let (pane, _) = loadedPane(content: BareContent(), store: store)
        pane.setMinimized(to: .bottom)
        pane.setZoomed(true)

        pane.setMinimized(to: nil)
        pane.setZoomed(false)
        XCTAssertNil(store.paneStateValue(forKey: PaneStateKey.minimizeEdge))
        XCTAssertNil(store.paneStateValue(forKey: PaneStateKey.zoomed))
    }

    /// The pane restores its own *appearance* from the store as it loads. What
    /// the surrounding tree has to do about it is the host's to read back off
    /// `persistedMinimizeEdge` / `persistedZoomed`.
    func testAPaneLoadsBackIntoTheStateItWasSavedIn() {
        let store = EphemeralPaneStateStore()
        store.setPaneStateValue("trailing", forKey: PaneStateKey.minimizeEdge)
        store.setPaneStateValue("1", forKey: PaneStateKey.zoomed)

        let (pane, _) = loadedPane(content: RichContent(), store: store)
        XCTAssertEqual(pane.persistedMinimizeEdge, .trailing)
        XCTAssertTrue(pane.persistedZoomed)
        XCTAssertEqual(pane.minimizedEdge, .trailing)
        XCTAssertTrue(pane.isZoomed)
    }

    func testAnUnreadableStoredEdgeIsIgnoredRatherThanCrashing() {
        let store = EphemeralPaneStateStore()
        store.setPaneStateValue("sideways", forKey: PaneStateKey.minimizeEdge)
        let (pane, _) = loadedPane(content: BareContent(), store: store)
        XCTAssertNil(pane.persistedMinimizeEdge)
        XCTAssertNil(pane.minimizedEdge)
    }

    // MARK: - Search and selection

    func testSearchReachesSearchableContentOnly() {
        let content = RichContent()
        let (pane, _) = loadedPane(content: content)
        XCTAssertTrue(pane.isSearchable)
        XCTAssertEqual(pane.searchPlaceholder, "Filter files")
        pane.search(for: "main")
        XCTAssertEqual(content.receivedQueries, ["main"])

        let (bare, _) = loadedPane(content: BareContent())
        XCTAssertFalse(bare.isSearchable)
        XCTAssertNil(bare.searchPlaceholder)
        bare.search(for: "main")  // a no-op, not a crash
    }

    func testSelectionIsReportedAndItsChangesAreForwarded() {
        let content = RichContent()
        let (pane, _) = loadedPane(content: content)
        var notifications = 0
        pane.onSelectionChange = { notifications += 1 }

        XCTAssertEqual(pane.selectionDescription, "src/main.swift")
        content.paneSelectionDescription = "README.md"
        XCTAssertEqual(pane.selectionDescription, "README.md")
        XCTAssertEqual(notifications, 1)
    }

    func testBareContentDescribesNoSelection() {
        let (pane, _) = loadedPane(content: BareContent())
        XCTAssertNil(pane.selectionDescription)
    }

    // MARK: - Chrome identifiers (applescript-read-write 1.9)

    /// Every piece of a pane's chrome is qualified with the pane's id, so two
    /// panes in one window never carry the same identifier.
    func testChromeIdentifiersAreQualifiedWithThePaneID() {
        let (pane, _) = loadedPane(content: RichContent())
        let id = pane.paneChromeID
        XCTAssertEqual(pane.titleBar.titleLabel.accessibilityIdentifier(), "pane.\(id).title")
        XCTAssertEqual(pane.titleBar.iconView.accessibilityIdentifier(), "pane.\(id).icon")
        XCTAssertEqual(pane.titleBar.controls.closeButton.accessibilityIdentifier(), "pane.\(id).close")
        XCTAssertEqual(pane.titleBar.controls.minimizeButton.accessibilityIdentifier(), "pane.\(id).minimize")
        XCTAssertEqual(pane.titleBar.controls.zoomButton.accessibilityIdentifier(), "pane.\(id).zoom")
        XCTAssertEqual(pane.titleBar.controls.moveButton.accessibilityIdentifier(), "pane.\(id).move")
        XCTAssertEqual(pane.titleBar.gearView?.accessibilityIdentifier(), "pane.\(id).options")
    }

    /// The same pane built twice — the same pane on the next launch — carries
    /// the same chrome identifiers. A per-instance `UUID()` default made every
    /// one new on every launch, so nothing could be scripted against them
    /// (applescript-read-write 1.9).
    func testTheChromeIDIsTheSameForTheSamePaneBuiltTwice() {
        let (first, _) = loadedPane(content: RichContent())
        let (second, _) = loadedPane(content: RichContent())
        XCTAssertEqual(first.paneChromeID, second.paneChromeID)
        XCTAssertEqual(first.paneChromeID, "rich-content", "the content's type, slugged")
        XCTAssertNil(UUID(uuidString: first.paneChromeID), "never a random id")
        XCTAssertEqual(first.titleBar.controls.closeButton.accessibilityIdentifier(),
                       second.titleBar.controls.closeButton.accessibilityIdentifier())
    }

    /// The owner names a pane it builds by hand, and that fixed role wins over
    /// the content's type.
    func testARoleTheOwnerGivesQualifiesTheChrome() {
        let pane = TestPane(content: RichContent())
        pane.paneChromeRole = "terminal"
        pane.loadViewIfNeeded()
        XCTAssertEqual(pane.paneChromeID, "terminal")
        XCTAssertEqual(pane.titleBar.controls.closeButton.accessibilityIdentifier(), "pane.terminal.close")
        XCTAssertEqual(pane.titleBar.titleLabel.accessibilityIdentifier(), "pane.terminal.title")
        XCTAssertEqual(pane.titleBar.gearView?.accessibilityIdentifier(), "pane.terminal.options")
    }

    /// Two panes of one window given different roles never share an identifier.
    func testTwoPanesWithDifferentRolesNeverShareAChromeIdentifier() {
        func pane(_ role: String) -> TestPane {
            let pane = TestPane(content: RichContent())
            pane.paneChromeRole = role
            pane.loadViewIfNeeded()
            return pane
        }
        let first = pane("overview"), second = pane("history")
        XCTAssertNotEqual(first.paneChromeID, second.paneChromeID)
        func identifiers(_ pane: TestPane) -> Set<String> {
            let bar = pane.titleBar
            let views: [NSView?] = [bar.titleLabel, bar.iconView, bar.controls.closeButton,
                                    bar.controls.minimizeButton, bar.controls.zoomButton,
                                    bar.controls.moveButton, bar.controls.fitButton, bar.gearView]
            return Set(views.compactMap { $0?.accessibilityIdentifier() })
        }
        XCTAssertEqual(identifiers(first).count, 8)
        XCTAssertTrue(identifiers(first).isDisjoint(with: identifiers(second)))
    }

    /// The deterministic default: the content's type without its controller
    /// suffix, or the fallback title with no content; an empty role is no role.
    func testTheContentDefaultIsDerivedFromTheTypeName() {
        final class MarkdownPaneViewController: NSViewController {}
        final class GitHistoryController: NSViewController {}
        XCTAssertEqual(PaneViewController.contentChromeID(for: MarkdownPaneViewController(), fallbackTitle: "x"),
                       "markdown-pane")
        XCTAssertEqual(PaneViewController.contentChromeID(for: GitHistoryController(), fallbackTitle: "x"),
                       "git-history")
        XCTAssertEqual(PaneViewController.contentChromeID(for: nil, fallbackTitle: "Untitled Pane"),
                       "untitled-pane")
        XCTAssertEqual(PaneViewController.contentChromeID(for: nil, fallbackTitle: ""), "pane")
        let pane = TestPane(content: RichContent())
        pane.paneChromeRole = ""
        // The content exists once the view loads, which is when the chrome
        // reads the id; before that the pane has only its fallback title.
        pane.loadViewIfNeeded()
        XCTAssertEqual(pane.paneChromeID, "rich-content")
        XCTAssertEqual(pane.titleBar.controls.closeButton.accessibilityIdentifier(), "pane.rich-content.close")
    }

    /// A subclass with an id of its own (a layout pane's node) names its chrome by it.
    func testASubclassIDQualifiesTheChrome() {
        let pane = NamedChromePane()
        pane.loadViewIfNeeded()
        XCTAssertEqual(pane.titleBar.controls.closeButton.accessibilityIdentifier(), "pane.named.close")
        XCTAssertEqual(pane.titleBar.gearView?.accessibilityIdentifier(), "pane.named.options")
    }

    private final class NamedChromePane: PaneViewController {
        override var paneChromeID: String { "named" }
    }
}
