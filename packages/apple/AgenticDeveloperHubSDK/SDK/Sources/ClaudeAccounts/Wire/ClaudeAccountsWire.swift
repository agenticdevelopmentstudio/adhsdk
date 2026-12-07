import Foundation

/// The saved Claude accounts' wire types: what a `claude` account command asks
/// a host for and what comes back, JSON-coded across XPC or in process.
///
/// They live here, below every framework that speaks them, so the account
/// engine and its command library build without AgenticDeveloperHubSDKCore.
/// Core keeps the `Sessions.` names for them as typealiases.
public enum ClaudeAccountsWire {}
