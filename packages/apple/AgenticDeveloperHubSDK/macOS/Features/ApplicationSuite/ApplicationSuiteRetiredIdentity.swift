import Foundation

/// A bundle id one of a suite's apps shipped under before it joined the
/// suite (or before a rename): the Keychain service its secrets are still
/// filed under, which the suite's apps recover them from.
public struct ApplicationSuiteRetiredIdentity: Sendable, Hashable {

    /// The suite app that shipped under it, one of the definition's apps.
    public let appName: String

    /// The retired bundle id.
    public let bundleIdentifier: String

    public init(appName: String, bundleIdentifier: String) {
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
    }

    /// The identities an Info.plist spells as comma-separated
    /// `<App>=<bundle id>` entries, newest first; an entry with no `=`, no
    /// name or no id is skipped.
    public static func parse(_ text: String) -> [ApplicationSuiteRetiredIdentity] {
        text.split(separator: ",").compactMap { entry in
            let parts = entry.split(separator: "=", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
            return ApplicationSuiteRetiredIdentity(appName: parts[0], bundleIdentifier: parts[1])
        }
    }
}
