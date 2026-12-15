import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Criterion 4.4: System › Daemon, one Shared card, as the approved
/// `daemon.html` mockup draws it, over a stand-in controller
/// (`FakeDaemonControl`) whose state each test sets. The capture of the
/// sample helper's panel is the live check's (`SampleSuiteDaemonTests`).
@MainActor
final class ApplicationSuiteDaemonPanelTests: XCTestCase {

    private let daemon = ApplicationSuiteMember(
        name: "adhd", bundleIdentifier: "com.agenticdevelopmentstudio.adkitchen.adhd")

    private func panel(
        _ state: ApplicationSuiteDaemonState
    ) -> (ApplicationSuiteDaemonSettingsPanel, FakeDaemonControl) {
        let control = FakeDaemonControl(state: state)
        let panel = ApplicationSuiteDaemonSettingsPanel(daemon: daemon, controller: control)
        _ = panel.view
        return (panel, control)
    }

    /// 4.4.1: one Shared card holding a group titled with the daemon's name.
    func test_4_4_1_oneSharedCardWithDaemonGroup() {
        let (panel, _) = panel(.running(pid: 48213, version: "0.9.14"))
        let cards = ComposableSettings.ScopeCard.cards(in: panel.view)
        XCTAssertEqual(cards.count, 1)
        XCTAssertEqual(cards.first?.card, .shared)
        XCTAssertEqual(panel.daemonGroup?.title, "adhd")
        XCTAssertTrue(cards.first?.contains("Status") ?? false)
        XCTAssertTrue(cards.first?.contains("Runs") ?? false)
        XCTAssertEqual(ApplicationSuiteDaemonSettingsPanel.title, "Daemon")
    }

    private func assertStatus(
        _ state: ApplicationSuiteDaemonState, _ text: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        let (panel, _) = panel(state)
        XCTAssertEqual(panel.statusLabel?.stringValue, text, file: file, line: line)
        XCTAssertEqual(panel.statusLabel?.accessibilityIdentifier(), "settings.daemon.status", file: file, line: line)
        XCTAssertEqual(panel.statusLabel?.accessibilityLabel(), "Status", file: file, line: line)
        XCTAssertEqual(panel.statusDot?.contentTintColor, state.dotColor, file: file, line: line)
    }

    /// 4.4.2 (a): running.
    func test_4_4_2_statusRunning() {
        assertStatus(.running(pid: 48213, version: "0.9.14"), "Running — pid 48213, version 0.9.14")
    }

    /// 4.4.2 (a): registered, not running.
    func test_4_4_2_statusRegisteredNotRunning() {
        assertStatus(.registeredNotRunning, "Registered, not running")
    }

    /// 4.4.2 (a): needs approval.
    func test_4_4_2_statusNeedsApproval() {
        assertStatus(.needsApproval, "Needs your approval in Login Items")
    }

    /// 4.4.2 (a): not registered.
    func test_4_4_2_statusNotRegistered() {
        assertStatus(.notRegistered, "Not registered")
    }

    /// 4.4.2 (a): not found in the bundle.
    func test_4_4_2_statusNotFoundInBundle() {
        assertStatus(.notFoundInBundle, "Not found in the app bundle")
    }

    /// 4.4.3: the Status row follows a change of state while the panel is open.
    func test_4_4_3_statusFollowsStateChange() {
        let (panel, control) = panel(.registeredNotRunning)
        control.state = .running(pid: 7, version: "1.0")
        XCTAssertEqual(panel.statusLabel?.stringValue, "Running — pid 7, version 1.0")
    }

    /// 4.4.4 (b): the Runs popup offers the two modes, shows the shared one,
    /// and choosing one writes it.
    func test_4_4_4_runsPopupShowsAndWritesMode() throws {
        let (panel, control) = panel(.running(pid: 1, version: "1"))
        let popup = try XCTUnwrap(panel.runModePopup)
        XCTAssertEqual(popup.accessibilityIdentifier(), "settings.daemon.run-mode")
        XCTAssertEqual(popup.accessibilityLabel(), "Runs")
        XCTAssertEqual(popup.itemTitles, ["At Login", "While Apps Are Running"])
        XCTAssertEqual(popup.titleOfSelectedItem, "At Login")
        panel.chooseRunMode(.whileAppsRun)
        XCTAssertEqual(control.setModes, [.whileAppsRun])
        XCTAssertEqual(popup.titleOfSelectedItem, "While Apps Are Running")
    }

    /// 4.4.4 (b): through the real controller, choosing writes the suite's shared setting.
    func test_4_4_4_choosingWritesSharedSetting() throws {
        let scratch = try ApplicationSuiteScratch()
        defer { scratch.remove() }
        let rig = DaemonControllerRig(scratch: scratch, allowsRegistration: false)
        let panel = ApplicationSuiteDaemonSettingsPanel(daemon: DaemonControllerRig.daemon, controller: rig.controller)
        _ = panel.view
        panel.chooseRunMode(.atLogin)
        XCTAssertEqual(rig.preferences.defaults.string(forKey: SharedSettingKeys.daemonRunMode), "at-login")
    }

