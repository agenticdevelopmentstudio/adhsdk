import Foundation

/// Why the engine refused a refresh or a token, apart from the switch refusals
/// in ``ClaudeAuthStoreError`` and the lock's own errors.
public enum ClaudeAccountEngineError: Error, LocalizedError, Equatable {
    /// No saved credential is kept under this item key (any more).
    case noSuchItem(String)
    /// A saved login record that holds no login.
    case noLogin(String)
    /// The item is the machine-wide login. Its refresh token is shared with
    /// Claude Code's live login and single use, so only Claude Code spends it.
    case machineLogin(String)

    public var errorDescription: String? {
        switch self {
        case .noSuchItem(let itemKey):
            return "No saved credential is kept under \(itemKey)."
        case .noLogin(let itemKey):
            return "\(itemKey) was saved without a login in it."
        case .machineLogin(let itemKey):
            return "\(itemKey) is the machine-wide login — Claude Code refreshes it, so nothing else may."
        }
    }
}
