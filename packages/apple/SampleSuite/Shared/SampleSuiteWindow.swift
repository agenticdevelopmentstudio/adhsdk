import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS
import AgenticDeveloperHubSDKMacOS
import AppKit

/// The sample apps' one window: the two shared settings it follows (the
/// active theme id and the appearance mode). Shown quietly (sunk behind
/// the desktop) when the app runs with `-QuietWindowPresentation YES`.
@MainActor
final class SampleSuiteWindow {

    let window: NSWindow
    private let label = NSTextField(labelWithString: "")
    private var themeObserver: UserSettingObserver<String>?
    private var modeObserver: UserSettingObserver<AppearanceMode>?

    init(title: String) {
        label.setAccessibilityIdentifier("sample-suite.settings")
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 80),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = title
        window.contentView = label
        window.isReleasedWhenClosed = false
        window.center()
        themeObserver = UserSettingObserver(UserSettings.activeThemeID) { [weak self] _ in self?.refresh() }
        modeObserver = UserSettingObserver(UserSettings.appearanceMode) { [weak self] _ in self?.refresh() }
        refresh()
    }

    func show() {
        window.orderFrontQuietly()
    }

    private func refresh() {
        let theme = UserSettings.activeThemeID.currentValue
        let mode = UserSettings.appearanceMode.currentValue.rawValue
        label.stringValue = "Theme: \(theme)\nAppearance: \(mode)"
    }
}
