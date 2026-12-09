import AppKit
import AgenticDeveloperHubSDKCore
import AIPluginKit

public struct ModelChooserContext {
    public let pluginIdentifier: String
    public let template: AIPluginDescriptor.ProviderTemplate
    public let baseURL: String
    public let apiKey: String?
    public let currentModel: String
    /// Memory-guard thresholds (% of RAM) for the fit line and warn prompt. Hosts
    /// that store overrides pass them; the defaults match `ModelFitPolicy`'s.
    public let warnPct: Int
    public let blockPct: Int
    /// The chooser may choose a model it does not list: Return on a query that
    /// matches no row chooses the query as typed. For a host that knows a
    /// provider only by its stored model (the daemon's registry has no model
    /// list), so a different model can still be named.
    public let allowsCustomModel: Bool
    /// Where the live model list comes from when the provider is not asked
    /// directly with ``baseURL`` and ``apiKey``: a configuration whose
    /// backing lists its models (`AIProviderConfigStore.modelSource`). Nil:
    /// the provider is asked directly.
    public let modelSource: (any ProviderModelSource)?
    public init(pluginIdentifier: String, template: AIPluginDescriptor.ProviderTemplate,
                baseURL: String, apiKey: String?, currentModel: String,
                warnPct: Int = ModelFitPolicy.defaultWarnPct,
                blockPct: Int = ModelFitPolicy.defaultBlockPct,
                allowsCustomModel: Bool = false,
                modelSource: (any ProviderModelSource)? = nil) {
        self.pluginIdentifier = pluginIdentifier
        self.template = template
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.currentModel = currentModel
        self.warnPct = warnPct
        self.blockPct = blockPct
        self.allowsCustomModel = allowsCustomModel
        self.modelSource = modelSource
    }

    /// `model` as people read it ("Opus 5.5" for `claude-opus-5-5`): an alias
    /// resolved and given its display name by the provider's model manager,
    /// the same one the chooser lists from. An id the manager does not know
    /// comes back unchanged.
    @MainActor
    public func displayName(for model: String) -> String {
        guard !model.isEmpty else { return model }
        let manager = modelManager()
        return manager.displayName(for: manager.resolve(model))
    }

    /// The provider's model manager: over ``modelSource`` when there is
    /// one, else over the provider asked directly.
    @MainActor
    public func modelManager() -> any ProviderModelManager {
        if let modelSource {
            return ProviderModels.manager(pluginIdentifier: pluginIdentifier, template: template, source: modelSource)
        }
        return ProviderModels.manager(
            pluginIdentifier: pluginIdentifier, template: template, baseURL: baseURL, apiKey: apiKey)
    }
}

/// Master/detail picker for one provider's model, shown in a popover by
/// ``ModelChooser/present(relativeTo:context:onChoose:)``. Mirrors
/// `ProviderPickerViewController` (filterable table master + details pane) but the
/// detail is per-model capability/spec/description, sourced live from Ollama's
/// `/api/show` for loopback providers and from curated `modelDetails` otherwise.
///
/// There is no OK or Cancel: clicking a row chooses it at once and the popover
/// stays open, so the detail pane and the choice can be compared; Return or a
/// double-click chooses and closes; Escape or a click outside closes. A model
/// too large for this Mac's comfort is the exception: a click shows its details,
/// and only Return or a double-click chooses it, after a confirmation.
@MainActor
public final class ModelChooserViewController: NSViewController {

