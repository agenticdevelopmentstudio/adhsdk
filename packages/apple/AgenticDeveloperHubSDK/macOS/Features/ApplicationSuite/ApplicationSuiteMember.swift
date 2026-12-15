import Foundation

/// One app of an application suite, or its daemon: the name it is known by
/// and the bundle id it is built with.
///
/// The name is the app's display name (`ADEmail`), which also names its folder
/// and database in the suite's data area (`ApplicationSuiteDataArea`). The
/// bundle id is the one the target's project settings give it;
/// `ApplicationSuiteDefinition.validate()` checks it against the suite's
/// scheme.
public struct ApplicationSuiteMember: Sendable, Hashable {

    /// The member's name, as the suite's menus and folders show it.
    public let name: String

    /// The bundle id the member is built with.
    public let bundleIdentifier: String

    public init(name: String, bundleIdentifier: String) {
        self.name = name
        self.bundleIdentifier = bundleIdentifier
    }
}

extension ApplicationSuiteMember {

    /// The member's name as an identifier segment: lower-cased, each run of
    /// characters other than letters and digits a hyphen, with no split at a
    /// change of case (`SampleHelper` is `samplehelper`, `ADCode` is
    /// `adcode`, `Agentic Developer Kitchen` is `agentic-developer-kitchen`),
    /// so it reads as the member's bundle id ends. The Applications menu's
    /// items are `menu.applications.<slug>`.
    public var slug: String { Self.slug(name) }

    /// The slug rule, for a name.
    public static func slug(_ name: String) -> String {
        name.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
    }
}