    /// 4.4.5 (c): Restart restarts the daemon, after which the pid differs.
    func test_4_4_5_restartChangesPid() async throws {
        let (panel, control) = panel(.running(pid: 5001, version: "0.9.14"))
        let button = try XCTUnwrap(panel.actionButton)
        XCTAssertEqual(button.title, "Restart")
        XCTAssertEqual(button.accessibilityIdentifier(), "settings.daemon.restart")
        XCTAssertTrue(button.isEnabled)
        await panel.pressAction()
        XCTAssertEqual(control.actions, 1)
        XCTAssertNotEqual(control.state.pid, 5001)
        XCTAssertNotNil(control.state.pid)
    }

    /// 4.4.6 (c): Start when it can be started; disabled when it cannot.
    func test_4_4_6_startOrDisabledByState() async {
        for state in [ApplicationSuiteDaemonState.registeredNotRunning, .notRegistered] {
            let (panel, control) = panel(state)
            XCTAssertEqual(panel.actionButton?.title, "Start", "\(state)")
            XCTAssertEqual(panel.actionButton?.isEnabled, true, "\(state)")
            await panel.pressAction()
            XCTAssertTrue(control.state.isRunning, "\(state)")
        }
        for state in [ApplicationSuiteDaemonState.needsApproval, .notFoundInBundle] {
            let (panel, control) = panel(state)
            XCTAssertEqual(panel.actionButton?.isEnabled, false, "\(state)")
            await panel.pressAction()
            XCTAssertEqual(control.actions, 0, "\(state)")
        }
    }

    /// 4.4.7 (d): needing approval shows Open Login Items Settings…, which
    /// opens the Login Items settings (through the injected opener).
    func test_4_4_7_needsApprovalShowsOpenLoginItems() throws {
        let (panel, control) = panel(.needsApproval)
        let button = try XCTUnwrap(panel.openLoginItemsButton)
        XCTAssertFalse(button.isHidden)
        XCTAssertEqual(button.title, "Open Login Items Settings…")
        XCTAssertEqual(button.accessibilityIdentifier(), "settings.daemon.open-login-items")
        panel.pressOpenLoginItems()
        XCTAssertEqual(control.openedLoginItems, 1)
    }

    /// 4.4.7 (d): the real controller sends it to the registration service's opener.
    func test_4_4_7_openerIsRegistrationService() throws {
        let scratch = try ApplicationSuiteScratch()
        defer { scratch.remove() }
        let rig = DaemonControllerRig(scratch: scratch, status: .requiresApproval, allowsRegistration: false)
        rig.controller.openLoginItemsSettings()
        XCTAssertEqual(rig.registration.openedLoginItems, 1)
    }

    /// 4.4.8 (d): in every other state the button is absent.
    func test_4_4_8_openLoginItemsAbsentOtherwise() {
        for state in [ApplicationSuiteDaemonState.running(pid: 1, version: "1"), .registeredNotRunning,
                      .notRegistered, .notFoundInBundle] {
            let (panel, control) = panel(state)
            XCTAssertEqual(panel.openLoginItemsButton?.isHidden, true, "\(state)")
            panel.pressOpenLoginItems()
            XCTAssertEqual(control.openedLoginItems, 0, "\(state)")
        }
    }

    /// 4.4.9 (e): every control has an identifier and a non-empty label; a
    /// walk of the panel finds none without both.
    func test_4_4_9_everyControlHasIdentifierAndLabel() {
        for state in [ApplicationSuiteDaemonState.running(pid: 1, version: "1"), .needsApproval] {
            let (panel, _) = panel(state)
            var controls: [NSControl] = []
            func walk(_ view: NSView) {
                if let control = view as? NSControl, control is NSButton || control is NSPopUpButton
                    || control.accessibilityIdentifier() == ApplicationSuiteDaemonSettingsPanel.statusIdentifier {
                    controls.append(control)
                }
                view.subviews.forEach(walk)
            }
            walk(panel.view)
            let identifiers = Set(controls.map { $0.accessibilityIdentifier() })
            XCTAssertEqual(identifiers, [
                "settings.daemon.status", "settings.daemon.run-mode", "settings.daemon.restart",
                "settings.daemon.open-login-items"
            ], "\(state)")
            for control in controls {
                XCTAssertFalse(control.accessibilityIdentifier().isEmpty)
                XCTAssertFalse((control.accessibilityLabel() ?? "").isEmpty, control.accessibilityIdentifier())
            }
        }
    }
}
