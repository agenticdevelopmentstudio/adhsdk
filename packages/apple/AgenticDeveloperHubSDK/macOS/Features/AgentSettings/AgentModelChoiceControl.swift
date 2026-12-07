import AppKit
import AgenticDeveloperHubSDKAgents
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS

/// One item of ``AgentModelChoiceControl``'s popup, also usable on its own
/// (the chat window's "Choose Model…" popover lists the same items).
public enum AgentModelChoice: Sendable, Equatable {
    /// "Same as Model role": the arrival selector left nil.
    case sameAsModelRole
    /// A role, titled with its display name and resolved entry name:
    /// "Default (Claude Opus 5.5)", or "Default (none)".
    case role(id: String, title: String)
    case separator
    /// An enabled registry entry, by name.
    case entry(id: UUID, title: String)
    /// The current selector names an entry that is disabled or gone: shown,
    /// selected and disabled, so the popup never claims another value.
    case unavailable(title: String)

    /// What choosing the item stores; nil for "Same as Model role", the
    /// separator and an unavailable item.
    public var selector: ModelSelector? {
        switch self {
        case .role(let id, _): return .role(id)
        case .entry(let id, _): return .config(id: id, model: nil)
        case .sameAsModelRole, .separator, .unavailable: return nil
        }
    }

    public var title: String {
        switch self {
        case .sameAsModelRole: return AgentModelChoiceStrings.sameAsModelRole
        case .role(_, let title), .entry(_, let title), .unavailable(let title): return title
        case .separator: return ""
        }
    }

    /// The popup's items, in order: "Same as Model role" (when asked for),
    /// each catalog role with its resolved name, a role outside the catalog
    /// that `selection` names, a separator, then each enabled entry by name.
    /// A `.config` selection naming no enabled entry adds an unavailable item.
    ///
    /// A role resolves as the registry does: the first enabled entry, in
    /// `entries` order, that holds it.
    public static func items(
        entries: [ModelEntry], selection: ModelSelector?, includesSameAsModelRole: Bool
    ) -> [AgentModelChoice] {
        var items: [AgentModelChoice] = includesSameAsModelRole ? [.sameAsModelRole] : []
        var roleIds = ModelRole.catalog.map(\.id)
        if case .role(let id) = selection, !roleIds.contains(id) { roleIds.append(id) }
        for id in roleIds {
            let resolved = entries.first { $0.enabled && $0.roles.contains(id) }?.configuration.name
            items.append(.role(id: id, title: AgentModelChoiceStrings.roleTitle(
                ModelRole.displayName(for: id), resolved: resolved)))
        }
        let enabled = entries.filter(\.enabled)
        if !enabled.isEmpty {
            items.append(.separator)
            items += enabled.map { .entry(id: $0.id, title: $0.configuration.name) }
        }
        if case .config(let id, _) = selection, !enabled.contains(where: { $0.id == id }) {
            let disabled = entries.first { $0.id == id }?.configuration.name
            items.append(.unavailable(title: AgentModelChoiceStrings.unavailable(disabled)))
        }
        return items
    }

    /// The index in `items` that shows `selection`, matching a `.config`
    /// selector by entry id whatever its model override.
    public static func index(of selection: ModelSelector?, in items: [AgentModelChoice]) -> Int? {
        items.firstIndex { item in
            switch (item, selection) {
            case (.sameAsModelRole, nil): return true
            case (.role(let id, _), .role(let selected)?): return id == selected
            case (.entry(let id, _), .config(let selected, _)?): return id == selected
            case (.unavailable, .config?): return true
            default: return false
            }
        }
    }
}

/// The agent's "which model?" popup: the catalog roles with their resolved
/// names, a separator, the enabled registry entries, and optionally a first
/// "Same as Model role" item (the arrival model).
///
/// It makes no request: the host passes the registry entries and the current
/// selector to ``update(entries:selection:)`` and receives each choice through
/// `onChange`, then saves and reloads.
@MainActor
public final class AgentModelChoiceControl: NSView {

