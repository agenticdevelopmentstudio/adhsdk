import Foundation

/// What quitting one helper did.
public struct ApplicationSuiteQuitResult: Equatable, Sendable {

    /// The helper's name.
    public let name: String

    /// The pids that were running from the helper's URL when the quit began.
    public let pids: [pid_t]

    /// The pids still running when the wait ended: a helper that refused or
    /// ignored the request. Empty when every one ended.
    public let stillRunning: [pid_t]

    public init(name: String, pids: [pid_t], stillRunning: [pid_t]) {
        self.name = name
        self.pids = pids
        self.stillRunning = stillRunning
    }

    /// Whether the helper was running at all.
    public var wasRunning: Bool { !pids.isEmpty }

    /// Whether every process of the helper ended (true when none ran).
    public var didQuit: Bool { stillRunning.isEmpty }
}
