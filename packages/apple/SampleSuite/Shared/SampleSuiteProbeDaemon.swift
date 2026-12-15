import AgenticDeveloperHubSDKMacOS
import AppKit

/// The probe's daemon commands (phase 4), in a suite run with its daemon
/// declared (`SAMPLE_SUITE_DAEMON=1`):
///
/// - in `daemon-service` answers `daemon-service <Mach service name>`;
/// - in `remove-test-home` deletes `APP_TEST_HOME` when it is a scratch
///   folder inside the group container, answering `removed <path>`;
/// - in `daemon-state` answers `daemon-state <state text>|pid <pid or none>|mode <run mode>`;
/// - in `daemon-refresh` reads the state afresh, then answers as `daemon-state`;
/// - in `daemon-start` runs the launch path (register on the host, attach),
///   then answers as `daemon-state`;
/// - in `daemon-unregister` unregisters the login item (the host, and under
///   a scratch home only with `SAMPLE_SUITE_REGISTERS_DAEMON=1`), then
///   answers as `daemon-state`;
/// - in `daemon-restart` presses the panel's Restart/Start, then answers as `daemon-state`;
/// - in `daemon-echo <text>` calls the daemon and answers
///   `daemon-echo <text> pid <pid> ms <elapsed>` or `daemon-error ms <elapsed> <description>`;
/// - in `daemon-mode <at-login|while-apps-run>` chooses it in the panel's
///   Runs popup and answers `daemon-mode-is <mode>`; `daemon-mode` alone answers it;
/// - in `daemon-panel` loads System › Daemon and answers one
///   `control <identifier>|<label>|<title or value>|<shown|hidden>|<enabled|disabled>`
///   per control, then `end daemon-panel`;
/// - out `daemon-alert <title>` each time the app would show the Login Items
///   prompt (the probe records it instead of showing it).
///
/// Every answer is `daemon-none` when the suite declares no daemon.
extension SampleSuiteProbe {

    func handleDaemon(_ words: [String]) -> Bool {
        if words == ["remove-test-home"] {
            removeTestHome()
            return true
        }
        guard let command = words.first, command.hasPrefix("daemon-") else { return false }
        guard let controller = app.daemonController else {
            emit("daemon-none")
            return true
        }
        switch (command, words.count) {
        case ("daemon-state", 1): emitDaemonState(controller)
        case ("daemon-service", 1): emit("daemon-service \(controller.client.machServiceName)")
        case ("daemon-refresh", 1): run(controller) { await $0.refresh() }
        case ("daemon-start", 1): run(controller) { await $0.start() }
        case ("daemon-unregister", 1): run(controller) { await $0.unregister() }
        case ("daemon-restart", 1): run(controller) { await $0.performAction() }
        case ("daemon-echo", 2): echo(words[1], controller)
        case ("daemon-mode", 1): emit("daemon-mode-is \(controller.runMode.rawValue)")
        case ("daemon-mode", 2):
            guard let mode = ApplicationSuiteDaemonRunMode(rawValue: words[1]) else {
                emit("error unknown run mode \(words[1])")
                return true
            }
            daemonPanel()?.chooseRunMode(mode)
            if daemonPanel() == nil { controller.setRunMode(mode) }
            emit("daemon-mode-is \(controller.runMode.rawValue)")
        case ("daemon-panel", 1): emitDaemonPanel()
        default: emit("error unknown command: \(words.joined(separator: " "))")
        }
        return true
    }

    /// Deletes this run's scratch home, only when it is a `scratch` folder
    /// inside the suite's App Group container (where a sandboxed run keeps
    /// it), and answers `removed <path>` or `error <reason>`.
    private func removeTestHome() {
        guard let home = ProcessInfo.processInfo.environment["APP_TEST_HOME"], !home.isEmpty else {
            return emit("error no APP_TEST_HOME")
        }
        let container = ApplicationSuiteDataArea.containerURL(
            groupID: app.definition.appGroupID, home: ApplicationSuiteDataArea.realUserHome)
        let scratch = container.appendingPathComponent("scratch", isDirectory: true).standardizedFileURL.path + "/"
        guard URL(fileURLWithPath: home).standardizedFileURL.path.hasPrefix(scratch) else {
            return emit("error not a scratch home inside the group container: \(home)")
        }
        do {
            try FileManager.default.removeItem(atPath: home)
            emit("removed \(home)")
        } catch {
            emit("error \(error.localizedDescription)")
        }
    }

    private func run(
        _ controller: ApplicationSuiteDaemonController,
        _ step: @escaping @MainActor (ApplicationSuiteDaemonController) async -> Void
    ) {
        Task { @MainActor in
            await step(controller)
            emitDaemonState(controller)
        }
    }

    private func emitDaemonState(_ controller: ApplicationSuiteDaemonController) {
        let pid = controller.state.pid.map(String.init) ?? "none"
        emit("daemon-state \(controller.state.statusText)|pid \(pid)|mode \(controller.runMode.rawValue)")
    }

    private func echo(_ text: String, _ controller: ApplicationSuiteDaemonController) {
        let client = controller.client
        let started = Date()
        Task { @MainActor in
            do {
                let answer = try await client.echo(text)
                let elapsed = Int(Date().timeIntervalSince(started) * 1000)
                emit("daemon-echo \(answer.text) pid \(answer.pid) ms \(elapsed)")
            } catch {
                let elapsed = Int(Date().timeIntervalSince(started) * 1000)
                emit("daemon-error ms \(elapsed) \(error.localizedDescription)")
            }
        }
    }

    private func daemonPanel() -> ApplicationSuiteDaemonSettingsPanel? {
        guard let panel = app.listedSettingsPanels[.daemon] as? ApplicationSuiteDaemonSettingsPanel else { return nil }
        _ = panel.view
        return panel
    }

    private func emitDaemonPanel() {
        guard let panel = daemonPanel() else { return emit("end daemon-panel") }
        panel.refresh()
        let controls: [NSControl?] = [
            panel.statusLabel, panel.runModePopup, panel.actionButton, panel.openLoginItemsButton
        ]
        for case let control? in controls {
            let identifier = control.accessibilityIdentifier()
            let label = control.accessibilityLabel() ?? ""
            let text = (control as? NSPopUpButton)?.titleOfSelectedItem
                ?? (control as? NSButton)?.title ?? control.stringValue
            let shown = control.isHidden ? "hidden" : "shown"
            let enabled = control.isEnabled ? "enabled" : "disabled"
            emit("control \(identifier)|\(label)|\(text)|\(shown)|\(enabled)")
        }
        emit("end daemon-panel")
    }
}