    private let context: ModelChooserContext
    /// Where this provider's model list comes from, and its last loaded copy.
    private let modelManager: any ProviderModelManager
    private var modelList: ProviderModelList
    private var items: [ModelPickerItem]
    private var filtered: [ModelPickerItem]
    private var selectedModel: String
    /// Every model the stored alias has resolved to while the chooser was open:
    /// the cached answer at init and the live one after a refresh. OK on any of
    /// them is "unchanged", and keeps the alias.
    private var aliasTargets: Set<String>
    /// The model the last commit chose. A double-click sends the single-click
    /// action first, so the same row arrives twice; the second is not a new
    /// choice and asks no second confirmation.
    private var lastChosen: String?
    private var metadataByModel: [String: OllamaModelMetadata] = [:]
    /// model id -> ollama.com page blurb, for models without a curated one.
    private var descriptionsByModel: [String: String] = [:]
    /// model id -> ollama.com page popularity (downloads + last update).
    private var pageStatsByModel: [String: LocalProviderModelStore.LocalModelPageStats] = [:]
    /// model id -> Artificial Analysis leaderboard entry (empty without a key).
    private var ranksByModel: [String: ArtificialAnalysisStore.ModelRank] = [:]
    /// model id -> on-disk size bytes, from Ollama's native `/api/tags` (loopback
    /// providers only). Feeds the memory-fit line and the warn-tier confirmation.
    private var sizesByModel: [String: Int] = [:]
    /// Same RAM source as the guard (`SystemMemoryMonitor`), so the chooser's fit
    /// labels can never disagree with what the daemon enforces.
    private let physicalRAM = SystemMemoryMonitor.shared.physicalRAM

    let searchField = NSSearchField()
    private let useFilter = MultiChoiceFilterButton(
        label: "Good for",
        choices: ModelUseFacet.allCases.map { .init(id: $0.rawValue, title: $0.title, detail: $0.detail) })
    /// "Fits this Mac". Only local servers report a model's size, so only there can
    /// this box mean anything — elsewhere it isn't built (see `configureFilterBar`).
    private static let fitFilterTitle = "Fits this Mac"
    private let fitCheckbox = NSButton(checkboxWithTitle: fitFilterTitle, target: nil, action: nil)
    /// Shows superseded versions too (`claude-opus-4-8` beside `claude-opus-5-5`).
    /// Hidden when the list has none.
    private let allVersionsCheckbox = NSButton(checkboxWithTitle: "All versions", target: nil, action: nil)
    private let tableView = ThemedTableView()
    private let tableScroll = NSScrollView()
    /// Canonical composable-settings scroll host: top-anchored, width pinned to
    /// the viewport so rebuilt detail content can never tug the split divider.
    private let detailScroll = ComposableSettings.PanelScrollView()
    private let splitView = ThemedSplitView()
    private let keyboard = PickerKeyboardController()
    private var themeObserver: ThemePaletteObserver?

    private static let nameColumnID = NSUserInterfaceItemIdentifier("model.name")

    /// Fires with every model chosen (a row click, Return, a double-click). May
    /// fire more than once while the chooser is open.
    var onChoose: ((String) -> Void)?
    /// Asks the presenter to close the chooser (Return, double-click, Escape).
    var onClose: (() -> Void)?
    /// Runs `body` with the presenter's transient dismissal suspended, so a
    /// confirmation alert does not count as a click outside.
    var whileConfirming: (() -> Bool) -> Bool = { $0() }

    /// The popover's content size: the old window's size less its button row.
    static let contentSize = NSSize(width: 720, height: 450)

    public init(context: ModelChooserContext) {
        self.context = context
        // Seed from the last loaded list (or the template's) immediately; the live
        // list and metadata replace it.
        let manager = context.modelManager()
        // A bare alias (`opus`) is the model it runs, so it selects that row
        // rather than adding one of its own.
        let current = manager.resolve(context.currentModel)
        self.modelManager = manager
        self.modelList = manager.list
        let listed = ModelChooserContent.offeredModels(listed: manager.list.latestIDs, current: current)
        self.items = listed.map { Self.item(for: $0, template: context.template, manager: manager) }
        self.filtered = items
        self.selectedModel = current
        self.aliasTargets = [current]
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError() }

    /// Everything known about `model` at this provider: the shared catalog's
    /// description/capabilities, this template's context window and prices, and
    /// any curated `modelDetails` copy (which wins).
    private static func item(for model: String, template: AIPluginDescriptor.ProviderTemplate,
                             manager: any ProviderModelManager) -> ModelPickerItem {
        ModelPickerItem(id: model, title: manager.displayName(for: model),
                        info: AIModelCatalog.shared.resolve(model: model, template: template))
    }

    // MARK: - View tree

