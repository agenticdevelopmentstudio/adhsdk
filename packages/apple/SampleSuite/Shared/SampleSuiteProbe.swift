import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit

/// Lets a test drive a running sample app over its standard input and read
/// what it saw on its standard output, one line each.
///
/// Every app:
/// - out `ready <app> <pid> <data area path>` once the suite's parts are in place;
/// - out `observed <key> <value>` each time the active theme id or the
///   appearance mode changes in this process (whichever process wrote it);
/// - in `set <key> <value>` writes the setting through `UserSettings`;
/// - in `get <key>` answers `value <key> <value>`;
/// - in `info` answers `info member <name> <bundle id> database <path> policy <policy> status-item <yes|no>`;
/// - in `main-menu` answers one `item <identifier>|<title>` per main menu
///   item (depth first), then `end main-menu`;
/// - in `general` answers one `row <identifier>|<label>` per accessibility
///   element of the General panel's view that has an identifier, then `end general`;
/// - in `quit` ends the app.
///
/// The host also:
/// - in `launch <helper>` answers `launched <helper> <pid>` or `launch-error <helper> <message>`;
/// - in `quit-helper <helper>` answers `quit <helper> pids <a,b> still <c,d>`;
/// - in `quit-all` answers one `quit ...` line per helper, then `end quit-all`;
/// - in `status-menu` answers one `item <identifier>|<title>|<key>` per status
///   menu item (`none` alone when there is no status item), then `end status-menu`;
/// - in `state` answers `state dock <on|off> menu-bar <on|off> icon <id> policy <policy> status-item <yes|no> image <icon id>`;
/// - in `dock <on|off>`, `menu-bar <on|off>` and `icon <id>` sets them,
///   answering with a `state` line;
/// - in `show-settings` shows the settings window on General, quietly, and
///   answers `shown <window number>`;
/// - in `chooser-pixels` renders the icon chooser's layers and answers one
///   `pixels <icon id> <n>` per button, `n` the accent-coloured pixels on
///   the button's edge, then `end chooser-pixels`;
/// - in `general-png <path>` renders the General panel's layer tree off
///   screen (no window server capture, so it works with the screen locked)
///   to a PNG at `<path>` and answers `png <path> <width>x<height>` or
///   `error <reason>`.
///
/// `<key>` is `theme.active_theme_id` or `appearance_mode`. Under the probe
/// the app is held at `.prohibited`, so it cannot come forward; the policy
/// it asked for is what `policy` reports.
@MainActor
final class SampleSuiteProbe {

    private static var running: SampleSuiteProbe?

    let app: ApplicationSuiteAppDelegate
    private var themeObserver: UserSettingObserver<String>?
    private var modeObserver: UserSettingObserver<AppearanceMode>?

    private init(app: ApplicationSuiteAppDelegate) {
        self.app = app
    }

    /// Starts the probe for `app` and keeps it for the run.
    static func start(for app: ApplicationSuiteAppDelegate) {
        let probe = SampleSuiteProbe(app: app)
        running = probe
        probe.start()
    }

    private var host: ApplicationSuiteHostAppDelegate? { app as? ApplicationSuiteHostAppDelegate }

    private func start() {
        themeObserver = UserSettingObserver(UserSettings.activeThemeID) { [weak self] value in
            self?.emit("observed \(SharedSettingKeys.activeThemeID) \(value)")
        }
        modeObserver = UserSettingObserver(UserSettings.appearanceMode) { [weak self] mode in
            self?.emit("observed \(SharedSettingKeys.appearanceMode) \(mode.rawValue)")
        }
        // A test drives the probe through a pipe and ends the app by closing
        // it. A helper the host launches through Launch Services inherits
        // the probe variable but has /dev/null for input, so its end of
        // input is not a request to quit.
        var input = stat()
        let drivenByPipe = fstat(STDIN_FILENO, &input) == 0 && (input.st_mode & S_IFMT) == S_IFIFO
        let thread = Thread { [weak self] in
            while let line = readLine() {
                Task { @MainActor in self?.handle(line) }
            }
            if drivenByPipe { Task { @MainActor in NSApp.terminate(nil) } }
        }
        thread.name = "SampleSuiteProbe.stdin"
        thread.start()
        let area = app.settings?.dataArea.url.path ?? "none"
        emit("ready \(app.appName) \(ProcessInfo.processInfo.processIdentifier) \(area)")
    }

    private func handle(_ line: String) {
        let words = line.split(separator: " ", maxSplits: 2).map(String.init)
        switch (words.first, words.count) {
        case ("set", 3): set(words[1], to: words[2])
        case ("get", 2): emit("value \(words[1]) \(value(of: words[1]) ?? "unknown-key")")
        case ("info", 1): emitInfo()
        case ("main-menu", 1): emitMenu(app.mainMenu ?? NSApp.mainMenu, name: "main-menu")
        case ("general", 1): emitGeneral()
        case ("launch", 2): launch(words[1])
        case ("quit-helper", 2): quitHelper(words[1])
        case ("quit-all", 1): quitAll()
        case ("status-menu", 1): emitStatusMenu()
        case ("state", 1): emitState()
        case ("dock", 2): host?.presentation?.setShowsInDock(words[1] == "on"); emitState()
        case ("menu-bar", 2): host?.presentation?.setShowsInMenuBar(words[1] == "on"); emitState()
        case ("icon", 2): host?.presentation?.chooseIcon(id: words[1]); emitState()
        case ("show-settings", 1): showSettings()
        case ("chooser-pixels", 1): emitChooserPixels()
        case ("general-png", 2): writeGeneralPNG(to: words[1])
        case ("quit", 1): NSApp.terminate(nil)
        default: emit("error unknown command: \(line)")
        }
    }

