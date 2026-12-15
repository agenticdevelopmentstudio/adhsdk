import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKUI
import AppKit

/// System › Daemon in an app of a suite that has a daemon: the daemon is one
/// for the whole suite, so everything here is under the Shared card, in a
/// group titled with the daemon's name.
///
/// This is the panel's place in the layout and its card. What the daemon is
/// doing (its status, how it runs, restarting it) is the daemon feature's,
/// which adds its rows to ``daemonGroup`` when it is built.
@MainActor
public final class ApplicationSuiteDaemonSettingsPanel: ComposableSettings.SettingsPanelViewController {

    /// The panel's title in the System list.
    public nonisolated static let title = "Daemon"

    /// The accessibility identifier of the row naming the daemon's bundle id.
    public nonisolated static let identityIdentifier = "settings.daemon.identity"

    /// The suite's daemon.
    public let daemon: ApplicationSuiteMember

    /// The daemon's group, once the view has loaded.
    public private(set) var daemonGroup: ComposableSettings.GroupView?

    public init(daemon: ApplicationSuiteMember) {
        self.daemon = daemon
        super.init(with: ComposableSettings.SettingsPanelDescriptor(
            title: Self.title,
            icon: NSImage(systemSymbolName: "server.rack", accessibilityDescription: nil)))
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override var searchKeywords: [String] {
        ["daemon", "background", "login item", daemon.name]
    }

    public override var helpContent: ComposableSettings.PanelHelp? {
        ComposableSettings.PanelHelp(topics: [
            .init(
                title: "The Daemon",
                body: "\(daemon.name) runs in the background for every app of the suite, "
                    + "so what it does is the same whichever app shows this panel.")
        ])
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        settingsView.addCardHeading(.shared)
        let group = ComposableSettings.GroupView(withTitle: daemon.name)
        let identity = ThemedLabel(string: daemon.bundleIdentifier, role: .secondaryText)
        _ = identity.accessibilityID(Self.identityIdentifier)
        group.addSettingSubview(identity)
        addGroup(group)
        daemonGroup = group
    }
}
