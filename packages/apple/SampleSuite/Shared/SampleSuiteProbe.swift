import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit

/// Lets a test drive a running sample app over its standard input and read
/// what it saw on its standard output, one line each:
///
/// - out `ready <app> <pid> <data area path>` once the settings are installed;
/// - out `observed <key> <value>` each time the active theme id or the
///   appearance mode changes in this process (whichever process wrote it);
/// - in `set <key> <value>` writes the setting through `UserSettings`;
/// - in `get <key>` answers `value <key> <value>`;
/// - in `quit` ends the app.
///
/// `<key>` is `theme.active_theme_id` or `appearance_mode`. Under the probe
/// the app is never activated (`.prohibited`), so it cannot come forward.
@MainActor
final class SampleSuiteProbe {

    let appName: String
    let dataArea: ApplicationSuiteDataArea
    private var themeObserver: UserSettingObserver<String>?
    private var modeObserver: UserSettingObserver<AppearanceMode>?

    init(appName: String, dataArea: ApplicationSuiteDataArea) {
        self.appName = appName
        self.dataArea = dataArea
    }

    func start() {
        themeObserver = UserSettingObserver(UserSettings.activeThemeID) { [weak self] value in
            self?.emit("observed \(SharedSettingKeys.activeThemeID) \(value)")
        }
        modeObserver = UserSettingObserver(UserSettings.appearanceMode) { [weak self] mode in
            self?.emit("observed \(SharedSettingKeys.appearanceMode) \(mode.rawValue)")
        }
        let thread = Thread { [weak self] in
            while let line = readLine() {
                Task { @MainActor in self?.handle(line) }
            }
            Task { @MainActor in NSApp.terminate(nil) }
        }
        thread.name = "SampleSuiteProbe.stdin"
        thread.start()
        emit("ready \(appName) \(ProcessInfo.processInfo.processIdentifier) \(dataArea.url.path)")
    }

    private func handle(_ line: String) {
        let words = line.split(separator: " ", maxSplits: 2).map(String.init)
        switch words.first {
        case "set" where words.count == 3:
            set(words[1], to: words[2])
        case "get" where words.count == 2:
            emit("value \(words[1]) \(value(of: words[1]) ?? "unknown-key")")
        case "quit":
            NSApp.terminate(nil)
        default:
            emit("error unknown command: \(line)")
        }
    }

    private func set(_ key: String, to value: String) {
        switch key {
        case SharedSettingKeys.activeThemeID:
            UserSettings.activeThemeID.value = value
        case SharedSettingKeys.appearanceMode:
            guard let mode = AppearanceMode(rawValue: value) else {
                emit("error unknown appearance mode: \(value)")
                return
            }
            UserSettings.appearanceMode.value = mode
        default:
            emit("error unknown key: \(key)")
        }
    }

    private func value(of key: String) -> String? {
        switch key {
        case SharedSettingKeys.activeThemeID: UserSettings.activeThemeID.value
        case SharedSettingKeys.appearanceMode: UserSettings.appearanceMode.value.rawValue
        default: nil
        }
    }

    private func emit(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }
}
