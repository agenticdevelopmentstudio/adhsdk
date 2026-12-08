import AppKit
@testable import AgenticDeveloperHubSDKMacOS
import XCTest

/// The Standard Suite's writable `bounds`: QuickDraw rectangles (top-left
/// origin of the primary screen, y down) to and from Cocoa frames.
@MainActor
final class WindowScriptingBoundsTests: XCTestCase {

    func testAFrameBecomesAQuickDrawRectangle() {
        let frame = NSRect(x: 100, y: 700, width: 400, height: 300)
        let rect = NSWindow.scriptingRect(fromFrame: frame, primaryHeight: 1080)
        XCTAssertEqual(rect, ScriptingRect(left: 100, top: 80, right: 500, bottom: 380))
    }

    func testARectangleBecomesTheSameFrameAgain() {
        let rect = ScriptingRect(left: -3600, top: -900, right: -2300, bottom: -300)
        let frame = NSWindow.frame(fromScriptingRect: rect, primaryHeight: 2160)
        XCTAssertEqual(frame, NSRect(x: -3600, y: 2460, width: 1300, height: 600))
        XCTAssertEqual(NSWindow.scriptingRect(fromFrame: frame, primaryHeight: 2160), rect)
    }

    func testRectangleBytesRoundTrip() {
        let rect = ScriptingRect(left: 10, top: 20, right: 30, bottom: 40)
        let data = NSWindow.quickDrawData(rect)
        XCTAssertEqual(data.count, 8)
        XCTAssertEqual(NSWindow.scriptingRect(fromData: data), rect)
    }

    func testMalformedValuesAreRefused() {
        XCTAssertNil(NSWindow.scriptingRect(fromData: Data([1, 2, 3])))
        XCTAssertNil(NSWindow.scriptingRect(fromList: [1, 2, 3]))
    }

    func testSettingBoundsMovesTheWindowAndIgnoresJunk() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
            styleMask: [.titled], backing: .buffered, defer: true)
        let height = NSScreen.screens.first?.frame.height ?? 0
        window.scriptingBounds = [NSNumber(value: 50), 60, 350, 260] as [NSNumber]
        XCTAssertEqual(window.frame, NSRect(x: 50, y: height - 260, width: 300, height: 200))
        window.scriptingBounds = "nonsense"
        XCTAssertEqual(window.frame, NSRect(x: 50, y: height - 260, width: 300, height: 200))
    }
}
