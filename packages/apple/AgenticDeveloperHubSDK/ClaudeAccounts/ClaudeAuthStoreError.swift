import Foundation

/// Why a switch to a saved account was refused. Thrown by the engine
/// (`ClaudeAccountEngine.switchTo`); its descriptions are what the app and
/// `steno claude switch` show.
public enum ClaudeAuthStoreError: Error, LocalizedError, Equatable {

    case noSavedLogin(String)
    case savedLoginSpent(String)
    case noSavedProfile(String)
    case renewalUncertain(String, String)

    public var errorDescription: String? {
        switch self {
        case .noSavedProfile(let name):
            return "“\(name)” was saved without its Claude Code profile, so switching to it "
                + "would leave Claude Code naming the wrong account. Log in as \(name) with "
                + "`claude` once to save it again; you're still logged in as before."
        case .renewalUncertain(let name, let reason):
            return "Couldn't confirm the saved login for “\(name)” still works (\(reason)). "
                + "You're still logged in as before — try the switch again."
        case .savedLoginSpent(let name):
            return "The saved login for “\(name)” no longer works — it was signed out or "
                + "refreshed elsewhere. Log in as \(name) with `claude` to save it again; "
                + "you're still logged in as before."
        case .noSavedLogin(let name):
            return "“\(name)” has no saved login to switch to — only a long-lived "
                + "token, which bills against the account but can't sign this Mac in as it."
        }
    }
}
