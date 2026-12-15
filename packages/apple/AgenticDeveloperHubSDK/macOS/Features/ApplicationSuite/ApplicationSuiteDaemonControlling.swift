import Foundation

/// What the Daemon settings panel shows and drives:
/// `ApplicationSuiteDaemonController` in the app, a stand-in in tests.
@MainActor
public protocol ApplicationSuiteDaemonControlling: AnyObject {
    /// The daemon's name, the panel's group title.
    var daemonName: String { get }
    /// The daemon's state.
    var state: ApplicationSuiteDaemonState { get }
    /// The suite's run mode.
    var runMode: ApplicationSuiteDaemonRunMode { get }
    /// Stores the run mode for the suite and tells the daemon.
    func setRunMode(_ mode: ApplicationSuiteDaemonRunMode)
    /// Restart when running, Start when it can be started.
    func performAction() async
    /// Opens System Settings › General › Login Items.
    func openLoginItemsSettings()
    /// Calls `observer` after every change of state or run mode.
    func addObserver(_ observer: @escaping @MainActor () -> Void)
}
