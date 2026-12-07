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
}
