import AppKit
import AgenticDeveloperHubSDKAgents
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS

/// A table of tool groups against permission sets (recipe
/// `agent-permissions-table`): a heading row (`What it may do`, then one title
/// per set), then one row per group with its title, its tool names in
/// secondary text, and one popup per set offering Allow, Ask, Never and
/// `Use default (…)`. A group whose tools differ reads `Mixed`.
///
/// It makes no request. The host passes what the daemon reports to
/// ``update(tools:permissions:)``, receives each choice through ``onChange``
/// with every tool of the group (nil for "Use default"), writes it and calls
/// `update` again, which redraws from what it is given alone.
@MainActor
public final class AgentPermissionsTableView: NSView {

    /// One column: a permission set's id (an agent id or `external`) and its title.
    public struct PermissionSet: Sendable, Equatable {
        public var id: String
        public var title: String

        public init(id: String, title: String) {
            self.id = id
            self.title = title
        }
    }

    /// The popup items' tags: a permission's index in ``choices``, or one of these.
    enum Tag {
        static let mixed = -1
        static let useDefault = 100
    }

    static let choices: [ToolPermission] = [.auto, .ask, .never]
    static let setColumnWidth: CGFloat = 120
    static let disabledAlpha: CGFloat = 0.38

    public let sets: [PermissionSet]
    public let groups: [AgentPermissionGroup]
    public let otherTitle: String
    /// Receives each choice: the set id, every tool of the group, and the
    /// permission (nil for "Use default").
    public var onChange: (@MainActor (String, [String], ToolPermission?) -> Void)?

    /// False disables every popup and dims the rows without hiding them.
    public var isEnabled = true { didSet { applyEnabled() } }

    /// The groups shown, as last resolved by ``update(tools:permissions:)``.
    public private(set) var resolvedGroups: [AgentPermissionGroup] = []

    private let stack = NSStackView()
    private var headingLabels: [NSTextField] = []
    private var rows: [NSView] = []
    private var titleLabels: [NSTextField] = []
    private var toolLabels: [NSTextField] = []
    private var popUps: [NSPopUpButton] = []
    /// Each popup's set id and group, by the popup's identity.
    private var cellTargets: [ObjectIdentifier: (setId: String, tools: [String])] = [:]
    private var palette: SemanticPalette?

