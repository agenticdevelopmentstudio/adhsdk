import AppKit
import Testing
@testable import AgenticDeveloperHubSDKCoreUI

@MainActor
@Suite("NSWindow.ensureMinimumContentWidth")
struct NSWindowFitWidthTests {
    private func makeWindow(left: CGFloat = 100, bottom: CGFloat = 100, width: CGFloat) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: left, y: bottom, width: width, height: 200),
            styleMask: [.titled, .resizable],
            backing: .buffered,
            defer: true
        )
        window.isReleasedWhenClosed = false
        // AppKit moves a new window to suit the attached displays (one asked for at
        // x 1140 opened at x 20); a frame set afterwards stays where it is put.
        window.setFrameOrigin(NSPoint(x: left, y: bottom))
        return window
    }

    /// The frame width that holds `contentWidth` of content in `window`.
    private func frameWidth(_ window: NSWindow, content contentWidth: CGFloat) -> CGFloat {
        window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: contentWidth, height: 0)).width
    }

    @Test("a narrower window widens to the content and can't be dragged back")
    func widensNarrowWindow() {
        let window = makeWindow(width: 300)
        window.ensureMinimumContentWidth(420)

        #expect(window.contentLayoutRect.width == 420)
        #expect(window.minSize.width == window.frame.width)
    }

    @Test("a wider window keeps the width the user gave it")
    func leavesWiderWindowAlone() {
        let window = makeWindow(width: 600)
        window.ensureMinimumContentWidth(420)

        #expect(window.contentLayoutRect.width == 600)
        #expect(window.minSize.width == frameWidth(window, content: 420))
    }

    @Test("the minimum follows the content back down")
    func lowersMinimum() {
        let window = makeWindow(width: 600)
        window.ensureMinimumContentWidth(500)
        window.ensureMinimumContentWidth(320)

        #expect(window.minSize.width == frameWidth(window, content: 320))
    }

    @Test("a window at the screen's right edge grows leftwards")
    func growsLeftAtRightEdge() {
        // A visible frame of the test's own, passed in: `NSScreen.main` follows the
        // key window between displays, so reading it here and again inside the call
        // could name two different screens.
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let window = makeWindow(left: visible.maxX - 300, bottom: visible.minY + 100, width: 300)
        #expect(window.frame.maxX == visible.maxX, "precondition: docked at the right edge")
        window.ensureMinimumContentWidth(500, within: visible)

        #expect(abs(window.frame.maxX - visible.maxX) <= 1)
        #expect(window.frame.minX >= visible.minX)
    }
}
