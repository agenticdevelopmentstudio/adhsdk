import Foundation
import ServiceManagement

/// The registration service of a helper. `SMAppService` answers only for the
/// calling app's own bundle, so a helper reads the registration the host
/// last published to the suite's shared preferences, and to register it
/// opens the host quietly, whose launch registers the daemon.
@MainActor
public final class ApplicationSuiteHelperDaemonRegistration: ApplicationSuiteDaemonRegistering {

    private let readPublished: () -> String?
    private let openHost: () -> Void

    /// - Parameters:
    ///   - readPublished: the host's last published status
    ///     (`SharedSettingKeys.daemonLoginItemStatus`).
    ///   - openHost: opens the host without activating it.
    public init(readPublished: @escaping () -> String?, openHost: @escaping () -> Void) {
        self.readPublished = readPublished
        self.openHost = openHost
    }

    public func status(identifier: String) -> ApplicationSuiteLoginItemStatus {
        readPublished().flatMap(ApplicationSuiteLoginItemStatus.init(rawValue:)) ?? .notRegistered
    }

    public func register(identifier: String) throws {
        openHost()
    }

    /// A helper never unregisters the suite's daemon.
    public func unregister(identifier: String) throws {}

    public func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
