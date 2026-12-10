import Testing
@testable import AgenticDeveloperHubSDKMacOS

/// A chooser shown without activating the app (a script's `show command
/// palette`, or any show under quiet presentation) must not hide while the app
/// is inactive, or it is ordered in hidden and nobody, accessibility included,
/// ever sees it.
@Suite("FloatingChooserPanel visibility")
struct FloatingChooserPanelVisibilityTests {

    @Test("Only a show that activates the app hides on deactivation")
    func hidesOnlyWhenActivated() {
        #expect(FloatingChooserPanelController.hidesOnDeactivate(activates: true, quiet: false))
        #expect(!FloatingChooserPanelController.hidesOnDeactivate(activates: false, quiet: false))
        #expect(!FloatingChooserPanelController.hidesOnDeactivate(activates: true, quiet: true))
        #expect(!FloatingChooserPanelController.hidesOnDeactivate(activates: false, quiet: true))
    }
}
