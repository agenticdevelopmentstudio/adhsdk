import AppKit
import Combine
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS

/// What a configuration's editor adds when the panel is the model registry's:
/// the shared/used-by caption over the Name row, the Thinking group, and the
/// Connection group with its Status line, Test button and read-only Roles row.
///
/// ```
/// Shared with every Agentic Developer app on this Mac · used by: Rooster
/// [ Name / fields / Default Model ]
/// Thinking
/// [ Extended thinking            (switch) ]
/// [ Thinking budget        [8000] tokens  ]
/// Connection
/// [ Status  ✓ reachable · 412 ms   [Test] ]
/// [ Roles                         Default ]
/// ```
@MainActor
final class ModelRegistryEditorSections: NSObject {

    let entryID: UUID
    private let model: ModelRegistryPanelModel
    private let onSelectRoles: () -> Void

    let caption: ThemedLabel
    let thinkingGroup = ComposableSettings.GroupView(withTitle: "Thinking")
    let connectionGroup = ComposableSettings.GroupView(withTitle: "Connection")
    private(set) var thinkingSwitch: ComposableSettings.CheckboxView!
    private(set) var budgetRow: ThinkingBudgetRowView!
    let statusLabel = ComposableSettings.makeValueLabel()
    let testButton = NSButton(title: "Test", target: nil, action: nil)
    let rolesRow = ComposableSettings.ValueRowView(title: "Roles")

    private var thinkingModel: ComposableSettings.ViewModel<Bool>!
    private var modelObserver: AnyCancellable?

    init(entryID: UUID, model: ModelRegistryPanelModel, onSelectRoles: @escaping () -> Void) {
        self.entryID = entryID
        self.model = model
        self.onSelectRoles = onSelectRoles
        self.caption = ThemedLabel(string: "", role: .secondaryText, textRole: .caption)
        super.init()
        buildThinking()
        buildConnection()
        caption.lineBreakMode = .byWordWrapping
        caption.setAccessibilityIdentifier("providers.editor.caption")
        refresh()
        // objectWillChange fires before the change lands; the main queue is after it.
        modelObserver = model.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
    }

    /// The groups that follow the connection card, in order.
    var groups: [NSView] { [thinkingGroup, connectionGroup] }

    // MARK: - Rows

    private func buildThinking() {
        let id = entryID
        let thinkingModel = ComposableSettings.ViewModel<Bool>(
            title: "Extended thinking",
            get: { [weak model] in model?.thinkingBudget(for: id) != nil },
            set: { [weak model] in _ = model?.setThinking($0, for: id) })
        self.thinkingModel = thinkingModel
        thinkingSwitch = ComposableSettings.CheckboxView(with: thinkingModel)
        thinkingGroup.addSettingSubview(thinkingSwitch)

        budgetRow = ThinkingBudgetRowView(
            read: { [weak model] in model?.thinkingBudget(for: id) },
            write: { [weak model] in model?.setBudget($0, for: id) ?? false })
        thinkingGroup.addSettingSubview(budgetRow)
        thinkingGroup.addSettingSubview(
            ComposableSettings.ExplanationView(withText: "Most tokens the model may spend thinking on one turn."),
            style: .continuation)
    }

    private func buildConnection() {
        testButton.target = self
        testButton.action = #selector(testPressed(_:))
        testButton.bezelStyle = .push
        testButton.setAccessibilityIdentifier("providers.editor.test")
        statusLabel.isSelectable = true
        statusLabel.setAccessibilityIdentifier("providers.editor.status")
        let statusRow = NSView.makeSettingsRow([
            ComposableSettings.makeRowLabel("Status"), statusLabel, testButton
        ])
        connectionGroup.addSettingSubview(statusRow)

        rolesRow.setAccessibilityIdentifier("providers.editor.roles")
        rolesRow.toolTip = "Change roles on the Roles page"
        rolesRow.addGestureRecognizer(
            NSClickGestureRecognizer(target: self, action: #selector(rolesClicked(_:))))
        connectionGroup.addSettingSubview(rolesRow)
    }

    /// Shows the registry's current values in every row.
    func refresh() {
        caption.stringValue = model.caption(for: entryID)
        thinkingModel.refresh()
        budgetRow.reload()
        statusLabel.stringValue = model.statusLine(for: entryID)
        testButton.isEnabled = !model.testing.contains(entryID)
        rolesRow.value = model.editorRoles(for: entryID)
    }

    // MARK: - Actions

    /// Runs Test: "Testing…" and a disabled button until the registry answers.
    @objc func testPressed(_ sender: Any?) {
        let model = model
        let id = entryID
        Task { @MainActor in await model.runTest(id) }
        refresh()
    }

    @objc func rolesClicked(_ sender: NSClickGestureRecognizer) {
        onSelectRoles()
    }
}

/// The Thinking budget row: its label, a number field and the unit "tokens".
///
/// A row of its own rather than a `NumberFieldView`, which clamps what is
/// typed into its bounds: a budget outside 1024–64000 is refused, not quietly
/// changed into one the user did not type.
@MainActor
final class ThinkingBudgetRowView: NSView, NSTextFieldDelegate {

    let label = ComposableSettings.makeRowLabel("Thinking budget")
    let textField = NSTextField()
    let unitLabel = ComposableSettings.makeValueLabel("tokens")

    private let read: () -> Int?
    private let write: (Int) -> Bool

    /// - Parameters:
    ///   - read: the stored budget; nil while Extended thinking is off.
    ///   - write: stores a typed budget, answering false when it was refused.
    init(read: @escaping () -> Int?, write: @escaping (Int) -> Bool) {
        self.read = read
        self.write = write
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        textField.alignment = .right
        textField.target = self
        textField.action = #selector(fieldChanged(_:))
        textField.delegate = self
        textField.observeTheme { field, palette in
            field.font = palette.font(.code)
            field.textColor = palette.primaryTextColor
        }
        textField.setAccessibilityTitleUIElement(label)
        textField.setAccessibilityIdentifier("providers.editor.thinking-budget")

        let row = NSView.makeSettingsRow([label, textField, unitLabel])
        addSubview(row)
        NSLayoutConstraint.activate([
            textField.widthAnchor.constraint(equalToConstant: 72),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        reload()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Shows the stored budget (8000, greyed, while thinking is off), leaving
    /// alone a field the user is typing in.
    func reload() {
        let stored = read()
        textField.isEnabled = stored != nil
        guard textField.currentEditor() == nil else { return }
        showStored(stored)
    }

    private func showStored(_ stored: Int?) {
        let text = String(stored ?? ModelRegistryPanelText.defaultThinkingBudget)
        if textField.stringValue != text { textField.stringValue = text }
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        commit()
    }

    @objc private func fieldChanged(_ sender: NSTextField) {
        commit()
    }

    /// Stores what was typed; text that is not a number, or a refused budget,
    /// puts the stored value back. Public to the module so a test can commit
    /// without a window.
    func commit() {
        let typed = Int(textField.stringValue.trimmingCharacters(in: .whitespaces))
        if let typed, read() != typed {
            _ = write(typed)
        }
        showStored(read())
    }
}
