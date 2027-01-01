import AgenticDeveloperHubSDK
import Foundation

/// Why Claude Code's login was neither saved nor replaced: it can't be shown
/// whose login is in its keychain item, so whatever was written could be the
/// end of a refresh token that exists nowhere else.
public enum ClaudeLiveLoginError: Error, LocalizedError, Equatable {
    /// `~/.claude.json` or Claude Code's item changed while they were read.
    case changing
    /// The item holds the login saved as `holder`, and the file names `named`,
    /// or nobody when that is empty. `canSwitch` is false when `holder` was saved
    /// without its profile, so a switch to it can't put the name right.
    case anotherAccounts(holder: String, named: String, canSwitch: Bool = true)
    /// The item holds an earlier login than the one saved under this name, with
    /// nothing to show it is the same account's.
    case savedCopyNewer(String)
    /// The file names nobody, and another login is saved under this name.
    case nobodyNamed(String)
    /// A login is saved under this name for another account, one with another
    /// uuid. Saving would replace that account's only refresh token.
    case savedForAnotherAccount(String)
    /// The item held the login saved as `holder` while the file named `named`, or
    /// nobody, and has since moved to one no saved record holds. That may be
    /// `holder`'s, refreshed. Trying again knows nothing of `holder`, so only a
    /// new login with `claude` makes it safe.
    case anothersLoginMoved(holder: String, named: String)
    /// The same, found by a switch, which then changed nothing. When the named
    /// account has a saved login (`isNamedSaved`), a sync can file this one there
    /// with no further switch, and there is no save for the app to offer.
    case switchLoginMoved(holder: String, named: String, isNamedSaved: Bool)

    public var errorDescription: String? {
        switch self {
        case .changing:
            return "Claude Code was changing its login while it was being read, so its login was left "
                + "as it was. Try again in a moment."
        case .anotherAccounts(let holder, let named, let canSwitch):
            return "Claude Code holds the login saved as “\(holder)”, but ~/.claude.json names "
                + (named.isEmpty ? "no account" : named == holder ? "another account of that name" : "“\(named)”")
                + ", so nothing was saved. "
                + (canSwitch ? "Switch to “\(holder)”, or log in with `claude`" : "Log in with `claude`")
                + ", then try again."
        case .savedCopyNewer(let name):
            return "Claude Code holds an earlier login than the one saved as “\(name)”, and it may be another "
                + "account's, so neither was replaced. Log in with `claude`, then try again."
        case .nobodyNamed(let name):
            return "~/.claude.json names no account, and another login is already saved as “\(name)”, so it "
                + "was not replaced. Log in with `claude`, or forget “\(name)”, then try again."
        case .savedForAnotherAccount(let name):
            return "The login already saved as “\(name)” belongs to another account of that name, so it was not "
                + "replaced. If you no longer need it, forget the saved login “\(name)”, then try again."
        case .anothersLoginMoved(let holder, let named):
            return "Claude Code held the login saved as “\(holder)” while ~/.claude.json named "
                + (named.isEmpty ? "no account" : named == holder ? "another account of that name" : "“\(named)”")
                + ", and that login has changed since, so it was left as it was. Log in with `claude`, then save "
                + "that login, before you switch accounts, or a login could be saved under the wrong one."
        case .switchLoginMoved(let holder, let named, let isNamedSaved):
            return "Claude Code held the login saved as “\(holder)” while ~/.claude.json named "
                + (named.isEmpty ? "no account" : named == holder ? "another account of that name" : "“\(named)”")
                + ". That login has changed since, so the account was not switched. Log in with `claude` now"
                + (isNamedSaved ? "" : ", then save that login") + ", or the login in use may be saved under "
                + (named.isEmpty || named == holder ? "the wrong account" : "“\(named)”")
                + ". “\(holder)” may need a new login too."
        }
    }
}

/// What the sync and a switch read and write: the two places Claude Code keeps
/// its login, and the saved records. ``live`` is this Mac's own; a test's is a
/// machine held in memory, which can change between any two reads.
struct ClaudeLiveLoginAccess: Sendable {
    /// Who `~/.claude.json` names, and that account's block.
    var profile: @Sendable () async throws -> ClaudeLoginProfile
    /// Claude Code's keychain item, whole; nil when there is none.
    var item: @Sendable () async throws -> Data?
    /// Replaces that item's bytes. Only for an item that was just read.
    var replaceItem: @Sendable (Data) async throws -> Void
    /// Makes `~/.claude.json` name another account.
    var installAccountBlock: @Sendable (String) throws -> Void
    /// The saved records.
    var vault: any ClaudeAccountVault
    /// Waits for a login that is being written to land.
    var settle: @Sendable () async throws -> Void

    static let live = ClaudeLiveLoginAccess(
        profile: { try await ClaudeLoginIdentity.profile() },
        item: { try await ClaudeCodeKeychainItem.read(account: NSUserName()) },
        replaceItem: { try await ClaudeCodeKeychainItem.update(account: NSUserName(), data: $0) },
        installAccountBlock: { try ClaudeLoginIdentity.installAccountBlock($0) },
        vault: ClaudeKeychainVault(),
        settle: ClaudeAccountEngine.settle)

    /// The same places, for asking whose login is there.
    var source: ClaudeLiveLoginClaim.Source {
        .init(
            profile: profile,
            item: { [item] in
                guard let bytes = try await item(), let login = try ClaudeCredentialBlob(data: bytes).oauth()
                else { return nil }
                return .init(login: login, bytes: bytes)
            },
            settle: settle)
    }
}
