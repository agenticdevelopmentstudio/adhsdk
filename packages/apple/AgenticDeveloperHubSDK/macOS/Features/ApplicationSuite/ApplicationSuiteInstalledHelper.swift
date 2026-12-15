import AppKit

/// A helper of a suite whose bundle is in the host's `Contents/Helpers/`:
/// its member entry, the URL of that embedded copy, and the name and icon
/// the host's menus show for it.
public struct ApplicationSuiteInstalledHelper: Hashable, Sendable {

    /// The helper's entry in the suite definition.
    public let member: ApplicationSuiteMember

    /// `<host bundle>/Contents/Helpers/<Name>.app`.
    public let url: URL

    /// The bundle's `CFBundleDisplayName`, else its `CFBundleName`, else the
    /// member's name.
    public let displayName: String

    public init(member: ApplicationSuiteMember, url: URL, displayName: String) {
        self.member = member
        self.url = url
        self.displayName = displayName
    }

    /// The helper's app icon, as the Finder shows it for its bundle.
    @MainActor
    public var icon: NSImage {
        NSWorkspace.shared.icon(forFile: url.path)
    }

    /// The icon at menu size (16 by 16 points).
    @MainActor
    public var menuIcon: NSImage {
        let image = icon.copy() as? NSImage ?? icon
        image.size = NSSize(width: 16, height: 16)
        return image
    }

    /// The name shown for the bundle at `url`.
    public static func displayName(ofBundleAt url: URL, fallback: String) -> String {
        guard let info = Bundle(url: url)?.infoDictionary else { return fallback }
        for key in ["CFBundleDisplayName", "CFBundleName"] {
            if let name = info[key] as? String, !name.isEmpty { return name }
        }
        return fallback
    }
}