    // MARK: - Settings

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

    // MARK: - Reports

    private func emitInfo() {
        let member = app.member.map { "\($0.name) \($0.bundleIdentifier)" } ?? "none none"
        let database = app.settings?.dataArea.databaseURL(forApp: app.appName).path ?? "none"
        let statusItem = (host?.presentation?.statusItem != nil) ? "yes" : "no"
        emit("info member \(member) database \(database) policy \(policyName) status-item \(statusItem)")
    }

    private var policyName: String {
        switch app.requestedActivationPolicy {
        case .regular: "regular"
        case .accessory: "accessory"
        case .prohibited: "prohibited"
        case nil: "none"
        @unknown default: "unknown"
        }
    }

    private func emitMenu(_ menu: NSMenu?, name: String) {
        func walk(_ menu: NSMenu) {
            for item in menu.items {
                guard !item.isSeparatorItem else { continue }
                let identifier = item.accessibilityIdentifier()
                let key = item.keyEquivalent.isEmpty ? "" : "|\(item.keyEquivalent)"
                let image = item.image == nil ? "" : "|image"
                emit("item \(identifier)|\(item.title)\(key)\(image)")
                if let submenu = item.submenu { walk(submenu) }
            }
        }
        if let menu { walk(menu) }
        emit("end \(name)")
    }

    private func emitStatusMenu() {
        guard let item = host?.presentation?.statusItem else {
            emit("none")
            emit("end status-menu")
            return
        }
        emitMenu(item.menu, name: "status-menu")
    }

    /// Loads the General panel's view without showing its window, and
    /// reports the Dock and Menu Bar group's controls, if any.
    private func emitGeneral() {
        _ = app.generalPanel?.view
        if let group = host?.dockAndMenuBarGroup {
            for toggle in [group.dockRow.toggle, group.menuBarRow.toggle] {
                let state = toggle.state == .on ? "on" : "off"
                emit("row \(toggle.accessibilityIdentifier())|\(toggle.accessibilityLabel() ?? "")|\(state)")
            }
            for button in group.chooser.buttons {
                let border = ApplicationSuiteMenuBarIconChooser.hasBorder(button) ? "border" : "no-border"
                let enabled = button.isEnabled ? "enabled" : "disabled"
                emit("row \(button.accessibilityIdentifier())|\(button.accessibilityLabel() ?? "")|\(border)|\(enabled)")
            }
        }
        emit("end general")
    }

    private func emitState() {
        guard let host, let presentation = host.presentation else {
            emit("state none policy \(policyName) status-item no")
            return
        }
        let state = presentation.state
        emit("state dock \(state.showsInDock ? "on" : "off") menu-bar \(state.showsInMenuBar ? "on" : "off") "
            + "icon \(presentation.chosenIcon.id) policy \(policyName) "
            + "status-item \(presentation.statusItem != nil ? "yes" : "no")")
    }

    private func showSettings() {
        app.showSettings(nil)
        let number = app.settingsWindow?.window?.windowNumber ?? 0
        emit("shown \(number)")
    }

    /// Counts, per chooser button, the pixels on its edge whose colour is
    /// the accent colour, from a render of the chooser's layer tree (a
    /// layer border is drawn by Core Animation, never by `draw(_:)`).
    private func emitChooserPixels() {
        defer { emit("end chooser-pixels") }
        _ = app.generalPanel?.view
        guard let chooser = host?.dockAndMenuBarGroup?.chooser else { return }
        chooser.layoutSubtreeIfNeeded()
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
        for (index, button) in chooser.buttons.enumerated() {
            let count = button.layer
                .flatMap { SampleSuiteLayerPixels(layer: $0, size: button.bounds.size) }
                .map { $0.count(onEdgeOf: button.bounds, band: 2, matching: accent) } ?? 0
            emit("pixels \(chooser.icons[index].id) \(count)")
        }
    }

    /// Renders the General panel's view, as laid out in its settings
    /// window, to a PNG at `path`.
    private func writeGeneralPNG(to path: String) {
        guard let view = app.generalPanel?.view else { return emit("error no general panel") }
        view.wantsLayer = true
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let layer = view.layer,
              let render = SampleSuiteLayerPixels(layer: layer, size: view.bounds.size),
              let data = render.pngData()
        else { return emit("error could not render \(view.bounds.size)") }
        do {
            try data.write(to: URL(fileURLWithPath: path))
            emit("png \(path) \(Int(view.bounds.width))x\(Int(view.bounds.height))")
        } catch {
            emit("error \(error.localizedDescription)")
        }
    }

    // MARK: - Helpers

    private func launch(_ name: String) {
        guard let host else { return emit("error not the host") }
        Task { @MainActor in
            do {
                let pid = try await host.launcher.launch(name)
                emit("launched \(name) \(pid)")
            } catch {
                emit("launch-error \(name) \(error.localizedDescription)")
            }
        }
    }

    private func quitHelper(_ name: String) {
        guard let host else { return emit("error not the host") }
        Task { @MainActor in
            emitQuit(await host.launcher.quit(name))
        }
    }

    private func quitAll() {
        guard let host else { return emit("error not the host") }
        Task { @MainActor in
            for result in await host.launcher.quitAll() { emitQuit(result) }
            emit("end quit-all")
        }
    }

    private func emitQuit(_ result: ApplicationSuiteQuitResult) {
        let pids = result.pids.map(String.init).joined(separator: ",")
        let still = result.stillRunning.map(String.init).joined(separator: ",")
        emit("quit \(result.name) pids \(pids.isEmpty ? "-" : pids) still \(still.isEmpty ? "-" : still)")
    }

    private func emit(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }
}
