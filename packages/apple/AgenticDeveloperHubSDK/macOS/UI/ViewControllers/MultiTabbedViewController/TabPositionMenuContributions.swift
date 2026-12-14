import AppKit
import AgenticDeveloperHubSDKCore

/// View ▸ Tab Position ▸ Top, Left, Right, Bottom: one checked item per edge
/// over the app-wide tab positions (`UserSettings.tabsPositions`). Choosing
/// an item turns its edge on or off; turning off the last enabled edge is
/// refused with a beep, and the item stays checked (`edges-never-empty`).
@MainActor
public enum TabPositionMenu {

    /// The submenu the items share.
    public static let submenuTitle = "Tab Position"

    /// The four items, in `TabPositions.primaryOrder`, reading and writing
    /// `UserSettings.tabsPositions` in `settings`.
    public static func contributions(settings: UserSettings = .shared) -> [MenuContribution] {
        TabPositions.primaryOrder.enumerated().map { index, edge in
            MenuContribution(
                slot: .view,
                title: edge.displayName,
                order: index,
                isChecked: { settings.get(UserSettings.tabsPositions).edges.contains(edge) },
                identifier: edge.rawValue,
                submenu: submenuTitle,
                action: { toggle(edge, in: settings) }
            )
        }
    }

    /// Flips `edge` in the setting, or beeps when that would leave no edge.
    private static func toggle(_ edge: Edge, in settings: UserSettings) {
        let current = settings.get(UserSettings.tabsPositions)
        guard let next = current.setting(edge, enabled: !current.edges.contains(edge)) else {
            RefusalFeedback.refuse()
            return
        }
        settings.set(next, for: UserSettings.tabsPositions)
    }
}

/// Puts `TabPositionMenu`'s items in the host's View menu.
@MainActor
public final class TabPositionMenuFeature: AppFeature {

    private let settings: UserSettings

    public init(settings: UserSettings = .shared) {
        self.settings = settings
        super.init()
        menuContributions = TabPositionMenu.contributions(settings: settings)
        scriptingKeys = [Self.scriptingKey]
    }

    /// The application property `tab positions`: the edges, as names, in
    /// top, left, right, bottom order.
    public static let scriptingKey = "scriptingTabPositions"

    public override func value(forScriptingKey key: String) -> Any? {
        guard key == Self.scriptingKey else { return nil }
        return settings.get(UserSettings.tabsPositions).orderedEdges.map(\.rawValue)
    }

    public override func setValue(_ value: Any?, forScriptingKey key: String) {
        guard key == Self.scriptingKey else { return }
        do {
            settings.set(try Self.positions(from: value), for: UserSettings.tabsPositions)
        } catch let error as ScriptingError {
            error.report(to: NSScriptCommand.current())
        } catch {
            // Any other error still reaches the script, so a refused write
            // never reads as a success.
            ScriptingError.failed(class: "tab positions", operation: "changed",
                                  reason: error.localizedDescription)
                .report(to: NSScriptCommand.current())
        }
    }

    /// The edges a script named: a list of edge names, or one name. An empty
    /// list or an unknown name is refused, as the menu refuses the last edge.
    static func positions(from value: Any?) throws -> TabPositions {
        let decoded = ScriptDescriptorValue.decode(value)
        let names: [Any] = (decoded as? [Any]) ?? (decoded.map { [$0] } ?? [])
        let allowed = TabPositions.primaryOrder.map(\.rawValue).joined(separator: ", ")
        var edges = Set<Edge>()
        for name in names {
            guard let text = name as? String,
                  let edge = Edge(rawValue: text.trimmingCharacters(in: .whitespaces).lowercased()) else {
                throw ScriptingError.failed(class: "application", operation: "set the tab positions",
                                            reason: "Each edge is one of: \(allowed).")
            }
            edges.insert(edge)
        }
        guard !edges.isEmpty else {
            throw ScriptingError.failed(class: "application", operation: "set the tab positions",
                                        reason: "Tabs need at least one edge.")
        }
        return TabPositions(edges)
    }
}
