import AppKit

/// The app-modal alert an app shows when the suite's daemon is turned off in
/// Login Items: titled with the daemon's name, with `Open Login Items
/// Settings` (the default) and `Not Now`.
@MainActor
public final class ApplicationSuiteLoginItemAlert: ApplicationSuiteDaemonAlertPresenting {

    public nonisolated static let openButtonTitle = "Open Login Items Settings"
    public nonisolated static let notNowButtonTitle = "Not Now"

    public init() {}

    /// `<daemon> is turned off in Login Items`.
    public nonisolated static func title(daemonName: String) -> String {
        "\(daemonName) is turned off in Login Items"
    }

    /// What the alert explains, naming the app that noticed and the daemon.
    public nonisolated static func message(daemonName: String, appName: String, suiteName: String) -> String {
        "\(appName) works through \(daemonName), the \(suiteName) daemon. "
            + "Turn it on in System Settings › General › Login Items & Extensions."
    }

    /// The alert, built but not shown.
    public static func makeAlert(daemonName: String, appName: String, suiteName: String) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title(daemonName: daemonName)
        alert.informativeText = message(daemonName: daemonName, appName: appName, suiteName: suiteName)
        let open = alert.addButton(withTitle: openButtonTitle)
        open.setAccessibilityIdentifier("alert.open-login-items-settings")
        let notNow = alert.addButton(withTitle: notNowButtonTitle)
        notNow.setAccessibilityIdentifier("alert.not-now")
        return alert
    }

    public func presentLoginItemOff(daemonName: String, appName: String, suiteName: String) -> Bool {
        Self.makeAlert(daemonName: daemonName, appName: appName, suiteName: suiteName)
            .runModal() == .alertFirstButtonReturn
    }
}
