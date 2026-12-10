import XCTest
import AppKit
import AgenticDeveloperHubSDKMacOS

/// The session list is a sidebar beside the terminal. VoiceOver reads it as
/// one named group, so its New Session button is read with the list and not
/// after the terminal, and the list itself is labelled.
@MainActor
final class TerminalSessionListAccessibilityTests: XCTestCase {

    func testTheSidebarIsANamedGroupHoldingALabelledList() throws {
        let controller = TerminalSessionListViewController(sessionManager: TerminalSessionManager())
        let view = controller.view
        XCTAssertTrue(view.isAccessibilityElement())
        XCTAssertEqual(view.accessibilityRole(), .group)
        XCTAssertEqual(view.accessibilityLabel(), "Sessions")
        XCTAssertEqual(view.accessibilityIdentifier(), "terminal-sessions.sidebar")

        let table = try XCTUnwrap(Self.first(NSTableView.self, in: view))
        XCTAssertEqual(table.accessibilityIdentifier(), "terminal-sessions.list")
        XCTAssertEqual(table.accessibilityLabel(), "Sessions")
    }

    private static func first<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
        if let match = view as? T { return match }
        if let scroll = view as? NSScrollView, let match = scroll.documentView.flatMap({ first(type, in: $0) }) {
            return match
        }
        for sub in view.subviews { if let match = first(type, in: sub) { return match } }
        return nil
    }
}
