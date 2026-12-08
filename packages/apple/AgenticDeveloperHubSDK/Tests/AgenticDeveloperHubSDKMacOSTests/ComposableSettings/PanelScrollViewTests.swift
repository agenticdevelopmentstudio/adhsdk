import AppKit
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// The panel content is held to the visible width, so a pane never scrolls
/// sideways with its right edge cut off.
@MainActor
final class PanelScrollViewTests: XCTestCase {

    /// panel-scroll-view-016: a pane that narrows because a neighbouring split column widened changes
    /// the clip view's frame; the content's width follows it, not the width it
    /// was first given.
    func testTheContentFollowsTheClipViewWhenThePaneNarrows() {
        let scroll = ComposableSettings.PanelScrollView()
        scroll.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        scroll.tile()
        scroll.setContent(NSView())
        XCTAssertEqual(scroll.contentWidthConstant, scroll.contentView.bounds.width)

        scroll.contentView.setFrameSize(NSSize(width: 640, height: 600))

        XCTAssertEqual(scroll.contentWidthConstant, 640)
    }

    /// panel-scroll-view-017: content moved into a new, narrower scroll view (a
    /// split shows a panel again in a fresh one) sheds the width floor the
    /// first scroll view held it to. That floor is a constraint on the content
    /// alone, so removing the content from its document never dropped it.
    func testContentMovedToANarrowerScrollViewShedsTheOldWidth() {
        let content = NSView()
        let wide = ComposableSettings.PanelScrollView()
        wide.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        wide.tile()
        wide.setContent(content)
        wide.layoutSubtreeIfNeeded()
        XCTAssertEqual(content.frame.width, wide.contentView.bounds.width)

        let narrow = ComposableSettings.PanelScrollView()
        narrow.frame = NSRect(x: 0, y: 0, width: 640, height: 600)
        narrow.tile()
        narrow.setContent(content)
        narrow.layoutSubtreeIfNeeded()

        XCTAssertEqual(content.frame.width, narrow.contentView.bounds.width)
        XCTAssertFalse(
            content.constraints.contains { $0.isActive && $0.constant > narrow.contentView.bounds.width },
            "a width floor from the first scroll view is still on the content: \(content.constraints)")
    }

    /// panel-scroll-view-018: content set twice in the same scroll view keeps
    /// one pair of width constraints, not one per call.
    func testSettingTheSameContentAgainKeepsOnePairOfWidthConstraints() {
        let content = NSView()
        let scroll = ComposableSettings.PanelScrollView()
        scroll.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        scroll.tile()
        scroll.setContent(content)
        scroll.setContent(content)
        XCTAssertEqual(content.constraints.filter { $0.firstAttribute == .width && $0.secondItem == nil }.count, 2)
    }
}
