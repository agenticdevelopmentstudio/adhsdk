import Foundation

/// Where a suite's daemon is: an app bundle in the host's
/// `Contents/Library/LoginItems/`, the folder `SMAppService.loginItem(identifier:)`
/// looks in.
public enum ApplicationSuiteDaemonLocation {

    /// `<host>/Contents/Library/LoginItems/<Name>.app`.
    public static func bundleURL(daemonName: String, hostBundleURL: URL) -> URL {
        hostBundleURL.appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("LoginItems", isDirectory: true)
            .appendingPathComponent(daemonName + ".app", isDirectory: true)
    }

    /// The host holding a helper at `<host>/Contents/Helpers/<Helper>.app`.
    public static func hostBundleURL(ofHelperAt helperBundleURL: URL) -> URL {
        helperBundleURL.standardizedFileURL
            .deletingLastPathComponent()   // Helpers
            .deletingLastPathComponent()   // Contents
            .deletingLastPathComponent()   // <Host>.app
    }
}
