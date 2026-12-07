import Foundation

extension AccountFingerprints {

    /// Where the app publishes and the other two read. Alongside the database,
    /// in the support directory all three already share.
    ///
    /// Here rather than beside the format, which is AgenticDeveloperHubSDK's:
    /// the folder is Stenographer's, and the frameworks below Core build
    /// without naming it.
    public static var defaultPath: String {
        StenographerPaths().supportDirectory
            .appendingPathComponent("account-fingerprints.json").path
    }

    /// The account a token belongs to in the file at ``defaultPath``, or "".
    public static func accountName(forToken token: String?) -> String {
        accountName(forToken: token, atPath: defaultPath)
    }

    /// Publishes `fresh` into the file at ``defaultPath``; see
    /// `publish(_:atPath:now:)`.
    public static func publish(_ fresh: [String: String], now: Date = Date()) throws {
        try publish(fresh, atPath: defaultPath, now: now)
    }
}
