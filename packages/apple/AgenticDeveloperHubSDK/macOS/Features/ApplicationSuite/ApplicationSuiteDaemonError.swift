import Foundation

/// Why a call to a suite's daemon failed.
public enum ApplicationSuiteDaemonError: Error, Sendable, Equatable {
    /// The daemon is not running: its Mach service could not be reached,
    /// the connection went, or it did not answer in time.
    case notRunning(daemon: String, reason: String)
    /// The host's bundle has no daemon.
    case notFoundInBundle(daemon: String)
    /// The suite declares no daemon.
    case noDaemon
    /// The daemon answers but publishes no service called `service`.
    case serviceUnavailable(daemon: String, service: String)
}

extension ApplicationSuiteDaemonError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case let .notRunning(daemon, reason): "\(daemon) is not running (\(reason))."
        case let .notFoundInBundle(daemon): "\(daemon) is not in the app bundle."
        case .noDaemon: "The suite has no daemon."
        case let .serviceUnavailable(daemon, service): "\(daemon) publishes no service called \(service)."
        }
    }
}
