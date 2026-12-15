import Foundation

/// Where a host keeps its Dock switch, its menu bar switch and its chosen
/// menu bar icon. `UserSettingsHostPresentationStore` keeps them in the
/// host's own (per-app) settings; tests pass an in-memory one.
@MainActor
public protocol ApplicationSuiteHostPresentationStore: AnyObject {

    /// The stored Dock switch; nil when nothing is stored.
    var showsInDock: Bool? { get set }

    /// The stored menu bar switch; nil when nothing is stored.
    var showsInMenuBar: Bool? { get set }

    /// The stored icon id; nil when nothing is stored.
    var menuBarIconID: String? { get set }
}
