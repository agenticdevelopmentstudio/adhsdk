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
