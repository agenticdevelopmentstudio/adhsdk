import AppKit

/// A host's declaration of the global menu bar menu: the status item with
/// the Applications items, the host's own items, Settings and Quit, and the
/// menu bar icons its General settings offer. A host that passes none has
/// no status item and no Dock and Menu Bar group.
@MainActor
public struct ApplicationSuiteGlobalMenu {

    /// The icons the chooser offers, in order; the first is the default.
    /// Never empty.
    public let icons: [ApplicationSuiteMenuBarIcon]

    /// The host's own items, placed after Quit All Applications (Check for
    /// Updates…, for a host with updates). Built each time the menu is.
    public let hostItems: () -> [NSMenuItem]

    /// - Parameters:
    ///   - icons: at least one; a host declaring none fails here.
    ///   - hostItems: the host's own status menu items.
    public init(icons: [ApplicationSuiteMenuBarIcon], hostItems: @escaping () -> [NSMenuItem] = { [] }) {
        precondition(!icons.isEmpty, "a global menu declares at least one menu bar icon")
        self.icons = icons
        self.hostItems = hostItems
    }

    /// The declared icon with this id, or the first one when none has it.
    public func icon(withID id: String?) -> ApplicationSuiteMenuBarIcon {
        icons.first { $0.id == id } ?? icons[0]
    }
}
