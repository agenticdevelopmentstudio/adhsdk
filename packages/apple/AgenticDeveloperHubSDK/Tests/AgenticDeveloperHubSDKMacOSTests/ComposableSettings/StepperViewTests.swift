import AppKit
import XCTest
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// A settings stepper is named by its row's label, so an accessibility client
/// reads "Number of recent documents", never an anonymous stepper
/// (applescript-read-write 1.9: the General topic's stepper had no label).
@MainActor
final class StepperViewTests: XCTestCase {

    private var savedSettings: UserSettings!

    override func setUp() async throws {
        try await super.setUp()
        savedSettings = UserSettings.shared
        UserSettings.shared = UserSettings(with: InMemorySettingsStorageProvider())
    }

    override func tearDown() async throws {
        UserSettings.shared = savedSettings
        try await super.tearDown()
    }

    private func makeView(title: String) -> ComposableSettings.StepperView {
        ComposableSettings.StepperView(viewModel: ComposableSettings.RangeViewModel<Int>(
            title: title, setting: UserSettings.recentWindowsCount, minValue: 0, maxValue: 50))
    }

    func testTheStepperIsLabelledByItsRowTitleWithoutTheColon() {
        let view = makeView(title: "Number of recent documents:")
        XCTAssertEqual(view.stepper.accessibilityLabel(), "Number of recent documents")
    }

    func testTheStepperNamesItsRowLabelAsItsTitleElement() {
        let view = makeView(title: "Number of recent documents:")
        XCTAssertTrue(view.stepper.accessibilityTitleUIElement() as AnyObject? === view.label)
    }

    func testTheLabelDropsOnlyTheTrailingColon() {
        XCTAssertEqual(ComposableSettings.StepperView.accessibilityLabel(for: "Retries: "), "Retries")
        XCTAssertEqual(ComposableSettings.StepperView.accessibilityLabel(for: "Count"), "Count")
    }
}
