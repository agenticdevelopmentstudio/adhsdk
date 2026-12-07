import Foundation

extension Sessions {

    // The wire types themselves are the account engine's, in
    // AgenticDeveloperHubSDK (`ClaudeAccountsWire`), so the saved-account
    // frameworks build without this one. These names keep every caller's
    // `Sessions.` spelling; the JSON is the same types'.
    public typealias ClaudeAccountOperation = ClaudeAccountsWire.ClaudeAccountOperation
    public typealias ClaudeAccountRequestDTO = ClaudeAccountsWire.ClaudeAccountRequestDTO
    public typealias ClaudeSavedAccountSummaryDTO = ClaudeAccountsWire.ClaudeSavedAccountSummaryDTO
    public typealias ClaudeAccountResponseDTO = ClaudeAccountsWire.ClaudeAccountResponseDTO

    /// Shared wording both ends compare on.
    public enum ClaudeAccountRelay {
        /// The refusal the daemon sends when a relayed operation arrives and no app
        /// is connected to answer it. `steno` matches on this exact sentence to know
        /// that launching the app — and asking again — will help.
        public static let noCustodianReason =
            "The Stenographer app isn't running; only it can reach the saved accounts' keychain."

        /// The menu-bar app's bundle identifier, which `steno` launches in the
        /// background when it gets ``noCustodianReason``. The app's bundle id IS the
        /// launchd label (`PRODUCT_BUNDLE_IDENTIFIER` in project.yml), so it is the
        /// same constant the app and daemon both name themselves by.
        public static let appBundleIdentifier = StenographerInstance.baseLabel

        /// What a named Stenographer instance says instead of launching the app
        /// when a relayed operation finds no custodian: the installed app keeps
        /// the saved accounts and never registers with a named instance's daemon,
        /// so launching it would only wait out the timeout. Nil for the installed
        /// copy, which launches the app and asks again.
        public static func namedInstanceRefusal(instance: StenographerInstance) -> String? {
            guard let name = instance.name else { return nil }
            return "Saved Claude accounts belong to the installed Stenographer; instance '\(name)' "
                + "has no access to them. Unset STENOGRAPHER_INSTANCE to use them."
        }
    }
}
