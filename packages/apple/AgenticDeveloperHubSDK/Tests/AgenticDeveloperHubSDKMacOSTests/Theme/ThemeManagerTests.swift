import Testing
import Foundation
import AppKit
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS
// `ThemeManager` itself lives in AgenticDeveloperHubSDKUI now (re-exported
// through AgenticDeveloperHubSDKMacOS for ordinary call sites) — this file exercises
// this repo's UserSettings-backed `ThemeManager()` convenience init end to
// end, including `shouldThemeBackground(of:)`, which is `internal` there.
@testable import AgenticDeveloperHubSDKUI

@MainActor
@Suite(.serialized, .exclusiveAccess(to: .userSettings))
struct ThemeManagerTests {

    init() {
        UserSettings.shared = UserSettings(with: InMemorySettingsStorageProvider())
    }

    @Test("resolves the default active theme at init")
    func defaultActive() {
        let manager = ThemeManager()
        #expect(manager.currentTheme.id == BuiltInThemes.defaultID)
        #expect(manager.currentPalette.theme == manager.currentTheme)
    }

    @Test("selecting a theme updates the current theme and palette")
    func selectsTheme() {
        let manager = ThemeManager()
        manager.selectTheme(id: BuiltInThemes.dracula.id)
        #expect(manager.currentTheme == BuiltInThemes.dracula)
        #expect(manager.currentPalette.windowBackground == BuiltInThemes.dracula.background)
    }

    @Test("falls back to Solarized Dark for an unknown theme ID")
    func unknownFallback() {
        let manager = ThemeManager()
        manager.selectTheme(id: "does-not-exist")
        #expect(manager.currentTheme == BuiltInThemes.solarizedDark)
    }

    @Test("can select a freshly added custom theme")
    func selectsCustom() {
        let manager = ThemeManager()
        let custom = manager.store.duplicate(BuiltInThemes.nord, nameSuffix: " Custom")
        manager.selectTheme(id: custom.id)
        #expect(manager.currentTheme.id == custom.id)
        #expect(manager.currentTheme.name == "Nord Custom")
    }

    @Test("drives NSApplication appearance from the theme's light/dark/auto")
    func drivesAppearance() {
        // Must reference NSApplication.shared (not the NSApp implicitly-unwrapped
        // global, which is nil until the host first touches NSApplication.shared)
        // so a host that builds the manager before app setup does not crash.
        let manager = ThemeManager()
        manager.selectTheme(id: BuiltInThemes.solarizedDark.id)
        #expect(NSApplication.shared.appearance?.name == .darkAqua)
        manager.selectTheme(id: BuiltInThemes.githubLight.id)
        #expect(NSApplication.shared.appearance?.name == .aqua)
    }

    @Test("posts didChange when the theme changes")
    func postsNotification() {
        final class Flag: @unchecked Sendable { var fired = false }
        let flag = Flag()
        let manager = ThemeManager()
        let token = NotificationCenter.default.addObserver(
            forName: ThemeManager.didChangeNotification, object: manager, queue: nil
        ) { _ in flag.fired = true }
        defer { NotificationCenter.default.removeObserver(token) }

        manager.selectTheme(id: BuiltInThemes.dracula.id)
        #expect(flag.fired)
    }

    @Test("re-selecting the active theme posts nothing (no redundant reload)")
    func reselectingActiveThemePostsNothing() {
        final class Counter: @unchecked Sendable { var count = 0 }
        let counter = Counter()
        let manager = ThemeManager()
        manager.selectTheme(id: BuiltInThemes.dracula.id)
        // Drain any pending async observer fire from the first selection.
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))

        let token = NotificationCenter.default.addObserver(
            forName: ThemeManager.didChangeNotification, object: manager, queue: nil
        ) { _ in counter.count += 1 }
        defer { NotificationCenter.default.removeObserver(token) }

        manager.selectTheme(id: BuiltInThemes.dracula.id)   // already active → guard bails
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        #expect(counter.count == 0)
    }

    @Test("excludes the shared system pickers from window-background theming")
    func windowBackgroundFilter() {
        let normal = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.titled], backing: .buffered, defer: true
        )
        #expect(ThemeManager.shouldThemeBackground(of: normal))
        #expect(!ThemeManager.shouldThemeBackground(of: NSColorPanel.shared))
        #expect(!ThemeManager.shouldThemeBackground(of: NSFontPanel.shared))
    }

    @Test("text size scales the palette's type, from medium as designed to xxxLarge the largest")
    func textSizeScales() {
        #expect(TextSize.medium.scale == 1)
        let scales = TextSize.allCases.map(\.scale)
        #expect(scales == scales.sorted())
        #expect(TextSize.xxxLarge.scale == scales.max())
    }

    @Test("the manager reads the saved text size at init, and the appearance manager pushes a change")
    func textSizeReachesThePalette() {
        UserSettings.textSize.value = .xxxLarge
        defer { UserSettings.textSize.value = .medium }
        let manager = ThemeManager()
        #expect(manager.textScale == TextSize.xxxLarge.scale)
        let designed = SemanticPalette(theme: manager.currentTheme).size(.body)
        #expect(manager.currentPalette.size(.body) > designed)

        UserSettings.textSize.value = .small
        _ = AppearanceManager()
        #expect(manager.textScale == TextSize.small.scale)
    }

    @Test("a -ADHTextSize launch argument names the size for that launch; anything else leaves the saved one")
    func textSizeLaunchArgument() {
        #expect(TextSize.effective(saved: .medium, arguments: [TextSize.argumentKey: "xxxLarge"]) == .xxxLarge)
        #expect(TextSize.effective(saved: .small, arguments: [:]) == .small)
        #expect(TextSize.effective(saved: .small, arguments: [TextSize.argumentKey: "huge"]) == .small)
        #expect(TextSize.effective(saved: .small, arguments: [TextSize.argumentKey: 3]) == .small)
    }

    @Test("the app's ThemeManager() follows Increase Contrast")
    func followsIncreaseContrast() {
        AccessibilityDisplay.override = AccessibilityDisplayOptions(increaseContrast: true)
        defer { AccessibilityDisplay.override = nil }
        let manager = ThemeManager()
        #expect(manager.contrast == .increased)
    }
}