    public override func loadView() {
        // Sized up front: nothing inside pins a height, so a root with no frame
        // has a fitting size of just the filter row, and the popover takes it.
        let root = NSView(frame: NSRect(origin: .zero, size: Self.contentSize))
        root.wantsLayer = true
        preferredContentSize = Self.contentSize

        configureSearchField()
        configureFilterBar()
        configureTable()
        configureSplit()

        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        [searchField, tableScroll].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview($0)
        }
        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: container.topAnchor),
            searchField.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            searchField.trailingAnchor.constraint(equalTo: container.trailingAnchor),

            tableScroll.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 8),
            tableScroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            tableScroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            tableScroll.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        splitView.addArrangedSubview(container)     // left: search + table
        splitView.addArrangedSubview(detailScroll)   // right: details
        // The table keeps its width when the window resizes; the detail pane
        // absorbs the change. (Indices only exist once both panes are added.)
        splitView.setHoldingPriority(NSLayoutConstraint.Priority(261), forSubviewAt: 0)
        splitView.setHoldingPriority(NSLayoutConstraint.Priority(260), forSubviewAt: 1)

        [useFilter, fitCheckbox, allVersionsCheckbox, splitView].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview($0)
        }

        NSLayoutConstraint.activate([
            // The filter row spans the whole window rather than sitting in the left
            // pane with the search field: the pull-down's summary title is wider
            // than the model table, and squeezing it would truncate the one part of
            // the control that says what is filtered.
            //
            // Each control is constrained directly rather than arranged in an
            // NSStackView: when this chooser ran in a modal session opened from a
            // SwiftUI button action, a control nested in a stack view never got its
            // first display pass, while direct subviews of the content view drew
            // normally. Constrained directly, it draws wherever it is hosted.
            useFilter.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            useFilter.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            fitCheckbox.leadingAnchor.constraint(equalTo: useFilter.trailingAnchor, constant: 12),
            fitCheckbox.centerYAnchor.constraint(equalTo: useFilter.centerYAnchor),
            fitCheckbox.trailingAnchor.constraint(lessThanOrEqualTo: allVersionsCheckbox.leadingAnchor, constant: -12),
            allVersionsCheckbox.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            allVersionsCheckbox.centerYAnchor.constraint(equalTo: useFilter.centerYAnchor),

            splitView.topAnchor.constraint(equalTo: useFilter.bottomAnchor, constant: 8),
            splitView.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            splitView.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            splitView.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16)

        ])

        self.view = root
    }

    /// The filter row above the split: what the model is good for, and — for a local
    /// server only — whether it fits in this machine's RAM.
    ///
    /// There is no *type* filter here, unlike the provider picker: a chooser is
    /// opened on one already-chosen provider, so every model in it has that
    /// provider's single type and the control could only ever show or empty the
    /// whole list. The fit box takes that slot, and is the type question's local
    /// half — "will this actually run here".
    private func configureFilterBar() {
        useFilter.onChange = { [weak self] _ in self?.applyFilter() }
        fitCheckbox.target = self
        fitCheckbox.action = #selector(fitFilterToggled)
        fitCheckbox.toolTip = "Hide models too large for this Mac's "
            + "\(ModelFitPolicy.gbString(Int(physicalRAM))) of memory"
        // Only a local server reports a model's size, so only there can the box
        // mean anything; elsewhere it is present but never shown.
        fitCheckbox.isHidden = !LocalProviderModelStore.isLocal(baseURL: context.baseURL)
        allVersionsCheckbox.target = self
        allVersionsCheckbox.action = #selector(allVersionsToggled)
        allVersionsCheckbox.setAccessibilityIdentifier("model-chooser.all-versions")
        allVersionsCheckbox.toolTip = "Also list older versions of each model"
        allVersionsCheckbox.isHidden = !modelList.hasOlderVersions
    }

    @objc private func fitFilterToggled() { applyFilter() }

    @objc private func allVersionsToggled() { rebuildItems() }

    /// The latest version of each model, or every version with the box on —
    /// always keeping the current choice.
    private func rebuildItems() {
        let ids = allVersionsCheckbox.state == .on ? modelList.allIDs : modelList.latestIDs
        let listed = ModelChooserContent.offeredModels(listed: ids, current: selectedModel)
        items = listed.map { Self.item(for: $0, template: context.template, manager: modelManager) }
        allVersionsCheckbox.isHidden = !modelList.hasOlderVersions
        applyFilter()
    }

    private func configureSearchField() {
        searchField.placeholderString = "Filter models"
        searchField.delegate = self
        searchField.sendsWholeSearchString = false
        searchField.sendsSearchStringImmediately = true
    }

    private func configureTable() {
        tableView.headerView = nil
        tableView.rowHeight = 24
        tableView.allowsEmptySelection = false
        tableView.allowsMultipleSelection = false
        tableView.selectionHighlightStyle = .regular
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        // A click chooses and stays open; a double-click chooses and closes.
        tableView.action = #selector(rowClicked)
        tableView.doubleAction = #selector(rowDoubleClicked)
        tableView.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle

        let nameColumn = NSTableColumn(identifier: Self.nameColumnID)
        nameColumn.title = "Model"
        nameColumn.width = 220
        nameColumn.minWidth = 80
        nameColumn.resizingMask = .autoresizingMask
        tableView.addTableColumn(nameColumn)

        tableScroll.documentView = tableView
        tableScroll.hasVerticalScroller = true
        tableScroll.autohidesScrollers = true
        tableScroll.borderType = .noBorder
        tableScroll.drawsBackground = true
    }

    private func configureSplit() {
        splitView.isVertical = true           // vertical divider → left/right panes
        splitView.dividerStyle = .thin
        splitView.delegate = self             // min/max pane floors while dragging
        splitView.autosaveName = TestHomeAutosave.splitName("model-chooser.split")   // divider position persists
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        themeObserver = ThemePaletteObserver(host: view) { [weak self] palette in self?.applyTheme(palette) }
        keyboard.onMoveSelection = { [weak self] delta in self?.moveSelection(by: delta) }
        keyboard.onChoose = { [weak self] in self?.commit(thenClose: true) }
        keyboard.onCancel = { [weak self] in self?.onClose?() }
        // Seed last-known sizes and metadata SYNCHRONOUSLY so the first render
        // (and a click, Return or a double-click during the live-fetch window) sees them;
        // the fetches below overwrite (stale-while-revalidate).
        sizesByModel = LocalProviderModelStore.cachedSizes(baseURL: context.baseURL)
        metadataByModel = LocalProviderModelStore.cachedMetadata(baseURL: context.baseURL)
        descriptionsByModel = LocalProviderModelStore.cachedDescriptions()
        pageStatsByModel = LocalProviderModelStore.cachedPageStats()
        ranksByModel = ArtificialAnalysisStore.cachedRanks()
        applyFilter()   // loads the table before selecting, so the current model sticks
        Task { await loadLiveModels() }
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(searchField)
        keyboard.startEscapeMonitor(for: view.window)
    }
    public override func viewWillDisappear() {
        super.viewWillDisappear()
        keyboard.stopEscapeMonitor()
    }

    /// Replace the seeded list with the provider's live one (`ProviderModelManager`),
    /// always keeping the current selection; then load metadata for the listed
    /// models. The list and size fetches hit independent endpoints, so they run
    /// concurrently — the worst case is the slower of the two, not the sum.
    private func loadLiveModels() async {
        let isLocal = LocalProviderModelStore.isLocal(baseURL: context.baseURL)
        let baseURL = context.baseURL
        async let liveSizes: [String: Int]? = isLocal
            ? LocalProviderModelStore.fetchSizes(baseURL: baseURL)
            : nil
        if modelManager.hasLiveSource {
            let fresh = await modelManager.refresh()
            if fresh != modelList {
                modelList = fresh
                let aliasTarget = modelManager.resolve(context.currentModel)
                // Still on what the alias ran before the refresh: follow it to
                // what it runs now.
                selectedModel = aliasTargets.contains(selectedModel)
                    ? aliasTarget : modelManager.resolve(selectedModel)
                aliasTargets.insert(aliasTarget)
                rebuildItems()
            }
        }
        if isLocal {
            sizesByModel = await liveSizes
                ?? LocalProviderModelStore.cachedSizes(baseURL: context.baseURL)
            renderDetail()
            reapplyFilterIfDataDriven()
        }
        refreshAllModelInfo()
    }

    /// Re-fetch `/api/show` metadata (local providers) AND the live description
    /// + popularity + rank sources for EVERY listed model on every open — the
    /// caches painted the details instantly; the LIVE data overwrites them and
    /// re-renders whenever the selected model's row lands. One independent task
    /// per fetch, so a slow model or a slow catalog can't delay the others; the
    /// shared sources (catalogs, leaderboard) are single-flighted inside their
    /// stores so N tasks still mean one live round each.
    private func refreshAllModelInfo() {
        let isLocal = LocalProviderModelStore.isLocal(baseURL: context.baseURL)
        let baseURL = context.baseURL
        for model in items.map(\.id) where !model.isEmpty {
            if isLocal {
                Task { [weak self] in
                    guard let meta = await LocalProviderModelStore.fetchMetadata(
                        baseURL: baseURL, model: model) else { return }
                    guard let self else { return }
                    self.metadataByModel[model] = meta
                    if self.selectedModel == model { self.renderDetail() }
                }
            }
            Task { [weak self] in
                let info = await LocalProviderModelStore.fetchModelInfo(
                    model: model, viaOllamaPage: isLocal)
                guard let self else { return }
                var changed = false
                if let text = info.description {
                    descriptionsByModel[model] = text
                    changed = true
                    // A blurb is where a local model's facets come from.
                    reapplyFilterIfDataDriven()
                }
                if let stats = info.stats { pageStatsByModel[model] = stats; changed = true }
                if let rank = info.rank { ranksByModel[model] = rank; changed = true }
                if changed, selectedModel == model { renderDetail() }
            }
        }
    }

    private func moveSelection(by delta: Int) {
        guard !filtered.isEmpty else { return }
        let idx = (filtered.firstIndex { $0.id == selectedModel } ?? 0) + delta
        selectRow(max(0, min(filtered.count - 1, idx)))
    }

    func selectRow(_ index: Int) {
        guard filtered.indices.contains(index) else { renderDetail(); return }
        selectedModel = filtered[index].id
        tableView.selectRowIndexes([index], byExtendingSelection: false)
        tableView.scrollRowToVisible(index)
        renderDetail()
    }

    /// Rebuild the detail pane for the selected model from `ModelChooserContent`
    /// + any loaded metadata, as a composable-settings panel (standard insets and
    /// spacing) headed by the model name.
    private func renderDetail() {
        let panel = ComposableSettings.PanelView()
        defer { detailScroll.setContent(panel) }
        guard let item = filtered.first(where: { $0.id == selectedModel })
            ?? items.first(where: { $0.id == selectedModel }) else { return }
        let meta = metadataByModel[selectedModel]

        let group = ComposableSettings.GroupView(
            withHeaderView: Self.wrappingLabel(item.title, role: .primaryText, textRole: .heading))
        // Every line below describes the same model, so together they read as
        // one block of prose: continuations tucked against each other, not
        // settings divided from one another by hairlines.
        func addLine(_ text: String, role: ThemeRole, textRole: TextRole) {
            group.addSettingSubview(
                Self.wrappingLabel(text, role: role, textRole: textRole), style: .continuation)
        }
        if item.title != item.id {
            addLine(item.id, role: .tertiaryText, textRole: .caption)
        }
        let badges = ModelChooserContent.capabilityBadges(item: item, metadata: meta)
        let parts = badges.map { "\($0) ✓" } + [ModelChooserContent.specLine(meta)].compactMap { $0 }
        if !parts.isEmpty {
            addLine(parts.joined(separator: " · "), role: .secondaryText, textRole: .caption)
        }
        // Context window / output limit / token prices — this provider's terms, not
        // the model's own, so they sit apart from the capability badges above.
        if let facts = ModelChooserContent.factsLine(item.info) {
            addLine(facts, role: .tertiaryText, textRole: .caption)
        }
        let size = LocalModelServer.size(of: item.id, in: sizesByModel)
        if let fit = ModelChooserContent.fitLine(
            sizeBytes: size, physicalRAM: physicalRAM,
            warnPct: context.warnPct, blockPct: context.blockPct) {
            let role: ThemeRole = fit.tier == .block ? .danger : fit.tier == .warn ? .warning : .secondaryText
            addLine(fit.text, role: role, textRole: .caption)
        }
        if let popularity = ModelChooserContent.popularityLine(pageStatsByModel[item.id]) {
            addLine(popularity, role: .secondaryText, textRole: .caption)
        }
        if let rank = ModelChooserContent.rankLine(ranksByModel[item.id]) {
            addLine(rank, role: .secondaryText, textRole: .caption)
        }
        addLine(
            ModelChooserContent.descriptionText(item: item, fetched: descriptionsByModel[item.id]),
            role: .primaryText, textRole: .body)
        panel.addGroup(group)
    }

    /// A themed label configured like `ComposableSettings.ExplanationView`'s: it
    /// wraps to the available width and yields horizontally, so a long line can
    /// never push the detail pane (or the divider) wider.
    private static func wrappingLabel(
        _ string: String, role: ThemeRole, textRole: TextRole
    ) -> ThemedLabel {
        let label = ThemedLabel(string: string, role: role, textRole: textRole)
        label.lineBreakMode = .byWordWrapping
        label.maximumNumberOfLines = 0
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return label
    }

    func applyFilter() {
        // Captured first: the table allows no empty selection, so reloadData
        // selects a row itself and the delegate overwrites `selectedModel`.
        let keep = selectedModel
        filtered = ModelChooserContent.filter(
            items,
            query: searchField.stringValue,
            uses: Set(useFilter.selection.compactMap(ModelUseFacet.init(rawValue:))),
            descriptions: descriptionsByModel,
            fit: fitCheckbox.state == .on
                ? .init(sizes: sizesByModel, physicalRAM: physicalRAM,
                        warnPct: context.warnPct, blockPct: context.blockPct)
                : nil,
            keeping: keep)
        reloadTable(keeping: keep)
    }

    /// Reloads the table and puts the selection back on `model`. The table allows
    /// no empty selection, so a reload selects a row itself and the delegate would
    /// otherwise make that row the choice.
    private func reloadTable(keeping model: String) {
        tableView.reloadData()
        selectRow(filtered.firstIndex { $0.id == model } ?? 0)
    }

    /// Re-run the filter when late-arriving data would change its answer — sizes
    /// and blurbs land per model, seconds after the list does, and a filter set
    /// before they arrived would otherwise keep judging models on nothing. Skipped
    /// when neither filter is on, so the common case doesn't reload the table once
    /// per fetch.
    private func reapplyFilterIfDataDriven() {
        guard !useFilter.selection.isEmpty || fitCheckbox.state == .on else { return }
        applyFilter()
    }

    private func applyTheme(_ palette: SemanticPalette) {
        view.layer?.backgroundColor = palette.windowBackgroundColor.cgColor
        // The table is a `ThemedTableView` and paints its own `.surface`; only
        // its scroll host needs matching here.
        tableScroll.backgroundColor = palette.surfaceColor
        // A checkbox's title takes the system label color, not the theme's.
        let checkboxTitle: [NSAttributedString.Key: Any] = [
            .foregroundColor: palette.primaryTextColor,
            .font: palette.font(.body)
        ]
        fitCheckbox.attributedTitle = NSAttributedString(string: Self.fitFilterTitle, attributes: checkboxTitle)
        allVersionsCheckbox.attributedTitle = NSAttributedString(string: "All versions", attributes: checkboxTitle)
        reloadTable(keeping: selectedModel)   // re-renders the detail too
    }

    @objc private func rowClicked() {
        // A click below the last row selects nothing new.
        guard tableView.clickedRow >= 0 else { return }
        commit(thenClose: false)
    }

    @objc private func rowDoubleClicked() {
        guard tableView.clickedRow >= 0 else { return }
        commit(thenClose: true)
    }

    /// Chooses the selected row (after the large-model confirmation, when the
    /// rule asks for one) and, for Return or a double-click, closes.
    func commit(thenClose close: Bool) {
        // Only a row the user can see is chosen: a query that empties the list
        // must not choose whatever an earlier keystroke selected.
        guard !selectedModel.isEmpty,
              filtered.contains(where: { $0.id == selectedModel }) else {
            // Return on a query no row matches names a model the list lacks,
            // when the host accepts one.
            let typed = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if close, context.allowsCustomModel, filtered.isEmpty, !typed.isEmpty {
                lastChosen = typed
                onChoose?(typed)
            }
            if close { onClose?() }
            return
        }
        if selectedModel == lastChosen {
            if close { onClose?() }
            return
        }
        let size = LocalModelServer.size(of: selectedModel, in: sizesByModel)
        if let prompt = ModelChooserContent.warnPrompt(
            model: selectedModel, sizeBytes: size, physicalRAM: physicalRAM,
            warnPct: context.warnPct, blockPct: context.blockPct) {
            // A click on a large model only shows its details: it is chosen on
            // Return or a double-click, after the confirmation, so reading its
            // specs never raises an alert.
            guard close else { return }
            guard whileConfirming({ self.confirmLargeModel(prompt) }) else {
                return   // Cancel: stay in the chooser, nothing chosen.
            }
        }
        // A stored alias (`sonnet`) opens on the model it runs today. Choosing
        // that same row keeps the alias, so the connection goes on following the
        // newest of the family instead of being pinned to today's release.
        let unchanged = aliasTargets.contains(selectedModel)
            || selectedModel == modelManager.resolve(context.currentModel)
        lastChosen = selectedModel
        onChoose?(unchanged ? context.currentModel : selectedModel)
        if close { onClose?() }
    }

    /// One confirmation before accepting a warn-tier selection. Block-tier models
    /// stay selectable with no dialog — the daemon refuses them at inference time
    /// and the fit line already reads "won't run".
    private func confirmLargeModel(_ informativeText: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Large model"
        alert.informativeText = informativeText
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Use Model")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }
}