    public let includesSameAsModelRole: Bool
    private let onChange: @MainActor (ModelSelector?) -> Void
    let popUpButton = NSPopUpButton(frame: .zero, pullsDown: false)
    public private(set) var items: [AgentModelChoice] = []
    public private(set) var selection: ModelSelector?

    /// - Parameters:
    ///   - includesSameAsModelRole: adds the first item "Same as Model role", which reports nil.
    ///   - onChange: called with the selector of every item chosen.
    public init(
        includesSameAsModelRole: Bool = false, onChange: @escaping @MainActor (ModelSelector?) -> Void
    ) {
        self.includesSameAsModelRole = includesSameAsModelRole
        self.onChange = onChange
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        popUpButton.translatesAutoresizingMaskIntoConstraints = false
        popUpButton.autoenablesItems = false
        popUpButton.target = self
        popUpButton.action = #selector(choose(_:))
        addSubview(popUpButton)
        NSLayoutConstraint.activate([
            popUpButton.leadingAnchor.constraint(equalTo: leadingAnchor),
            popUpButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            popUpButton.topAnchor.constraint(equalTo: topAnchor),
            popUpButton.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        popUpButton.observeTheme { button, palette in button.font = palette.font(.body) }
        update(entries: [], selection: nil)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Whether the popup can be used.
    public var isEnabled: Bool {
        get { popUpButton.isEnabled }
        set { popUpButton.isEnabled = newValue }
    }

    /// Rebuilds the items from `entries` and selects `selection`.
    public func update(entries: [ModelEntry], selection: ModelSelector?) {
        self.selection = selection
        items = AgentModelChoice.items(
            entries: entries, selection: selection, includesSameAsModelRole: includesSameAsModelRole)
        let menu = NSMenu()
        for item in items {
            if item == .separator {
                menu.addItem(.separator())
                continue
            }
            let menuItem = NSMenuItem(title: item.title, action: nil, keyEquivalent: "")
            if case .unavailable = item { menuItem.isEnabled = false }
            menu.addItem(menuItem)
        }
        popUpButton.menu = menu
        if let index = AgentModelChoice.index(of: selection, in: items) {
            popUpButton.selectItem(at: index)
        } else {
            popUpButton.select(nil)
        }
    }

    @objc private func choose(_ sender: NSPopUpButton) {
        let index = sender.indexOfSelectedItem
        guard items.indices.contains(index) else { return }
        let item = items[index]
        switch item {
        case .separator, .unavailable:
            return
        case .sameAsModelRole, .role, .entry:
            selection = item.selector
            onChange(item.selector)
        }
    }
}

/// ``AgentModelChoiceControl``'s strings.
public enum AgentModelChoiceStrings {

    private final class BundleToken {}

    private static var bundle: Bundle { Bundle(for: BundleToken.self) }

    public static var sameAsModelRole: String {
        NSLocalizedString(
            "agent.model.same-as-role", bundle: bundle, value: "Same as Model role",
            comment: "Arrival model item that uses the agent's own model")
    }

    /// What a role no enabled entry holds resolves to: `none`.
    public static var none: String {
        NSLocalizedString("agent.model.none", bundle: bundle, value: "none", comment: "A role no enabled entry holds")
    }

    /// `<Role> (<entry name>)`, or `<Role> (none)` when nothing holds the role.
    public static func roleTitle(_ role: String, resolved: String?) -> String {
        let format = NSLocalizedString(
            "agent.model.role", bundle: bundle, value: "%1$@ (%2$@)",
            comment: "A role item: the role's name, then the entry it resolves to")
        return String(format: format, role, resolved ?? Self.none)
    }

    /// `<name> (disabled)` for a disabled entry, `Removed model` for one that is gone.
    public static func unavailable(_ disabledName: String?) -> String {
        guard let disabledName else {
            return NSLocalizedString(
                "agent.model.removed", bundle: bundle, value: "Removed model",
                comment: "The agent's model entry no longer exists")
        }
        let format = NSLocalizedString(
            "agent.model.disabled", bundle: bundle, value: "%@ (disabled)",
            comment: "The agent's model entry is disabled")
        return String(format: format, disabledName)
    }
}
