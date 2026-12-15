import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit

/// The delegate both sample apps run: it opens the app's suite settings from
/// the definition, installs them into `UserSettings.shared`, and shows one
/// window with the two shared settings it follows (the active theme id and
/// the appearance mode). Run with `SAMPLE_SUITE_PROBE=1`, it shows no window
/// and is driven over stdin and stdout instead (`SampleSuiteProbe`).
@MainActor
final class SampleSuiteAppDelegate: NSObject, NSApplicationDelegate {

    static let probeVariable = "SAMPLE_SUITE_PROBE"

    let appName: String
    private var settings: ApplicationSuiteSettings?
    private var probe: SampleSuiteProbe?
    private var window: NSWindow?
    private var label: NSTextField?
    private var themeObserver: UserSettingObserver<String>?
    private var modeObserver: UserSettingObserver<AppearanceMode>?

    init(appName: String) {
        self.appName = appName
    }

    var isProbe: Bool {
        ProcessInfo.processInfo.environment[Self.probeVariable] == "1"
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settings: ApplicationSuiteSettings
        do {
            settings = try ApplicationSuiteSettings(definition: SampleSuite.definition, appName: appName)
        } catch {
            FileHandle.standardError.write(Data("error: \(appName) could not open its suite settings: \(error)\n".utf8))
            exit(1)
        }
        settings.install()
        self.settings = settings
        if isProbe {
            let probe = SampleSuiteProbe(appName: appName, dataArea: settings.dataArea)
            self.probe = probe
            probe.start()
        } else {
            showWindow()
        }
    }

    private func showWindow() {
        let label = NSTextField(labelWithString: "")
        label.setAccessibilityIdentifier("sample-suite.settings")
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 80),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = appName
        window.contentView = label
        window.center()
        window.orderFrontRegardless()
        self.window = window
        self.label = label
        themeObserver = UserSettingObserver(UserSettings.activeThemeID) { [weak self] _ in self?.refresh() }
        modeObserver = UserSettingObserver(UserSettings.appearanceMode) { [weak self] _ in self?.refresh() }
        refresh()
    }

    private func refresh() {
        let theme = UserSettings.activeThemeID.currentValue
        let mode = UserSettings.appearanceMode.currentValue.rawValue
        label?.stringValue = "Theme: \(theme)\nAppearance: \(mode)"
    }
}