extension ModelChooserViewController: NSTableViewDataSource, NSTableViewDelegate {
    public func numberOfRows(in tableView: NSTableView) -> Int { filtered.count }

    public func tableView(_ tableView: NSTableView,
                          viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row >= 0, row < filtered.count else { return nil }
        let identifier = NSUserInterfaceItemIdentifier("model.cell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: nil) as? NSTableCellView ?? {
            let view = NSTableCellView()
            view.identifier = identifier
            let label = ThemedLabel(role: .primaryText, textRole: .body)
            label.translatesAutoresizingMaskIntoConstraints = false
            label.lineBreakMode = .byTruncatingTail
            view.addSubview(label)
            view.textField = label
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
                label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -4),
                label.centerYAnchor.constraint(equalTo: view.centerYAnchor)
            ])
            return view
        }()
        let query = searchField.stringValue.trimmingCharacters(in: .whitespaces)
        cell.textField?.attributedStringValue = Self.underlinedMatches(
            filtered[row].rowText(for: query), query: query)
        return cell
    }

    /// `id` with the letters the search query matched underlined, so each row
    /// shows why it survived the "any" filter. Only the underline is set: the
    /// label's own themed font and color stay in charge of everything else.
    static func underlinedMatches(_ id: String, query: String) -> NSAttributedString {
        let text = NSMutableAttributedString(string: id)
        for range in SubsequenceMatch.ranges(of: query, in: id) ?? [] {
            text.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        }
        return text
    }

    public func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        ThemedTableRowView(frame: .zero)
    }

    public func tableViewSelectionDidChange(_ notification: Notification) {
        if tableView.selectedRow >= 0 { selectRow(tableView.selectedRow) }
    }
}

