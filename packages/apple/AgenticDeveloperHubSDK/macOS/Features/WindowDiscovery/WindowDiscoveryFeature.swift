import AppKit

/// The Window Discovery window's feature: the window that lists every other
/// app's windows, matched against a session's project, and the owner of its
/// scripting terms.
///
/// The Kitchen's dictionary has carried `window discovery visible`,
/// `show window discovery` and `hide window discovery` since before the
/// dictionary was composed from feature fragments
/// (`Scripting/WindowDiscoveryFeature.sdef-fragment`). The property is the
/// window's `ScriptWindow.visibleKey`, served by `ScriptingRouter`, and the
/// commands are `ScriptWindowVisibilityCommand`s, so all three show and hide
/// the one window through `present` and `close` below.
@MainActor
public final class WindowDiscoveryFeature: AppFeature {

    /// The application property the fragment's `window discovery visible` names.
    public nonisolated static let visibleScriptingKey = "scriptingWindowDiscoveryVisible"

    /// The window's scripting name (`open window "window-discovery"`).
    public nonisolated static let scriptWindowName = "window-discovery"

    /// The session whose project the window matches windows against: the
    /// frontmost one, or nil when there is none, and then the window lists
    /// every window with none marked as a match.
    private let frontSession: @MainActor () -> SessionWatcher.SessionWatcherSession?

    /// Built on first show, kept after: hiding orders it out.
    private var windowController: WindowDiscoveryWindowController?

    /// - Parameter frontSession: The session `show window discovery` opens
    ///   the window for. The host decides what "frontmost" means (the
    ///   Kitchen: its front project window's folder).
    public init(frontSession: @escaping @MainActor () -> SessionWatcher.SessionWatcherSession? = { nil }) {
        self.frontSession = frontSession
        super.init()
        featureName = "Window Discovery"
    }

    public override var scriptWindows: [ScriptWindow] {
        [.single(Self.scriptWindowName,
                 controller: { [weak self] in self?.windowController },
                 present: { [weak self] in self?.showWindow() },
                 visibleKey: Self.visibleScriptingKey)]
    }

    /// Opens the window for the frontmost session, rebuilding its list.
    /// Never activates the app: `showDiscovery(for:)` orders the window in as
    /// every `SingleWindowController` does.
    public func showWindow() {
        let controller = windowController ?? WindowDiscoveryWindowController()
        windowController = controller
        controller.showDiscovery(for: frontSession() ?? SessionWatcher.SessionWatcherSession(sessionId: ""))
    }
}

/// `show window discovery` (`WptShWDv`).
@objc(ShowWindowDiscoveryCommand)
public final class ShowWindowDiscoveryCommand: ScriptWindowVisibilityCommand {
    public override static var scriptWindowName: String { WindowDiscoveryFeature.scriptWindowName }
    public override static var windowTitle: String { "Window Discovery" }
}

/// `hide window discovery` (`WptHdWDv`).
@objc(HideWindowDiscoveryCommand)
public final class HideWindowDiscoveryCommand: ScriptWindowVisibilityCommand {
    public override static var scriptWindowName: String { WindowDiscoveryFeature.scriptWindowName }
    public override static var showsWindow: Bool { false }
    public override static var windowTitle: String { "Window Discovery" }
}
