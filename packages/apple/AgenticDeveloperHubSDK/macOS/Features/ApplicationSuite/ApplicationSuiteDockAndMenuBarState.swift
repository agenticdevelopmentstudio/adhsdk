import Foundation

/// The Dock switch and the menu bar switch of a host with the global menu,
/// and the rule between them: at least one stays on.
///
/// Turning one off while the other is off turns the other on, silently;
/// turning one off while the other is on, or turning one on, leaves the
/// other as it is. A state read from storage with both off is read as the
/// menu bar on, so a hand-edited file cannot leave the host unreachable.
public struct ApplicationSuiteDockAndMenuBarState: Equatable, Hashable, Sendable {

    /// Whether the host has a Dock icon and a Cmd-Tab entry.
    public let showsInDock: Bool

    /// Whether the host shows its status item.
    public let showsInMenuBar: Bool

    /// Both on: the state with nothing stored.
    public static let `default` = ApplicationSuiteDockAndMenuBarState(showsInDock: true, showsInMenuBar: true)

    /// A state that keeps the rule: both off becomes the menu bar on.
    public init(showsInDock: Bool, showsInMenuBar: Bool) {
        self.showsInDock = showsInDock
        self.showsInMenuBar = showsInMenuBar || !showsInDock
    }

    /// The state after the Dock switch is set to `isOn`: turning it off
    /// leaves the menu bar on (turning it on if it was off).
    public func settingDock(_ isOn: Bool) -> ApplicationSuiteDockAndMenuBarState {
        ApplicationSuiteDockAndMenuBarState(showsInDock: isOn, showsInMenuBar: isOn ? showsInMenuBar : true)
    }

    /// The state after the menu bar switch is set to `isOn`: turning it off
    /// leaves the Dock on (turning it on if it was off).
    public func settingMenuBar(_ isOn: Bool) -> ApplicationSuiteDockAndMenuBarState {
        ApplicationSuiteDockAndMenuBarState(showsInDock: isOn ? showsInDock : true, showsInMenuBar: isOn)
    }
}