extension ModelChooserViewController: NSSearchFieldDelegate {
    public func controlTextDidChange(_ obj: Notification) { applyFilter() }
    public func control(_ control: NSControl, textView: NSTextView,
                        doCommandBy commandSelector: Selector) -> Bool {
        keyboard.handle(commandSelector)
    }
}

// MARK: - Split view (min pane sizes while dragging)

extension ModelChooserViewController: NSSplitViewDelegate {

    public func splitView(_ splitView: NSSplitView,
                          constrainMinCoordinate proposedMin: CGFloat,
                          ofSubviewAt dividerIndex: Int) -> CGFloat {
        200   // never shrink the model list into uselessness
    }

    public func splitView(_ splitView: NSSplitView,
                          constrainMaxCoordinate proposedMax: CGFloat,
                          ofSubviewAt dividerIndex: Int) -> CGFloat {
        max(200, splitView.bounds.width - 240)   // keep at least 240pt for the details pane
    }
}

// MARK: - Presentation

/// Presents ``ModelChooserViewController`` in a transient popover pointing at a
/// view (a sheet on the view's window while an app-modal session runs), and
/// reports each model chosen in it.
@MainActor
public enum ModelChooser {

    /// The open chooser's popover: one at a time, held until it closes.
    private static var shown: NSPopover?
    /// Each open popover's `onDismiss`, run once when it closes.
    private static var dismissals: [ObjectIdentifier: () -> Void] = [:]
    private static let closer = PopoverCloser()

