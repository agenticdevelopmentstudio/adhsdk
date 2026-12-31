import Foundation

/// Why the engine refused a refresh, a token or a mark, apart from the switch refusals
/// in ``ClaudeAuthStoreError`` and the lock's own errors.
public enum ClaudeAccountEngineError: Error, LocalizedError, Equatable {
    /// No saved credential is kept under this item key (any more).
    case noSuchItem(String)
    /// A saved login record that holds no login.
    case noLogin(String)
    /// The item is the machine-wide login. Its refresh token is shared with
    /// Claude Code's live login and single use, so only Claude Code spends it.
    case machineLogin(String)
    /// Nothing is saved under this account name (any more).
    case noSuchAccount(String)
    /// The record a caller would use is not marked for unattended use, and the
    /// caller asked for one that is.
    case notMarked(String)
    /// A mark was written and did not read back.
    case markNotStored(String)

    public var errorDescription: String? {
        switch self {
        case .noSuchItem(let itemKey):
            return "No saved credential is kept under \(itemKey)."
        case .noLogin(let itemKey):
            return "\(itemKey) was saved without a login in it."
        case .machineLogin(let itemKey):
            return "\(itemKey) is the machine-wide login — Claude Code refreshes it, so nothing else may."
        case .noSuchAccount(let name):
            return "Nothing is saved for \(name)."
        case .notMarked(let name):
            return "\(name) is not marked for unattended use."
        case .markNotStored(let name):
            return "Couldn't change whether \(name) may run unattended: the keychain did not keep the change."
        }
    }
}
