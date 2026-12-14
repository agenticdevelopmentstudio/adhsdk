import XCTest
import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreUI
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKMacOS

/// Contract adbrowser-downloads 6.1 and 6.2: a Downloads card keeps its
/// trailing buttons at its right edge for a name of any length and in every
/// state, the name and `From` line taking the space between the icon and the
/// buttons; and the Downloads window is not listed again among the open
/// windows of the Window menu.
@MainActor
final class BrowserDownloadCardLayoutTests: XCTestCase {

    private static let cardWidth: CGFloat = 728
    private static let shortName = "a.zip"
    private static let longName = "a-very-long-file-name-"
        + String(repeating: "quarterly-report-", count: 20) + "end.zip"
    private static let longToken = "x" + String(repeating: "y", count: 400) + ".bin"

    private var windows: [NSWindow] = []

    override func tearDown() async throws {
        windows.forEach { $0.close() }
        windows = []
        BrowserDownloadsWindowController.resetForTesting()
        BrowserDownloadsWindowController.store = nil
    }

    // MARK: - Helpers

    private func entry(
        _ name: String, state: BrowserDownloadState,
        source: String = "https://downloads.example.com/files/a.zip"
    ) -> BrowserDownloadEntry {
        var entry = BrowserDownloadEntry(
            fileName: name, destinationPath: "/nonexistent/\(name)",
            sourceURL: URL(string: source), state: state)
        if state == .running {
            entry.receivedBytes = 1_000_000
            entry.expectedBytes = 60_000_000
        }
        return entry
    }

