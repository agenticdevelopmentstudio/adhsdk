import Foundation

/// Registers a suite's daemon as a login item and reads its registration:
/// `SMAppService.loginItem(identifier:)` in the app
/// (`SMAppServiceDaemonRegistration`), a recording stand-in in tests.
@MainActor
public protocol ApplicationSuiteDaemonRegistering: AnyObject {
    /// The login item's registration.
    func status(identifier: String) -> ApplicationSuiteLoginItemStatus
    /// Registers the login item, which starts it.
    func register(identifier: String) throws
    /// Unregisters the login item, which stops it.
    func unregister(identifier: String) throws
    /// Opens System Settings › General › Login Items.
    func openLoginItemsSettings()
}
