import AppKit
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// 1.9.6: the settings window's sidebar search field carries a fixed
/// identifier, so a script or an assistive client can find it in any app.
@MainActor
final class SettingsSearchFieldAccessibilityTests: XCTestCase {

    private func searchFields(in view: NSView) -> [NSSearchField] {
        var found: [NSSearchField] = []
        if let field = view as? NSSearchField { found.append(field) }
        for subview in view.subviews { found += searchFields(in: subview) }
        return found
    }

    func testTheSidebarSearchFieldIsIdentified() {
        let split = ComposableSettings.SplitViewController()
        split.showsSidebarSearch = true
        _ = split.view

        let fields = searchFields(in: split.view)
        XCTAssertEqual(fields.count, 1)
        XCTAssertEqual(fields.first?.accessibilityIdentifier(), "settings.search")
        XCTAssertEqual(ComposableSettings.SplitViewController.searchFieldAccessibilityIdentifier,
                       "settings.search")
    }
}
