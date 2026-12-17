import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKUI
import AppKit

/// System › Daemon in an app of a suite that has a daemon: the daemon is one
/// for the whole suite, so everything here is under the Shared card, in a
/// group titled with the daemon's name (the approved `daemon.html` mockup):
///
/// - **Status**: a coloured dot and the state's text (`settings.daemon.status`);
/// - **Open Login Items Settings…**, only while it needs approval
///   (`settings.daemon.open-login-items`);
/// - **Runs**: `At Login` or `While Apps Are Running`, the suite's shared run
///   mode (`settings.daemon.run-mode`);
/// - **Restart**, or **Start** when it can be started, disabled when it
///   cannot (`settings.daemon.restart`).
///
/// Every control has its identifier and a label. The panel follows the
/// controller's changes while it is open.
@MainActor
public final class ApplicationSuiteDaemonSettingsPanel: ComposableSettings.SettingsPanelViewController {

    /// The panel's title in the System list.
    public nonisolated static let title = "Daemon"

    public nonisolated static let statusIdentifier = "settings.daemon.status"
    public nonisolated static let runModeIdentifier = "settings.daemon.run-mode"
    public nonisolated static let restartIdentifier = "settings.daemon.restart"
    public nonisolated static let openLoginItemsIdentifier = "settings.daemon.open-login-items"
    public nonisolated static let statusTitle = "Status"
    public nonisolated static let runsTitle = "Runs"
    public nonisolated static let openLoginItemsTitle = "Open Login Items Settings…"

    /// The suite's daemon.
    public let daemon: ApplicationSuiteMember

    /// What the panel shows and drives; nil shows the daemon as not registered.
    public let controller: (any ApplicationSuiteDaemonControlling)?

    /// The run mode Runs shows with no controller: the suite definition's
    /// default (`ApplicationSuiteDefinition.daemonDefaultRunMode`).
    public let defaultRunMode: ApplicationSuiteDaemonRunMode

    /// The daemon's group, once the view has loaded.
    public private(set) var daemonGroup: ComposableSettings.GroupView?

    /// The controls, once the view has loaded.
    public private(set) var statusLabel: NSTextField?
    public private(set) var statusDot: NSImageView?
    public private(set) var runModePopup: NSPopUpButton?
    public private(set) var actionButton: NSButton?
    public private(set) var openLoginItemsButton: NSButton?
    private var openLoginItemsRow: HidingRow?

    /// - Parameters:
    ///   - daemon: the suite's daemon.
    ///   - controller: what the panel shows and drives; nil: not registered.
    ///   - defaultRunMode: the suite's default run mode, shown with no
    ///     controller.
    public init(
        daemon: ApplicationSuiteMember,
        controller: (any ApplicationSuiteDaemonControlling)? = nil,
        defaultRunMode: ApplicationSuiteDaemonRunMode = .defaultMode
    ) {
        self.daemon = daemon
        self.controller = controller
        self.defaultRunMode = defaultRunMode
        super.init(with: ComposableSettings.SettingsPanelDescriptor(
            title: Self.title,
            icon: NSImage(systemSymbolName: "server.rack", accessibilityDescription: nil)))
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override var searchKeywords: [String] {
        ["daemon", "background", "login item", "restart", "runs", daemon.name]
    }

    public override var helpContent: ComposableSettings.PanelHelp? {
        ComposableSettings.PanelHelp(topics: [
            .init(
                title: "The Daemon",
                body: "\(daemon.name) runs in the background for every app of the suite, "
                    + "so what it does is the same whichever app shows this panel."),
            .init(
                title: "Runs",
                body: "At Login starts \(daemon.name) when you log in and keeps it running when every app "
                    + "has quit. While Apps Are Running starts it with the first app and stops it "
                    + "shortly after the last one quits.")
        ])
    }

    /// The state shown: the controller's, or not registered without one.
    public var shownState: ApplicationSuiteDaemonState { controller?.state ?? .notRegistered }

    public override func viewDidLoad() {
        super.viewDidLoad()
        settingsView.addCardHeading(.shared)
        let group = ComposableSettings.GroupView(withTitle: daemon.name)

        let dot = NSImageView()
        dot.image = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)
        dot.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 9, weight: .regular)
        dot.setAccessibilityElement(false)
        let status = ComposableSettings.makeValueLabel()
        status.setAccessibilityIdentifier(Self.statusIdentifier)
        status.setAccessibilityLabel(Self.statusTitle)
        let statusValue = NSStackView(views: [dot, status])
        statusValue.spacing = 6
        let statusName = ComposableSettings.makeRowLabel(Self.statusTitle)
        group.addSettingSubview(NSView.makeSettingsRow([statusName, statusValue]))

