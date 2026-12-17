import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit
import Combine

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
/// - in `sidebar` answers one `heading <heading>|<title>,<title>…` per
///   sidebar heading of the settings window, in order, then `end sidebar`;
/// - in `cards <heading>/<title>` loads that panel's view and answers one
///   `card <card title>|<text>;<text>…` per card on it, top to bottom (the
///   texts are its buttons' titles and its labels), then `end cards`;
/// - in `panel-png <heading>/<title> <path>` shows the settings window on
///   that panel, quietly, draws the panel's views off screen into a PNG at
///   `<path>`, and answers `png <path> <width>x<height>` or `error <reason>`;
/// - in `permissions` answers one `permission <name>|<raw reading>|<status>`
///   per permission of the record, read without asking
///   (`ApplicationSuitePermissionMeasurement`), then `end permissions`;
/// - the daemon commands of `SampleSuiteProbe+Daemon.swift` (`daemon-…`);
/// - out `shared-change <key>` each time the suite's shared preferences
///   publish another process's change, and `stamp-kvo <stamp>` each time
///   the change stamp is reported changed (diagnostics for criterion 1.4);
/// - in `shared` answers `shared stamp <stamp> theme <id> mode <mode>`, read
///   straight from the shared defaults suite;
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
///   answers `shown <window number>` once the window server lists it on screen;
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
    private var sharedChange: AnyCancellable?
    private var stampWitness: StampWitness?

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
        if let preferences = app.settings?.sharedPreferences {
            sharedChange = preferences.changes.sink { [weak self] key in self?.emit("shared-change \(key)") }
            stampWitness = StampWitness(defaults: preferences.defaults) { [weak self] stamp in
                Task { @MainActor in self?.emit("stamp-kvo \(stamp)") }
            }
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
        // A panel's path may hold spaces (`System/AI Providers`): it is the
        // rest of the line, and for `panel-png` the rest up to the last word.
        if line.hasPrefix("cards ") { return emitCards(String(line.dropFirst("cards ".count))) }
        if line.hasPrefix("panel-png "), let space = line.lastIndex(of: " ") {
            let path = line[line.index(line.startIndex, offsetBy: "panel-png ".count)..<space]
            return writePanelPNG(String(path), to: String(line[line.index(after: space)...]))
        }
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
        case ("sidebar", 1): emitSidebar()
        case ("permissions", 1): emitPermissions()
        case ("shared", 1): emitShared()
        case ("quit", 1): NSApp.terminate(nil)
        default:
            if !handleDaemon(words) { emit("error unknown command: \(line)") }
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

    private func emitShared() {
        guard let defaults = app.settings?.sharedPreferences.defaults else { return emit("shared none") }
        func text(_ key: String) -> String {
            switch defaults.object(forKey: key) {
            case let data as Data: String(decoding: data, as: UTF8.self)
            case let value?: "\(value)"
            case nil: "-"
            }
        }
        let stamp = text(ApplicationSuiteSharedPreferences.changeStampKey)
        emit("shared stamp \(stamp) theme \(text(SharedSettingKeys.activeThemeID)) mode \(text(SharedSettingKeys.appearanceMode))")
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

    /// Shows the settings window and answers once the window server lists
    /// it on screen. Ordered in, the window is not yet in the server's list
    /// for a moment (about 0.1 s on the mini), and a capture by its id then
    /// fails ("could not create image from window").
    private func showSettings() {
        app.showSettings(nil)
        let number = app.settingsWindow?.window?.windowNumber ?? 0
        Task { @MainActor in
            let deadline = Date().addingTimeInterval(5)
            while number > 0, !Self.isOnScreen(number), Date() < deadline {
                try? await Task.sleep(for: .milliseconds(20))
            }
            emit("shown \(number)")
        }
    }

    /// Whether the window server lists window `number` as on screen.
    private static func isOnScreen(_ number: Int) -> Bool {
        let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(number)) as? [[String: Any]]
        return (list?.first?[kCGWindowIsOnscreen as String] as? Bool) ?? false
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
        writePNG(of: view, to: path)
    }

    // MARK: - The settings layout

    private func emitSidebar() {
        app.makeSettingsWindow()
        for row in ApplicationSuiteSettingsLayout.sidebar(app.settingsTopics) {
            emit("heading \(row.heading)|\(row.titles.joined(separator: ","))")
        }
        emit("end sidebar")
    }

    /// The topic `<heading>/<title>`.
    private func topic(_ path: String) -> (any ComposableSettingsPanel)? {
        app.makeSettingsWindow()
        let parts = path.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        return app.settingsTopics.first { $0.descriptor.heading == parts[0] && $0.descriptor.title == parts[1] }
    }

    private func emitCards(_ path: String) {
        defer { emit("end cards") }
        guard let panel = topic(path) else { return emit("error no panel \(path)") }
        let view = panel.view
        view.layoutSubtreeIfNeeded()
        for card in ComposableSettings.ScopeCard.cards(in: view) {
            emit("card \(card.card.title)|\(card.texts.joined(separator: ";"))")
        }
    }

    private func writePanelPNG(_ path: String, to file: String) {
        guard let panel = topic(path) else { return emit("error no panel \(path)") }
        app.showSettings(nil)
        app.settingsWindow?.viewController?.selectPanel(panel)
        // The window settles the new panel's size on a later pass; draw it
        // once that has run.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            MainActor.assumeIsolated {
                self?.app.settingsWindow?.window?.contentView?.layoutSubtreeIfNeeded()
                self?.writeDrawnPNG(of: panel.view, to: file)
            }
        }
    }

    /// Draws `view`'s hierarchy into a bitmap (`cacheDisplay`, every view's
    /// `draw(_:)`, no window server capture, so it works with the screen
    /// locked and the window sunk) and writes it as a PNG at `path`. A
    /// layer render alone is blank here: a hidden window's text layers have
    /// no contents until the window server shows them.
    private func writeDrawnPNG(of view: NSView, to path: String) {
        view.layoutSubtreeIfNeeded()
        let bounds = view.bounds
        guard bounds.width > 0, bounds.height > 0,
              let bitmap = view.bitmapImageRepForCachingDisplay(in: bounds)
        else { return emit("error could not render \(bounds.size)") }
        view.cacheDisplay(in: bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            return emit("error could not encode \(bounds.size)")
        }
        do {
            try data.write(to: URL(fileURLWithPath: path))
            emit("png \(path) \(Int(bounds.width))x\(Int(bounds.height))")
        } catch {
            emit("error \(error.localizedDescription)")
        }
    }

    private func emitPermissions() {
        Task { @MainActor in
            for reading in await ApplicationSuitePermissionMeasurement.measure() {
                emit("permission \(reading.name)|\(reading.raw)|\(String(describing: reading.status))")
            }
            emit("end permissions")
        }
    }

    /// Renders `view`'s layer tree off screen (no window server capture, so
    /// it works with the screen locked) to a PNG at `path`.
    private func writePNG(of view: NSView, to path: String) {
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

    func emit(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }
}

extension SampleSuiteProbe {

    /// Reports each change of the shared preferences' change stamp, as the
    /// suite's own observer sees it, for a test that wants to know whether
    /// a lost change was never announced or announced and not published.
    final class StampWitness: NSObject, @unchecked Sendable {
        private let defaults: UserDefaults
        private let onChange: @Sendable (String) -> Void

        init(defaults: UserDefaults, onChange: @escaping @Sendable (String) -> Void) {
            self.defaults = defaults
            self.onChange = onChange
            super.init()
            defaults.addObserver(
                self, forKeyPath: ApplicationSuiteSharedPreferences.changeStampKey, options: [.new], context: nil)
        }

        deinit {
            defaults.removeObserver(self, forKeyPath: ApplicationSuiteSharedPreferences.changeStampKey)
        }

        // A defaults key is not a Swift key path.
        // swiftlint:disable:next block_based_kvo
        override func observeValue(
            forKeyPath keyPath: String?,
            of object: Any?,
            change: [NSKeyValueChangeKey: Any]?,
            context: UnsafeMutableRawPointer?
        ) {
            onChange(defaults.string(forKey: ApplicationSuiteSharedPreferences.changeStampKey) ?? "-")
        }
    }
}
