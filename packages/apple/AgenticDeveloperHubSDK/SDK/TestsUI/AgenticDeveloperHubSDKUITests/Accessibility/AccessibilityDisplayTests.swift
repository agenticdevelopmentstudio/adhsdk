import Testing
import AppKit
import AgenticDeveloperHubSDK
@testable import AgenticDeveloperHubSDKUI

/// The apps' responses to the accessibility display settings (contract
/// 10.1), driven through `AccessibilityDisplay.override`, never through the
/// machine's own settings.
@MainActor
@Suite("AccessibilityDisplay", .serialized)
struct AccessibilityDisplayTests {

    private func with(_ options: AccessibilityDisplayOptions, _ body: () -> Void) {
        AccessibilityDisplay.override = options
        defer { AccessibilityDisplay.override = nil }
        body()
    }

    @Test("an override is what current answers, and setting it notifies")
    func overrideDrivesCurrent() {
        var seen: [AccessibilityDisplayOptions] = []
        let observation = AccessibilityDisplay.observe { seen.append($0) }
        let reduced = AccessibilityDisplayOptions(reduceMotion: true)
        with(reduced) {
            #expect(AccessibilityDisplay.current == reduced)
        }
        observation.cancel()
        // Once at observe, once for the override, once for clearing it.
        #expect(seen.count == 3)
        #expect(seen[1] == reduced)
    }

    @Test("a cancelled observation is not called again")
    func cancelStopsCalls() {
        var calls = 0
        let observation = AccessibilityDisplay.observe { _ in calls += 1 }
        observation.cancel()
        with(AccessibilityDisplayOptions(reduceTransparency: true)) {}
        #expect(calls == 1)
    }

    @Test("a launch argument turns a setting on and never off")
    func argumentsOnlyTurnOn() {
        let none = AccessibilityDisplayOptions.standard
        let merged = none.merging(arguments: [
            AccessibilityDisplay.ArgumentKey.reduceMotion: "YES",
            AccessibilityDisplay.ArgumentKey.increaseContrast: true,
            AccessibilityDisplay.ArgumentKey.invertColors: "NO"
        ])
        #expect(merged.reduceMotion)
        #expect(merged.increaseContrast)
        #expect(!merged.invertColors)
        #expect(!merged.reduceTransparency)

        let system = AccessibilityDisplayOptions(reduceTransparency: true)
        let kept = system.merging(arguments: [AccessibilityDisplay.ArgumentKey.reduceTransparency: "NO"])
        #expect(kept.reduceTransparency)
    }

    @Test("Reduce Motion makes an animation take no time")
    func reduceMotionZeroesDuration() {
        var duration: TimeInterval = -1
        var implicit = true
        with(AccessibilityDisplayOptions(reduceMotion: true)) {
            #expect(ReducedMotion.isOn)
            ReducedMotion.animate(duration: 0.3) { context in
                duration = context.duration
                implicit = context.allowsImplicitAnimation
            }
        }
        #expect(duration == 0)
        #expect(!implicit)

        with(.standard) {
            #expect(!ReducedMotion.isOn)
            ReducedMotion.animate(duration: 0.3) { context in duration = context.duration }
        }
        #expect(duration == 0.3)
    }

    @Test("Reduce Transparency makes every surface opaque")
    func reduceTransparencyIsOpaque() {
        with(AccessibilityDisplayOptions(reduceTransparency: true)) {
            #expect(ReducedTransparency.opacity(0.4) == 1)
        }
        with(.standard) {
            #expect(ReducedTransparency.opacity(0.4) == 0.4)
        }
    }

    @Test("Invert Colors puts one counter-invert filter on an exempt view")
    func invertColorsExemption() {
        #expect(InvertColorsExemption.filters(for: .standard).isEmpty)
        #expect(InvertColorsExemption.filters(for: AccessibilityDisplayOptions(invertColors: true)).count == 1)

        let view = NSImageView()
        InvertColorsExemption.exempt(view)
        #expect(view.layerUsesCoreImageFilters)
        with(AccessibilityDisplayOptions(invertColors: true)) {
            #expect(view.layer?.filters?.count == 1)
        }
        #expect(view.layer?.filters?.isEmpty ?? true)
    }

    @Test("the theme follows Increase Contrast and back")
    func themeFollowsIncreaseContrast() {
        let manager = ThemeManager(storage: InMemoryThemeStorage(activeThemeID: nil))
        with(AccessibilityDisplayOptions(increaseContrast: true)) {
            #expect(manager.contrast == .increased)
            #expect(manager.currentPalette.contrast == .increased)
        }
        #expect(manager.contrast == .standard)
        #expect(manager.currentPalette.contrast == .standard)
        withExtendedLifetime(manager) {}
    }
}
