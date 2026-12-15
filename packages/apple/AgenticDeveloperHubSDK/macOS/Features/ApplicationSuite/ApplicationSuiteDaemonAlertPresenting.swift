import Foundation

/// Shows the prompt an app of a suite shows when its daemon's login item
/// was turned off in System Settings (4.5 b): `ApplicationSuiteLoginItemAlert`
/// in the app, a recording stand-in in tests.
@MainActor
public protocol ApplicationSuiteDaemonAlertPresenting: AnyObject {
    /// Shows the prompt; true when the user chose Open Login Items Settings.
    func presentLoginItemOff(daemonName: String, appName: String, suiteName: String) -> Bool
}