    /// Opens the chooser in a popover anchored to `view` (a control's caret or
    /// button). `onChoose` fires for every model chosen while it is open;
    /// `onDismiss` fires once when it closes, however it closes, so a host that
    /// reports a change (a transcript note) can report the one it ended on
    /// rather than every row clicked on the way.
    public static func present(relativeTo view: NSView, context: ModelChooserContext,
                               onChoose: @escaping (String) -> Void,
                               onDismiss: (() -> Void)? = nil) {
        shown?.close()
        let controller = ModelChooserViewController(context: context)
        controller.onChoose = onChoose
        // A popover gets no events while an app-modal session runs (a settings
        // dialog run with runModal): AppKit delivers them only to the modal
        // window and its sheets. There the chooser is a sheet on the window
        // the anchor is in, closed by Return, a double-click or Escape.
        if NSApp.modalWindow != nil, let host = view.window {
            presentSheet(controller, on: host, onDismiss: onDismiss)
            return
        }
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.appearance = ThemePaletteObserver.currentPalette.standardAppearance
        popover.contentViewController = controller
        // After the controller: assigning it resizes the popover to the view.
        popover.contentSize = ModelChooserViewController.contentSize
        popover.delegate = closer
        controller.onClose = { [weak popover] in popover?.performClose(nil) }
        controller.whileConfirming = { [weak popover] body in
            // A modal alert takes the key window, which a transient popover
            // reads as a click outside; hold it open until the answer is in.
            let behavior = popover?.behavior ?? .transient
            popover?.behavior = .applicationDefined
            defer { popover?.behavior = behavior }
            return body()
        }
        shown = popover
        if let onDismiss { dismissals[ObjectIdentifier(popover)] = onDismiss }
        // Below the anchor, whichever way its coordinates run.
        popover.show(relativeTo: view.bounds, of: view,
                     preferredEdge: view.isFlipped ? .maxY : .minY)
    }

    /// The chooser as a sheet on `host`, for an anchor inside a modal session.
    private static func presentSheet(_ controller: ModelChooserViewController, on host: NSWindow,
                                     onDismiss: (() -> Void)?) {
        if let open = host.attachedSheet, open.contentViewController is ModelChooserViewController {
            host.endSheet(open)
        }
        let sheet = NSWindow(contentViewController: controller)
        sheet.styleMask = [.titled]
        sheet.appearance = ThemePaletteObserver.currentPalette.standardAppearance
        sheet.setContentSize(ModelChooserViewController.contentSize)
        controller.onClose = { [weak sheet, weak host] in
            guard let sheet, let host else { return }
            host.endSheet(sheet)
        }
        host.beginSheet(sheet) { _ in onDismiss?() }
    }

    fileprivate static func didClose(_ popover: NSPopover) {
        if shown === popover { shown = nil }
        dismissals.removeValue(forKey: ObjectIdentifier(popover))?()
    }

    @MainActor
    private final class PopoverCloser: NSObject, NSPopoverDelegate {
        func popoverDidClose(_ notification: Notification) {
            guard let popover = notification.object as? NSPopover else { return }
            ModelChooser.didClose(popover)
        }
    }
}
