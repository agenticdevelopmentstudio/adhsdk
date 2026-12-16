import Foundation

/// Stenographer's daemon could not be read: a ``StenographerDaemonService``
/// read answered nil. What every session pane shows in place of its list
/// (the Sessions, Conversations, AI Oversight and AI Log windows, and the Git
/// window's agent sessions), in the words AI Oversight's Scripts tab uses, so
/// an absent daemon never reads as "no sessions" or "no interactions".
///
/// One type for every pane: the pane keeps working and shows its list again
/// on the first reload after the daemon answers.
public struct StenographerDaemonUnreachable: Error, Equatable, Sendable, LocalizedError {
    /// The text each pane shows.
    public static let message = "Daemon unreachable"

    public init() {}

    public var errorDescription: String? { Self.message }
}
