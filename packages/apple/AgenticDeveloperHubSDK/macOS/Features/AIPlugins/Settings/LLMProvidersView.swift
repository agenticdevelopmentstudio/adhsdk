import AppKit
import Combine
import AIPluginKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS

/// The words a configuration is named by, built from its template's resolved
/// provider, LLM and config type with the empty ones dropped.
enum ProviderConfigTitles {

    /// The settings sidebar row's subtitle: "Provider - LLM - Config type".
    /// Nil when all three parts are empty.
    static func subtitle(template: AIPluginDescriptor.ProviderTemplate?) -> String? {
        let text = parts(template).joined(separator: " - ")
        return text.isEmpty ? nil : text
    }

    /// The editor's title: "Provider, LLM, Config type".
    static func title(template: AIPluginDescriptor.ProviderTemplate?) -> String {
        parts(template).joined(separator: ", ")
    }

    private static func parts(_ template: AIPluginDescriptor.ProviderTemplate?) -> [String] {
        guard let template else { return [] }
        return [template.resolvedProvider, template.resolvedLLM, template.resolvedConfigType]
            .filter { !$0.isEmpty }
    }
}

/// What a secret field's row shows besides its value. A backing that holds
/// a secret the app never reads back (`AIProviderConfigBacking.hasStoredSecret`)
/// leaves the field empty, so the row says the key is stored and offers
/// Clear; otherwise it shows the field's own placeholder and no Clear.
struct SecretFieldState: Equatable {
    static let storedPlaceholder = "Stored — type to replace"

    let placeholder: String?
    let showsClear: Bool

    init(placeholder: String?, showsClear: Bool) {
        self.placeholder = placeholder
        self.showsClear = showsClear
    }

    @MainActor
    init(config id: UUID, field: AIPluginDescriptor.Field) {
        if AIProviderConfigStore.hasStoredSecret(config: id, field: field) {
            self.init(placeholder: Self.storedPlaceholder, showsClear: true)
        } else {
            self.init(placeholder: field.placeholder, showsClear: false)
        }
    }
}

/// Editor for one configuration: its name, the fields that connect to and
/// authenticate with the provider, and the configuration's default model.
///
/// What is *done* over the connection — chatting — is not part of this editor.
/// The panel puts a Test Chat card under it (`ProviderConfigPanelViewController`),
/// an `AIChatViewController` pinned to this configuration; when the plugin
/// cannot be reached, that chat is where the reason surfaces, at the first send.
///
/// Built from the ComposableSettings row views, so a secret field is a
/// ``ComposableSettings/SecureTextEditView`` with its copy and reveal buttons,
/// and the default model is an ``AIModelPickerControl`` row like every other
/// model choice. Sized to its content, not to the pane: the Test Chat card
/// below takes the rest of the height.
@MainActor
final class LLMProviderEditorView: NSView {

    let configuration: AIProviderConfiguration
    private let viewModel: LLMProvidersListViewModel
    private let template: AIPluginDescriptor.ProviderTemplate?

    let titleLabel: ThemedLabel
    let group = ComposableSettings.GroupView(withHeaderView: NSView())
    private(set) var nameRow: ComposableSettings.TextEditView!
    /// One row per template field, in the plugin's order.
    private(set) var fieldRows: [ComposableSettings.TextEditView] = []
    /// Nil when the configuration's template cannot be resolved.
    private(set) var modelPicker: AIModelPickerControl?

    private var nameModel: ComposableSettings.ViewModel<String>!
    /// One model per field row, re-read when the backing changes under them.
    private var fieldModels: [ComposableSettings.ViewModel<String>] = []
    /// Each secret field's row, whose stored state is shown again when the
    /// backing changes under it.
    private var secretRows: [(field: AIPluginDescriptor.Field, row: ComposableSettings.SecureTextEditView)] = []
    /// Follows the backing: the Test Chat below writes the same model, and an
    /// edit to a connection field (base URL, API key) changes what the Default
    /// Model row's context describes.
    private var backingObserver: AnyCancellable?
    /// The connection field values the Default Model row's context was last
    /// built from.
    private var contextFieldValues: [String] = []
    private var configurationsObserver: AnyCancellable?
    /// The caption, Thinking and Connection groups, when the panel is the
    /// model registry's; nil otherwise.
    let registrySections: ModelRegistryEditorSections?

