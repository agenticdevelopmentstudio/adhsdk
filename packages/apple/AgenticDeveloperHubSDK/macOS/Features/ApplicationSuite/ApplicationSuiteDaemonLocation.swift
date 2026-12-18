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

    /// The `CFBundleShortVersionString` of the daemon bundle at `url`, read
    /// from its `Contents/Info.plist` each time (never a cached `Bundle`),
    /// or nil when it cannot be read.
    public static func version(ofDaemonAt url: URL) -> String? {
        let plist = url.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        return info["CFBundleShortVersionString"] as? String
    }

    /// The host holding a helper at `<host>/Contents/Helpers/<Helper>.app`.
    public static func hostBundleURL(ofHelperAt helperBundleURL: URL) -> URL {
        helperBundleURL.standardizedFileURL
            .deletingLastPathComponent()   // Helpers
            .deletingLastPathComponent()   // Contents
            .deletingLastPathComponent()   // <Host>.app
    }
}