    public init(
        sets: [PermissionSet], groups: [AgentPermissionGroup], otherTitle: String = AgentPermissionStrings.other
    ) {
        self.sets = sets
        self.groups = groups
        self.otherTitle = otherTitle
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityRole(.table)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        update(tools: [], permissions: [:])
        observeTheme { view, palette in view.applyTheme(palette) }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Public surface

    /// Redraws from `tools` (what `GET agent/tools` reports) and each set's
    /// permissions alone, replacing any unconfirmed choice. A set missing from
    /// `permissions`, or a tool missing from a set's list, counts as its default.
    public func update(tools: [AgentToolInfo], permissions: [String: [ToolPermissionInfo]]) {
        resolvedGroups = AgentPermissionGroup.resolve(groups, reported: tools.map(\.name), otherTitle: otherTitle)
        var defaults: [String: ToolPermission] = [:]
        for tool in tools where defaults[tool.name] == nil { defaults[tool.name] = tool.defaultPermission }
        rebuild(defaults: defaults, permissions: permissions)
    }

    // MARK: - Test hooks

    /// The heading titles, in order.
    var headingTitles: [String] { headingLabels.map(\.stringValue) }

    /// The popup for `setId` in the group titled `groupTitle`.
    func popUp(set setId: String, group groupTitle: String) -> NSPopUpButton? {
        popUps.first { $0.identifier?.rawValue == Self.identifier(set: setId, group: groupTitle) }
    }

    /// The rows below the heading, in order.
    var groupRows: [NSView] { rows }

    // MARK: - Building

    static func identifier(set setId: String, group groupTitle: String) -> String {
        "agent-permissions.\(setId).\(groupTitle)"
    }

    private func rebuild(defaults: [String: ToolPermission], permissions: [String: [ToolPermissionInfo]]) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        rows = []
        titleLabels = []
        toolLabels = []
        popUps = []
        cellTargets = [:]
        stack.addArrangedSubview(makeHeading())
        for group in resolvedGroups {
            stack.addArrangedSubview(makeSeparator())
            let row = makeRow(group, defaults: defaults, permissions: permissions)
            rows.append(row)
            stack.addArrangedSubview(row)
        }
        for view in stack.arrangedSubviews {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        if let palette { applyTheme(palette) }
        applyEnabled()
    }

    private func makeHeading() -> NSView {
        let first = NSTextField(labelWithString: AgentPermissionStrings.heading)
        headingLabels = [first] + sets.map { NSTextField(labelWithString: $0.title) }
        let row = rowStack(leading: first, cells: Array(headingLabels.dropFirst()))
        row.edgeInsets = NSEdgeInsets(top: 0, left: 14, bottom: 4, right: 14)
        return row
    }

    private func makeRow(
        _ group: AgentPermissionGroup, defaults: [String: ToolPermission], permissions: [String: [ToolPermissionInfo]]
    ) -> NSView {
        let title = NSTextField(labelWithString: group.title)
        let names = group.tools.joined(separator: ", ")
        let toolNames = NSTextField(wrappingLabelWithString: names)
        toolNames.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabels.append(title)
        toolLabels.append(toolNames)
        let text = NSStackView(views: [title, toolNames])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 2
        text.setContentHuggingPriority(.defaultLow, for: .horizontal)
        // The tool names fill the column, so their width comes from the row and
        // never from their own wrapped text: `layout()` feeds that width back as
        // `preferredMaxLayoutWidth`, and a label sized by its own text would
        // shrink on every pass until AppKit gave up on the window.
        toolNames.widthAnchor.constraint(equalTo: text.widthAnchor).isActive = true
        let cells = sets.map { set in
            makePopUp(
                group: group, set: set, cell: group.cell(toolDefaults: defaults, permissions: permissions[set.id]))
        }
        let row = rowStack(leading: text, cells: cells)
        row.edgeInsets = NSEdgeInsets(top: 9, left: 14, bottom: 9, right: 14)
        row.setAccessibilityElement(true)
        row.setAccessibilityRole(.row)
        row.setAccessibilityLabel("\(group.title), \(names)")
        return row
    }

    private func rowStack(leading: NSView, cells: [NSView]) -> NSStackView {
        for cell in cells {
            cell.widthAnchor.constraint(equalToConstant: Self.setColumnWidth).isActive = true
        }
        let row = NSStackView(views: [leading] + cells)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    private func makeSeparator() -> NSView {
        let line = NSBox()
        line.boxType = .separator
        return line
    }

    private func makePopUp(
        group: AgentPermissionGroup, set: PermissionSet, cell: AgentPermissionCell
    ) -> NSPopUpButton {
        let popUp = NSPopUpButton(frame: .zero, pullsDown: false)
        popUp.isBordered = false
        popUp.autoenablesItems = false
        let menu = NSMenu()
        if cell.isMixed {
            let mixed = NSMenuItem(title: AgentPermissionStrings.mixed, action: nil, keyEquivalent: "")
            mixed.tag = Tag.mixed
            mixed.isEnabled = false
            menu.addItem(mixed)
        }
        for (index, permission) in Self.choices.enumerated() {
            let item = NSMenuItem(title: AgentPermissionStrings.title(for: permission), action: nil, keyEquivalent: "")
            item.tag = index
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let useDefault = NSMenuItem(title: cell.defaultItemTitle, action: nil, keyEquivalent: "")
        useDefault.tag = Tag.useDefault
        menu.addItem(useDefault)
        popUp.menu = menu
        if let permission = cell.permission, let index = Self.choices.firstIndex(of: permission) {
            popUp.selectItem(withTag: index)
        } else {
            popUp.selectItem(withTag: Tag.mixed)
        }
        popUp.target = self
        popUp.action = #selector(choose(_:))
        popUp.identifier = NSUserInterfaceItemIdentifier(Self.identifier(set: set.id, group: group.title))
        popUp.setAccessibilityLabel("\(group.title), \(set.title)")
        cellTargets[ObjectIdentifier(popUp)] = (set.id, group.tools)
        popUps.append(popUp)
        return popUp
    }

    // MARK: - Choosing

    @objc private func choose(_ sender: NSPopUpButton) {
        guard let target = cellTargets[ObjectIdentifier(sender)], let item = sender.selectedItem else { return }
        let permission: ToolPermission?
        switch item.tag {
        case Tag.useDefault: permission = nil
        case Self.choices.indices: permission = Self.choices[item.tag]
        default: return
        }
        onChange?(target.setId, target.tools, permission)
    }

    // MARK: - Appearance

    private func applyEnabled() {
        for popUp in popUps { popUp.isEnabled = isEnabled }
        for row in rows { row.alphaValue = isEnabled ? 1 : Self.disabledAlpha }
    }

    private func applyTheme(_ palette: SemanticPalette) {
        self.palette = palette
        let body = palette.font(.body)
        let caption = palette.font(.caption)
        for label in headingLabels {
            label.font = caption
            label.textColor = palette.secondaryTextColor
        }
        for label in titleLabels {
            label.font = NSFont.systemFont(ofSize: body.pointSize, weight: .medium)
            label.textColor = palette.primaryTextColor
        }
        for label in toolLabels {
            label.font = caption
            label.textColor = palette.secondaryTextColor
        }
        for popUp in popUps {
            popUp.font = body
            if let mixed = popUp.menu?.item(withTag: Tag.mixed) {
                mixed.attributedTitle = NSAttributedString(
                    string: mixed.title, attributes: [.font: body, .foregroundColor: palette.secondaryTextColor])
            }
        }
    }

    /// The table width the tool names' wrapping widths were last applied for.
    private var wrapWidthsAppliedFor: CGFloat = -1

    /// Wrapping widths are applied after the layout pass, never inside it: a
    /// label whose wrapped height moves its row can move its own width (a
    /// scroller appears, a stack redistributes), and invalidating its size inside
    /// `layout()` then loops until AppKit raises "more Update Constraints in
    /// Window passes than views". Applying them on the next turn, and only when
    /// the table's own width changed, lets each pass finish.
    public override func layout() {
        super.layout()
        let width = bounds.width.rounded()
        guard width > 0, width != wrapWidthsAppliedFor else { return }
        wrapWidthsAppliedFor = width
        DispatchQueue.main.async { [weak self] in self?.applyWrapWidths() }
    }

    private func applyWrapWidths() {
        for label in toolLabels {
            let width = label.frame.width.rounded(.down)
            guard width > 0, abs(label.preferredMaxLayoutWidth - width) >= 1 else { continue }
            label.preferredMaxLayoutWidth = width
        }
    }
}
