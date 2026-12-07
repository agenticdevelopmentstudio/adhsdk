import AppKit
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// The settings window frame's own controls, which every app's settings window
/// shares, carry identifiers a UI test addresses them by: the sidebar search
/// field `settings.search` and the toolbar's back/forward control
/// `settings.navigation`. Without them an app's accessibility coverage walk
/// reports both as gaps in a window the app does not own.
@MainActor
final class SettingsWindowAccessibilityTests: XCTestCase {

    func testTheSidebarSearchFieldIsSettingsSearch() throws {
        XCTAssertEqual(ComposableSettings.SplitViewController.searchFieldAccessibilityIdentifier, "settings.search")

        let split = ComposableSettings.SplitViewController()
        split.showsSidebarSearch = true
        _ = split.view
        _ = split.listViewController.view

        let fields = Self.descendants(of: split.listViewController.view).compactMap { $0 as? NSSearchField }
        let field = try XCTUnwrap(fields.first, "the sidebar shows a search field")
        XCTAssertEqual(field.accessibilityIdentifier(), "settings.search")
    }

    func testTheBackForwardControlIsSettingsNavigation() throws {
        XCTAssertEqual(ComposableSettings.SettingsWindow.navigationAccessibilityIdentifier, "settings.navigation")

        let window = ComposableSettings.SettingsWindow()
        let item = window.toolbar(
            NSToolbar(identifier: "SettingsWindowAccessibilityTests"),
            itemForItemIdentifier: NSToolbarItem.Identifier("ComposableSettings.navigation"),
            willBeInsertedIntoToolbar: false)
        let control = try XCTUnwrap(item?.view as? NSSegmentedControl)
        XCTAssertEqual(control.accessibilityIdentifier(), "settings.navigation")
        // The control keeps its own label beside the identifier.
        XCTAssertEqual(control.accessibilityLabel(), "Back and forward")
    }

    private static func descendants(of view: NSView) -> [NSView] {
        view.subviews.flatMap { [$0] + descendants(of: $0) }
    }
}
