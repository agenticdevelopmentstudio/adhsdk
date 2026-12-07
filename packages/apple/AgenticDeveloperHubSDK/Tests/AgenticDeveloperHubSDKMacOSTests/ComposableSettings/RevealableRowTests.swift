import AppKit
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// group-view-037: a revealable row hidden by its panel takes its card row
/// (padding and divider) with it, and brings it back when shown.
@MainActor
final class RevealableRowTests: XCTestCase {

    func testHidingTheRowHidesItsCardRowAndShowingItRestoresIt() throws {
        let group = ComposableSettings.GroupView(withTitle: "Arrival")
        let row = ComposableSettings.RevealableRow(content: NSTextField(labelWithString: "Deadline"))
        group.addSettingSubview(row)
        let cardRow = try XCTUnwrap(row.superview)
        XCTAssertFalse(cardRow.isHidden)

        row.isHidden = true
        XCTAssertTrue(cardRow.isHidden)

        row.isHidden = false
        XCTAssertFalse(cardRow.isHidden)
    }

    func testARowHiddenBeforeItIsAddedStartsHidden() throws {
        let group = ComposableSettings.GroupView(withTitle: "Arrival")
        let row = ComposableSettings.RevealableRow(content: NSTextField(labelWithString: "Deadline"))
        row.isHidden = true
        group.addSettingSubview(row)
        XCTAssertTrue(try XCTUnwrap(row.superview).isHidden)
    }
}