        let open = NSButton(title: Self.openLoginItemsTitle, target: self, action: #selector(openLoginItems(_:)))
        open.setAccessibilityIdentifier(Self.openLoginItemsIdentifier)
        open.setAccessibilityLabel(Self.openLoginItemsTitle)
        let openRow = HidingRow(views: [NSView.makeSettingsRow([NSView(), open])])
        group.addSettingSubview(openRow)

        let popup = NSPopUpButton(frame: .zero, pullsDown: false)
        for mode in ApplicationSuiteDaemonRunMode.allCases {
            popup.addItem(withTitle: mode.title)
            popup.lastItem?.representedObject = mode.rawValue
        }
        popup.target = self
        popup.action = #selector(runModeChosen(_:))
        popup.setAccessibilityIdentifier(Self.runModeIdentifier)
        popup.setAccessibilityLabel(Self.runsTitle)
        group.addSettingSubview(NSView.makeSettingsRow([ComposableSettings.makeRowLabel(Self.runsTitle), popup]))

        let action = NSButton(title: shownState.actionTitle, target: self, action: #selector(actionPressed(_:)))
        action.setAccessibilityIdentifier(Self.restartIdentifier)
        group.addSettingSubview(NSView.makeSettingsRow([NSView(), action]))

        addGroup(group)
        daemonGroup = group
        statusLabel = status
        statusDot = dot
        runModePopup = popup
        actionButton = action
        openLoginItemsButton = open
        openLoginItemsRow = openRow
        controller?.addObserver { [weak self] in self?.refresh() }
        refresh()
    }

    /// Shows the controller's state and run mode.
    public func refresh() {
        let state = shownState
        statusLabel?.stringValue = state.statusText
        statusLabel?.setAccessibilityValue(state.statusText)
        statusDot?.contentTintColor = state.dotColor
        openLoginItemsRow?.setShown(state.showsOpenLoginItems)
        openLoginItemsButton?.isHidden = !state.showsOpenLoginItems
        actionButton?.title = state.actionTitle
        actionButton?.setAccessibilityLabel(state.actionTitle)
        actionButton?.isEnabled = controller != nil && state.allowsAction
        let mode = controller?.runMode ?? defaultRunMode
        runModePopup?.selectItem(at: ApplicationSuiteDaemonRunMode.allCases.firstIndex(of: mode) ?? 0)
    }

    @objc private func runModeChosen(_ sender: NSPopUpButton) {
        guard let raw = sender.selectedItem?.representedObject as? String,
              let mode = ApplicationSuiteDaemonRunMode(rawValue: raw) else { return }
        controller?.setRunMode(mode)
    }

    @objc private func actionPressed(_ sender: NSButton) {
        guard let controller else { return }
        sender.isEnabled = false
        Task { @MainActor [weak self] in
            await controller.performAction()
            self?.refresh()
        }
    }

    @objc private func openLoginItems(_ sender: NSButton) {
        controller?.openLoginItemsSettings()
    }

    /// Presses the panel's controls, for tests and the sample's probe.
    public func chooseRunMode(_ mode: ApplicationSuiteDaemonRunMode) {
        guard let popup = runModePopup, let index = ApplicationSuiteDaemonRunMode.allCases.firstIndex(of: mode)
        else { return }
        popup.selectItem(at: index)
        runModeChosen(popup)
    }

    /// Presses Restart/Start and waits for it to finish.
    public func pressAction() async {
        guard let controller, actionButton?.isEnabled == true else { return }
        await controller.performAction()
        refresh()
    }

    /// Presses Open Login Items Settings… when it is shown.
    public func pressOpenLoginItems() {
        guard let button = openLoginItemsButton, !button.isHidden else { return }
        openLoginItems(button)
    }
}

extension ApplicationSuiteDaemonSettingsPanel {

    /// The Open Login Items Settings… row, which the card drops (row and
    /// separator) while it is hidden.
    final class HidingRow: NSStackView, ComposableSettings.SelfHidingSettingsView {
        var onVisibilityChange: (() -> Void)?

        func setShown(_ shown: Bool) {
            guard isHidden == shown else { return }
            isHidden = !shown
            onVisibilityChange?()
        }
    }
}