    /// A card shown in a window at `width`, laid out.
    private func card(
        _ entry: BrowserDownloadEntry, width: CGFloat = cardWidth, fileExists: Bool = true
    ) -> BrowserDownloadCardCell {
        let cell = BrowserDownloadCardCell()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 90),
                              styleMask: [.titled], backing: .buffered, defer: false)
        // tearDown closes it while `windows` still holds it: AppKit's
        // release-on-close would be a second release under ARC.
        window.isReleasedWhenClosed = false
        windows.append(window)
        let host = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 90))
        window.contentView = host
        cell.frame = NSRect(x: 0, y: 0, width: width, height: 72)
        host.addSubview(cell)
        cell.show(BrowserDownloadCardContent(entry: entry, fileExists: { _ in fileExists }),
                  palette: ThemePaletteObserver.currentPalette)
        relayout(cell)
        return cell
    }

    private func relayout(_ cell: BrowserDownloadCardCell) {
        for _ in 0..<2 {
            cell.needsLayout = true
            cell.superview?.layoutSubtreeIfNeeded()
            cell.layoutSubtreeIfNeeded()
        }
    }

    /// Each visible button's trailing edge, in the cell's coordinates.
    private func trailingEdges(_ cell: BrowserDownloadCardCell) -> [BrowserDownloadCardContent.Button: CGFloat] {
        var edges: [BrowserDownloadCardContent.Button: CGFloat] = [:]
        for (kind, control) in cell.buttons where !control.isHidden {
            edges[kind] = cell.convert(control.bounds, from: control).maxX
        }
        return edges
    }

    private func frame(_ view: NSView, in cell: BrowserDownloadCardCell) -> NSRect {
        cell.convert(view.bounds, from: view)
    }

    /// The card's own right edge: the cell inset by its 16pt margin.
    private func cardRight(_ cell: BrowserDownloadCardCell) -> CGFloat { cell.bounds.maxX - 16 }

    private func visibleName(_ cell: BrowserDownloadCardCell) -> NSView {
        cell.nameLink.isHidden ? cell.nameLabel : cell.nameLink
    }

    private func assertAtRightEdge(
        _ cell: BrowserDownloadCardCell, file: StaticString = #filePath, line: UInt = #line
    ) {
        let remove = cell.buttons[.remove].flatMap { $0.isHidden ? nil : $0 }
        let last = remove ?? cell.buttons[.cancel]
        guard let last else { return XCTFail("no trailing button", file: file, line: line) }
        let gap = cardRight(cell) - frame(last, in: cell).maxX
        XCTAssertGreaterThanOrEqual(gap, 0, "the last button stays on the card", file: file, line: line)
        XCTAssertLessThanOrEqual(
            gap, 24, "the last button is within 24pt of the card's right edge", file: file, line: line)
    }

    private func assertTextStopsShortOfButtons(
        _ cell: BrowserDownloadCardCell, file: StaticString = #filePath, line: UInt = #line
    ) {
        let firstButtonLeft = cell.buttons.values.filter { !$0.isHidden }
            .map { frame($0, in: cell).minX }.min() ?? .infinity
        let iconRight = frame(cell.iconView, in: cell).maxX
        for view in [visibleName(cell), cell.fromLabel] where !view.isHidden {
            let rect = frame(view, in: cell)
            XCTAssertGreaterThan(rect.minX, iconRight, "text starts after the icon", file: file, line: line)
            XCTAssertLessThanOrEqual(rect.maxX, firstButtonLeft, "text never overlaps a button", file: file, line: line)
        }
    }

    private func truncatesTail(_ view: NSView) -> Bool {
        if let button = view as? NSButton {
            return button.cell?.lineBreakMode == .byTruncatingTail
        }
        if let field = view as? NSTextField {
            let text = field.attributedStringValue
            let style = text.length > 0
                ? text.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
                : nil
            return (style?.lineBreakMode ?? field.lineBreakMode) == .byTruncatingTail
        }
        return false
    }

    // MARK: - 6.1

    /// 6.1.1 (a): a finished card with a short name has its remove × within
    /// 24pt of the card's right edge.
    func testAShortNamedFinishedCardHasItsRemoveButtonAtTheRightEdge() {
        let cell = card(entry(Self.shortName, state: .finished))
        XCTAssertEqual(Set(trailingEdges(cell).keys), [.copyLink, .showInFolder, .remove])
        assertAtRightEdge(cell)
        assertTextStopsShortOfButtons(cell)
    }

    /// 6.1.2 (b), 6.1.13 (e), 6.1.14: the buttons' trailing positions are the
    /// same for a short and a long name, at the card's right edge, and the
    /// long name truncates at its tail without reaching the first button.
    func testTrailingButtonPositionsAreTheSameForAShortAndALongName() throws {
        let short = card(entry(Self.shortName, state: .finished))
        let long = card(entry(Self.longName, state: .finished))
        let shortEdges = trailingEdges(short)
        let longEdges = trailingEdges(long)
        XCTAssertEqual(Set(shortEdges.keys), [.copyLink, .showInFolder, .remove])
        XCTAssertEqual(Set(longEdges.keys), Set(shortEdges.keys))
        for (kind, edge) in shortEdges {
            XCTAssertEqual(try XCTUnwrap(longEdges[kind]), edge, accuracy: 0.5, "\(kind) moved with the name")
        }
        assertAtRightEdge(short)
        assertAtRightEdge(long)

        let name = visibleName(long)
        XCTAssertTrue(truncatesTail(name), "a long name ends in an ellipsis")
        XCTAssertLessThan(name.frame.width, name.intrinsicContentSize.width, "the long name is truncated")
        assertTextStopsShortOfButtons(long)
    }

    /// 6.1.3, 6.1.4 (c): a canceled and a failed card's more button and
    /// remove × sit where a finished card's last two buttons do.
    func testCanceledAndFailedCardsKeepMoreAndRemoveAtTheRightEdge() throws {
        let finished = trailingEdges(card(entry(Self.shortName, state: .finished)))
        for state in [BrowserDownloadState.canceled, .failed] {
            for name in [Self.shortName, Self.longName] {
                let cell = card(entry(name, state: state))
                let edges = trailingEdges(cell)
                XCTAssertEqual(Set(edges.keys), [.copyLink, .more, .remove], "\(state)")
                XCTAssertEqual(try XCTUnwrap(edges[.remove]), try XCTUnwrap(finished[.remove]), accuracy: 0.5)
                XCTAssertEqual(try XCTUnwrap(edges[.more]), try XCTUnwrap(finished[.showInFolder]), accuracy: 0.5)
                XCTAssertEqual(try XCTUnwrap(edges[.copyLink]), try XCTUnwrap(finished[.copyLink]), accuracy: 0.5)
                assertAtRightEdge(cell)
                assertTextStopsShortOfButtons(cell)
            }
        }
    }

    /// 6.1.5, 6.1.6 (d): a running card's buttons sit at the right edge, its
    /// progress bar between the icon's text column and the buttons, for a
    /// short and a long name.
    func testARunningCardKeepsItsButtonsAtTheRightEdgeAndItsBarBeforeThem() throws {
        var cancelEdges: [CGFloat] = []
        for name in [Self.shortName, Self.longName] {
            let cell = card(entry(name, state: .running))
            let edges = trailingEdges(cell)
            XCTAssertEqual(Set(edges.keys), [.copyLink, .cancel])
            cancelEdges.append(try XCTUnwrap(edges[.cancel]))
            assertAtRightEdge(cell)
            assertTextStopsShortOfButtons(cell)

            XCTAssertFalse(cell.progressBar.isHidden)
            let bar = frame(cell.progressBar, in: cell)
            let firstButton = frame(try XCTUnwrap(cell.buttons[.copyLink]), in: cell)
            XCTAssertGreaterThan(bar.width, 40, "the bar is drawn")
            XCTAssertGreaterThanOrEqual(bar.minX, frame(visibleName(cell), in: cell).minX - 0.5)
            XCTAssertLessThanOrEqual(bar.maxX, firstButton.minX, "the bar stops before the buttons")
        }
        XCTAssertEqual(cancelEdges[0], cancelEdges[1], accuracy: 0.5, "the name's length moves no button")
    }

    /// 6.1.7, 6.1.8, 6.1.9: a long `From` line and a name of one unbroken
    /// token truncate without moving the buttons.
    func testALongFromLineAndAnUnbrokenNameMoveNoButton() throws {
        let reference = trailingEdges(card(entry(Self.shortName, state: .finished)))
        let host = String(repeating: "sub", count: 60) + ".downloads.example.com"
        let cell = card(entry(Self.longToken, state: .finished, source: "https://\(host)/a.zip"))
        let edges = trailingEdges(cell)
        for (kind, edge) in reference {
            XCTAssertEqual(try XCTUnwrap(edges[kind]), edge, accuracy: 0.5, "\(kind)")
        }
        XCTAssertLessThan(cell.fromLabel.frame.width, cell.fromLabel.intrinsicContentSize.width)
        XCTAssertTrue(truncatesTail(visibleName(cell)))
        assertTextStopsShortOfButtons(cell)
    }

    /// 6.1.10: wider and narrower cards keep the buttons at their right edge.
    func testResizingKeepsTheButtonsAtTheRightEdge() {
        for width: CGFloat in [552, 728, 1100] {
            let cell = card(entry(Self.longName, state: .finished), width: width)
            assertAtRightEdge(cell)
            assertTextStopsShortOfButtons(cell)
        }
    }

    /// 6.1.11, 6.1.12: one cell shown running, then finished, then canceled,
    /// then running again (a state change in place, and a reused cell) keeps
    /// its buttons at the right edge each time.
    func testACellReusedAcrossStatesKeepsItsButtonsAtTheRightEdge() {
        let cell = card(entry(Self.shortName, state: .running))
        assertAtRightEdge(cell)
        let palette = ThemePaletteObserver.currentPalette
        let sequence: [(String, BrowserDownloadState)] = [
            (Self.shortName, .finished), (Self.longName, .canceled),
            (Self.longName, .running), (Self.shortName, .failed), (Self.shortName, .running)
        ]
        for (name, state) in sequence {
            cell.show(BrowserDownloadCardContent(entry: entry(name, state: state), fileExists: { _ in true }),
                      palette: palette)
            relayout(cell)
            assertAtRightEdge(cell)
            assertTextStopsShortOfButtons(cell)
            if state == .running {
                let bar = frame(cell.progressBar, in: cell)
                XCTAssertGreaterThan(bar.width, 40, "the bar comes back on a reused cell")
            }
        }
    }

    /// 6.1: the toolbar popover's row truncates a long name at its tail, as
    /// the Downloads window's cards do, so one name looks the same on both.
    func testThePopoverRowNameEndsInAnEllipsisLikeTheCards() {
        let row = BrowserDownloadsPopoverRow(id: UUID())
        XCTAssertEqual(row.nameLabel.lineBreakMode, .byTruncatingTail)
    }

    // MARK: - 6.2

    /// 6.2.8 (c), 6.2.3: the Downloads window is excluded from the Window
    /// menu's list of open windows, so Window ▸ Downloads is its only entry.
    /// The window is loaded the way the app loads it, through `show()`:
    /// `SingleWindowController.window` is nil until the first `showWindow`.
    func testTheDownloadsWindowIsExcludedFromTheWindowsMenu() throws {
        try installStore()

        BrowserDownloadsWindowController.show()
        let controller = try XCTUnwrap(BrowserDownloadsWindowController.existing)
        let window = try XCTUnwrap(controller.window, "show() loads the window")
        XCTAssertTrue(window.isExcludedFromWindowsMenu)

        // Closed and shown again (6.2.4, 6.2.7): the same window, still excluded.
        window.close()
        BrowserDownloadsWindowController.show()
        XCTAssertTrue(BrowserDownloadsWindowController.existing === controller)
        XCTAssertTrue(controller.window === window)
        XCTAssertTrue(window.isExcludedFromWindowsMenu)
    }

    /// 6.2.1, 6.2.2: with the built Window menu handed to AppKit as
    /// `NSApp.windowsMenu`, AppKit lists an ordinary open window below the
    /// menu's commands but not the shown Downloads window, so the menu has
    /// one Downloads item. The ordinary window's entry proves AppKit's list
    /// is being observed; without the exclusion the Downloads window would
    /// be listed as a second Downloads item.
    func testTheWindowMenuListsOpenWindowsButNotTheDownloadsWindow() throws {
        try installStore()
        let menus = WebBrowserAppMenus(keyPane: { nil })
        let bar = StandardMainMenu.make(.init(appName: "Test", windowCommands: menus.window))
        let windowMenu = try XCTUnwrap(bar.items.first { $0.accessibilityIdentifier() == "menu.window" }?.submenu)

        let app = NSApplication.shared
        let previous = app.windowsMenu
        app.windowsMenu = windowMenu
        defer { app.windowsMenu = previous }

        BrowserDownloadsWindowController.show()
        let downloads = try XCTUnwrap(BrowserDownloadsWindowController.existing?.window)
        let ordinary = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                                styleMask: [.titled, .closable], backing: .buffered, defer: false)
        ordinary.isReleasedWhenClosed = false
        ordinary.title = "Ordinary"
        windows.append(ordinary)
        // Quietly, behind the desktop: a sunk window is still ordered in,
        // so AppKit still lists it, and it never takes the screen.
        ordinary.orderFrontQuietly()

        let listed = windowMenu.items.compactMap { $0.target as? NSWindow }
        XCTAssertTrue(listed.contains { $0 === ordinary }, "AppKit lists the ordinary window")
        XCTAssertFalse(listed.contains { $0 === downloads }, "AppKit does not list the Downloads window")
        XCTAssertEqual(windowMenu.items.filter { $0.title == "Downloads" }.count, 1)
    }

    private func installStore() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BrowserDownloadCardLayoutTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        BrowserDownloadsWindowController.store = try BrowserDownloadsStore(
            path: directory.appendingPathComponent("History.db").path)
    }
}
