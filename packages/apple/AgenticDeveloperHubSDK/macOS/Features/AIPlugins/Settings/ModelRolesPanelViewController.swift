import AppKit
import Combine
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS

/// The "⇆ Roles" row of the registry panel's list, and the page it shows.
///
/// ```
/// Roles
/// Agents ask for a role, not a model. Changing a role here changes it for every app on this Mac.
/// ┌──────────────────────────────────────────────┐
/// │ Default                        [Claude Opus ⌄]│
/// │ Chat and most agent work.                     │
/// │ Rooster's notifications agent uses this one.  │
/// │ Embedding                             [None ⌄]│
/// │ Not assigned. Nothing uses it yet.            │
/// └──────────────────────────────────────────────┘
/// ```
///
/// With no entries in the registry it shows the empty state instead — "No
/// models yet", the host's message and "Add Model…" — because the list's
/// detail can only show one of its own panels, and this is the one that is
/// always there.
@MainActor
final class ModelRolesPanelViewController: ComposableSettings.SettingsPanelViewController {

    private let model: ModelRegistryPanelModel
    private let onAddModel: () -> Void
    private let onAppear: () -> Void
    private var entriesObserver: AnyCancellable?

    private let stack = NSStackView()
    /// How wide the empty state's body runs before it wraps.
    static let emptyMessageWidth: CGFloat = 360
    /// The rows the page was last built from; the same rows are not rebuilt,
    /// so a registry change never closes a popup under the pointer.
    private var shownRows: [ModelRoleRow]?
    private var shownEmpty: Bool?

    /// Each role's popup, by role id, while the page shows roles.
    private(set) var popups: [String: ComposableSettings.PopupMenuChoiceView<String>] = [:]
    /// The empty state's "Add Model…" button, while it shows.
    private(set) var addModelButton: NSButton?

    /// The popup item standing for no entry.
    static let noneValue = ""

    /// - Parameters:
    ///   - onAddModel: the empty state's "Add Model…": the same flow as the + button.
    ///   - onAppear: called each time the page is shown.
    init(model: ModelRegistryPanelModel, onAddModel: @escaping () -> Void, onAppear: @escaping () -> Void) {
        self.model = model
        self.onAddModel = onAddModel
        self.onAppear = onAppear
        super.init(with: ComposableSettings.SettingsPanelDescriptor(
            title: ModelRegistryPanelText.rolesTitle,
            subtitle: model.rolesSubtitle,
            icon: NSImage(systemSymbolName: "arrow.left.arrow.right", accessibilityDescription: "Roles")
        ))
        entriesObserver = model.$entries
            .map { ModelRegistryPanelText.rolesSubtitle($0) }
            .removeDuplicates()
            .sink { [weak self] text in
                guard let self else { return }
                if self.descriptor.subtitle != text { self.descriptor.subtitle = text }
                // `$entries` publishes in willSet; build from the new value after it lands.
                DispatchQueue.main.async { [weak self] in self?.rebuild() }
            }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var searchKeywords: [String] {
        ["roles", "default", "fast", "local", "embedding", "model"]
    }

    override func loadView() {
        let inset = ComposableSettings.SettingsLayout.default[.panelInset]
        let root = NSView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = ComposableSettings.SettingsLayout.default[.groupSpacing]
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: inset),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: inset),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -inset),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -inset)
        ])
        view = root
        rebuild()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        onAppear()
    }

    /// Whether the page shows the empty state.
    var showsEmptyState: Bool { shownEmpty == true }

    /// Builds the page from the model: the empty state, or the heading and
    /// one row per role.
    func rebuild() {
        guard isViewLoaded else { return }
        let isEmpty = model.entries.isEmpty
        let rows = isEmpty ? nil : model.roleRows
        guard isEmpty != shownEmpty || rows != shownRows else { return }
        shownEmpty = isEmpty
        shownRows = rows
        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        popups = [:]
        addModelButton = nil
        if let rows {
            buildRoles(rows)
        } else {
            buildEmptyState()
        }
    }

    private func buildRoles(_ rows: [ModelRoleRow]) {
        let heading = ComposableSettings.PanelHeadingView(
            title: ModelRegistryPanelText.rolesTitle, caption: ModelRegistryPanelText.rolesHeading)
        stack.addArrangedSubview(heading)
        heading.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        let group = ComposableSettings.GroupView(withHeaderView: NSView())
        for row in rows {
            let roleID = row.id
            let choices = row.choices.map {
                ComposableSettings.ChoiceViewModel<String>.Choice(label: $0.name, value: $0.id.uuidString)
            } + [.init(label: ModelRegistryPanelText.noRoles, value: Self.noneValue)]
            // Read live, never captured: a refused choice changes no row, so
            // nothing rebuilds, and the popup re-reads this after each write.
            let choiceModel = ComposableSettings.ChoiceViewModel<String>(
                title: row.name,
                choices: choices,
                get: { [weak self] in
                    let live = self?.model.roleRows.first { $0.id == roleID }?.selected ?? row.selected
                    return live?.uuidString ?? Self.noneValue
                },
                set: { [weak self] value in
                    self?.model.assign(role: roleID, to: UUID(uuidString: value))
                })
            let popup = ComposableSettings.PopupMenuChoiceView(viewModel: choiceModel)
            popup.popUpButton.setAccessibilityIdentifier("providers.roles.\(roleID)")
            popups[roleID] = popup
            group.addSettingSubview(popup)
            group.addSettingSubview(ComposableSettings.ExplanationView(withText: row.explanation), style: .continuation)
        }
        stack.addArrangedSubview(group)
    }

    private func buildEmptyState() {
        let icon = ThemedLabel(string: "▣", role: .secondaryText, textRole: .title)
        let title = ThemedLabel(string: ModelRegistryPanelText.emptyTitle, role: .primaryText, textRole: .heading)
        // A plain ThemedLabel is a single-line cell. Given a word-wrapping
        // break mode it measured its wrapped height, but it drew only the first
        // line, cut off mid-word. `wrapping` turns single-line mode off, so
        // every line it is measured for is drawn.
        let message = ThemedLabel.wrapping(
            model.emptyMessage, width: Self.emptyMessageWidth, role: .secondaryText, textRole: .body)
        message.alignment = .center
        let button = NSButton(title: ModelRegistryPanelText.addModel, target: self, action: #selector(addModel(_:)))
        button.bezelStyle = .push
        button.keyEquivalent = "\r"
        button.setAccessibilityIdentifier("providers.empty.add-model")
        addModelButton = button

        let column = NSStackView(views: [icon, title, message, button])
        column.orientation = .vertical
        column.alignment = .centerX
        column.spacing = ComposableSettings.SettingsLayout.default[.rowSpacing]
        column.setCustomSpacing(ComposableSettings.SettingsLayout.default[.groupSpacing], after: message)
        column.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(column)
        column.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    @objc private func addModel(_ sender: Any?) {
        onAddModel()
    }
}
