import Foundation

/// A login item's registration as `SMAppService` reports it, one value per
/// `SMAppService.Status`, so a test can stand in for the system.
public enum ApplicationSuiteLoginItemStatus: String, Sendable, CaseIterable {
    /// `.enabled`: registered and allowed.
    case enabled
    /// `.requiresApproval`: registered, waiting for the user in Login Items.
    case requiresApproval
    /// `.notRegistered`.
    case notRegistered
    /// `.notFound`: the system knows no such login item. Also what it says
    /// for one in the bundle that was never registered.
    case notFound
}
