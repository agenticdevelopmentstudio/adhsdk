import Foundation
import ServiceManagement

/// The registration service of a running host: `SMAppService.loginItem(identifier:)`,
/// the login item being the daemon in the host's
/// `Contents/Library/LoginItems/`. Never `SMAppService.agent`, `mainApp` or
/// a launchd plist, so nothing is written in `~/Library/LaunchAgents`.
///
/// Only the host can use it: `SMAppService` looks the login item up in the
/// calling app's own bundle, and a helper's bundle holds none.
@MainActor
public final class SMAppServiceDaemonRegistration: ApplicationSuiteDaemonRegistering {

    public init() {}

    public func status(identifier: String) -> ApplicationSuiteLoginItemStatus {
        Self.status(SMAppService.loginItem(identifier: identifier).status)
    }

    public func register(identifier: String) throws {
        try SMAppService.loginItem(identifier: identifier).register()
    }

    public func unregister(identifier: String) throws {
        try SMAppService.loginItem(identifier: identifier).unregister()
    }

    public func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// The toolkit's value for a system status.
    public nonisolated static func status(_ status: SMAppService.Status) -> ApplicationSuiteLoginItemStatus {
        switch status {
        case .enabled: .enabled
        case .requiresApproval: .requiresApproval
        case .notRegistered: .notRegistered
        case .notFound: .notFound
        @unknown default: .notFound
        }
    }
}