    /// - Parameters:
    ///   - registry: the registry panel's model, which adds the caption, the
    ///     Thinking and Connection groups and the Roles row; nil for the plain editor.
    ///   - onSelectRoles: what clicking the Roles row does: select the list's Roles row.
    init(
        configuration: AIProviderConfiguration,
        viewModel: LLMProvidersListViewModel,
        registry: ModelRegistryPanelModel? = nil,
        onSelectRoles: @escaping () -> Void = {}
    ) {
        self.configuration = configuration
        self.viewModel = viewModel
        self.registrySections = registry.map {
            ModelRegistryEditorSections(entryID: configuration.id, model: $0, onSelectRoles: onSelectRoles)
        }
        let template = viewModel.pluginManager.template(
            pluginIdentifier: configuration.pluginIdentifier, templateId: configuration.templateId)
        self.template = template
        let title = ProviderConfigTitles.title(template: template)
        self.titleLabel = ThemedLabel(string: title.isEmpty ? configuration.name : title, textRole: .title)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        buildRows()
        buildLayout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Rows

    private func buildRows() {
        let id = configuration.id
        let nameModel = ComposableSettings.ViewModel<String>(
            title: "Name",
            get: { [weak viewModel] in viewModel?.configuration(for: id)?.name ?? "" },
            set: { [weak viewModel] in viewModel?.rename(id, to: $0) })
        self.nameModel = nameModel
        nameRow = ComposableSettings.TextEditView(with: nameModel)
        group.addSettingSubview(nameRow)
        // A rename can come back uniqued ("Claude 2"); re-show what was stored.
        configurationsObserver = viewModel.$configurations
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.nameModel.refresh() }

        if let template {
            let fields = viewModel.pluginManager.fields(
                pluginIdentifier: configuration.pluginIdentifier, template: template)
            for field in fields {
                let model = ComposableSettings.ViewModel<String>(
                    title: field.label,
                    get: { AIProviderConfigStore.fieldValue(config: id, field: field) },
                    set: { AIProviderConfigStore.setFieldValue($0, config: id, field: field) })
                fieldModels.append(model)
                let row: ComposableSettings.TextEditView
                if field.isSecret {
                    let secure = ComposableSettings.SecureTextEditView(with: model)
                    secure.clearAction = { AIProviderConfigStore.clearSecret(config: id, field: field) }
                    secretRows.append((field, secure))
                    row = secure
                } else {
                    row = ComposableSettings.TextEditView(with: model)
                    row.placeholder = field.placeholder
                }
                fieldRows.append(row)
                group.addSettingSubview(row)
            }
            showSecretStates()
            addModelPicker(template: template)
        }
    }

    /// Shows each secret row as stored or not (``SecretFieldState``).
    private func showSecretStates() {
        for (field, row) in secretRows {
            let state = SecretFieldState(config: configuration.id, field: field)
            row.placeholder = state.placeholder
            row.showsClear = state.showsClear
        }
    }

    private func addModelPicker(template: AIPluginDescriptor.ProviderTemplate) {
        let configuration = configuration
        let pluginManager = viewModel.pluginManager
        let selectedModel: @MainActor @Sendable () -> String = {
            AIProviderConfigStore.selectedModel(config: configuration, template: template)
        }
        let picker = AIModelPickerControl(
            label: "Default Model",
            displayName: selectedModel,
            context: {
                ProviderChooserContexts.context(
                    config: configuration, template: template, pluginManager: pluginManager,
                    currentModel: selectedModel())
            },
            onChoose: { [weak self] in self?.chooseDefaultModel($0) })
        modelPicker = picker
        group.addSettingSubview(picker)
        let fields = pluginManager.fields(pluginIdentifier: configuration.pluginIdentifier, template: template)
        let fieldValues = {
            fields.map { AIProviderConfigStore.fieldValue(config: configuration.id, field: $0) }
        }
        contextFieldValues = fieldValues()
        // The main queue, as `UserSettingObserver` delivers: the write has
        // landed by then, and it is drained while a control is tracking. Only
        // this configuration's values are shown, so a write to another one is
        // skipped rather than re-reading every field, secrets included.
        let configID = configuration.id
        backingObserver = AIProviderConfigStore.detailedChanges
            .filter { $0.mayChangeValues(of: configID) }
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak picker] _ in
                guard let self else { return }
                for model in self.fieldModels { model.refresh() }
                self.showSecretStates()
                let current = fieldValues()
                if current != self.contextFieldValues {
                    self.contextFieldValues = current
                    picker?.invalidateContext()
                }
                picker?.refresh()
            }
    }

    /// Stores `model` as the configuration's default model, as a choice in
    /// the Default Model row's chooser does.
    func chooseDefaultModel(_ model: String) {
        guard template != nil else { return }
        AIProviderConfigStore.setModel(model, config: configuration.id)
        modelPicker?.refresh()
    }

    // MARK: - Layout

    private func buildLayout() {
        let layout = ComposableSettings.SettingsLayout.default
        let inset = layout[.panelInset]
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.setAccessibilityIdentifier("providers.editor.title")

        var views: [NSView] = [titleLabel]
        if let caption = registrySections?.caption { views.append(caption) }
        views.append(group)
        let groups = registrySections?.groups ?? []
        views += groups

        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = layout[.captionSpacing]
        stack.translatesAutoresizingMaskIntoConstraints = false
        // Each group after the connection card stands apart from the one above.
        let spacedAfter: [NSView] = groups.isEmpty ? [] : [group] + Array(groups.dropLast())
        for view in spacedAfter {
            stack.setCustomSpacing(layout[.groupSpacing], after: view)
        }
        addSubview(stack)
        if let caption = registrySections?.caption {
            caption.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: inset),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }
}
