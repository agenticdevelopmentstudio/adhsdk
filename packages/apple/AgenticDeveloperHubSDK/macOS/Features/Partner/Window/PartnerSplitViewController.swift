import AppKit
import Combine
import AgenticDeveloperHubSDKCore
import os

/// The Coding Partner window: tab cards and one content pane, built from the same shared components as the
/// Projects window.
///
/// Its panes are framed exactly as a Projects window's: each is a ``PartnerPaneViewController`` on the shared
/// pane backdrop, and the space around them is the app-wide pane spacing.
///
/// The content item is a ``MultiTabbedViewController`` with only its left edge on. Its first tab is the
/// partner's, which cannot be closed: it shows the Partner chat pane and the Notifications pane side by side
/// (``PartnerPanesViewController``), neither of which can be removed. Each live session the partner opened
/// adds a tab after it. Selecting a card shows that tab's panes in the center.
///
/// Turns the attention pane's buttons into controller calls, and keeps the one piece of window state the
/// controller does not: which attention item, if any, the owner is discussing. The next line the composer
/// sends goes to the partner as the reply to that item, and ends the discussion.
@MainActor
public final class PartnerSplitViewController: ThemedSplitViewController {

    public let attention: AttentionPaneViewController
    /// The partner's transcript, for prefilling and focusing the composer.
    let chat: PartnerChatViewController
    let tabbed = MultiTabbedViewController()
    /// Start/Stop, Restart and New Conversation, shared by the toolbar and the Partner pane's gear menu.
    let commands: PartnerCommands
    /// The partner's tab. Fixed, so a selection can name it. Nothing persists it: it is the model's id only,
    /// and the card's accessibility identifiers carry `partnerAccessibilityKey` instead.
    let partnerTabID = PartnerSplitViewController.fixedPartnerTabID
    /// The one value `partnerTabID` ever has.
    static let fixedPartnerTabID = UUID(uuidString: "5A57E7A6-0000-4000-8000-000000000001")!
    /// What the partner's card is addressed by: `tab-pane.partner`, `tab-pane.close.partner` and the rest. A
    /// name, never a UUID, and the same on every launch (applescript-read-write 1.9); a session's card keeps
    /// its session's id.
    static let partnerAccessibilityKey = "partner"
    /// The tabs that are always there, first, and never close.
    private var fixedTabIDs: Set<UUID> { [partnerTabID] }
    /// The partner's tab content: the Partner and Notifications panes side by side. Internal for tests.
    private(set) var partnerPanes: PartnerPanesViewController?

    /// A reference link in the attention pane was clicked that is not a live or closed session of this
    /// window. The app decides what opening it means.
    public var onOpenReference: (([String: String]) -> Void)?

    private let controller: PartnerController
    /// Internal for tests.
    private(set) var cards: [UUID: (card: TabPaneViewController, source: TabPaneDataSource)] = [:]
    /// The attention item the owner pressed Discuss on and has not replied to yet.
    private var discussionItemID: String?
    private var subscriptions: Set<AnyCancellable> = []
    private var sessionSubscriptions: Set<AnyCancellable> = []
    private var spacingObservers: [UserSettingObserver<Int>] = []
    private var backdropObserver: ThemePaletteObserver?
    /// The window's title, drawn in the title bar over the panes as a project window draws its own.
    private let titleLabel = ThemedLabel(string: "Coding Partner", role: .primaryText, textRole: .heading)
    /// Keeps the title right of the close, minimise and zoom buttons. The title follows the panes'
    /// leading edge, which is the window's own edge whenever the tab cards are not on the left.
    private var titleClearance: NSLayoutConstraint?

    public init(controller: PartnerController) {
        self.controller = controller
        commands = PartnerCommands(controller: controller)
        attention = AttentionPaneViewController(model: AttentionPaneModel(
            store: controller.store,
            retentionDays: { UserSettings.partnerAttentionRetentionDays.value }))
        // The route needs `self`, which does not exist yet: the chat is told where to send afterwards.
        var route: (@MainActor (String) -> Void)?
        chat = PartnerChatViewController(controller: controller) { text in route?(text) }
        super.init(nibName: nil, bundle: nil)
        route = { [weak self] text in self?.sendFromComposer(text) }
        commands.window = { [weak self] in self?.view.window }
        wireAttention()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The Projects window's split view: a divider as wide as the user's gutter, painted as backdrop.
    public override func makeSplitView() -> ThemedSplitView { PaneSplitView() }

    public override func viewDidLoad() {
        super.viewDidLoad()
        configureTabs()
        installTitle()
        let contentItem = NSSplitViewItem(viewController: tabbed)
        contentItem.minimumThickness = 500
        addSplitViewItem(contentItem)
        applySpacing()

        observeTabs()
        syncTabs()
        tabbed.selectTab(id: partnerTabID, on: tabbed.primaryEdge)
    }

    // MARK: - Tabs

    /// One edge of tabs — the primary edge of the app-wide tab positions, which this window follows like
    /// every other tab host — and the Projects window's spacing and backdrop: the same shared setters it
    /// calls. Every tab call goes through `primaryEdge`, so a change to the setting moves the cards with
    /// it (`primaryEdgeDidChange`).
    private func configureTabs() {
        tabbed.delegate = self
        tabbed.keepsTabsOnPrimaryEdge = true
        spacingObservers = PaneSpacing.edgeSettings.values.map { setting in
            UserSettingObserver(setting) { [weak self] _ in self?.applySpacing() }
        }
        backdropObserver = ThemePaletteObserver(host: tabbed.view) { [weak self] palette in
            guard let self else { return }
            self.tabbed.centerBackgroundColor = NSColor(palette.projectPaneBackdrop)
            self.tabbed.centerOutlineColor = NSColor(palette.projectPaneOutline)
            self.view.window?.backgroundColor = NSColor(palette.projectPaneBackdrop)
        }
        let commands = commands
        let partnerPane = PartnerPaneViewController(
            title: "Partner", content: chat, showsCloseButton: false, menuItems: { commands.menuItems() })
        let notificationsPane = PartnerPaneViewController(
            title: "Notifications", content: attention, showsCloseButton: false)
        partnerPane.host = self
        notificationsPane.host = self
        let panes = PartnerPanesViewController(
            partner: partnerPane, notifications: notificationsPane, settings: controller.settings)
        partnerPanes = panes
        addTab(id: partnerTabID, source: PartnerCardSource(controller: controller), content: panes, closable: false)
    }

    /// The tab column runs up behind the title bar; the panes start below it, and the title sits in the
    /// title bar over them, left-aligned with the panes — a project window's integrated title bar.
    private func installTitle() {
        tabbed.sideBarsRunUnderTitlebar = true
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.setAccessibilityIdentifier("partner-window.title")
        let container = tabbed.view
        let titlebar = NSLayoutGuide()
        container.addLayoutGuide(titlebar)
        container.addSubview(titleLabel)
        NSLayoutConstraint.activate([
            titlebar.topAnchor.constraint(equalTo: container.topAnchor),
            titlebar.bottomAnchor.constraint(equalTo: container.safeAreaLayoutGuide.topAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: titlebar.centerYAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: tabbed.centerLeadingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -200)
        ])
        let clearance = titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: container.leadingAnchor)
        clearance.isActive = true
        titleClearance = clearance
    }

    public override func viewDidLayout() {
        super.viewDidLayout()
        updateTitleClearance()
    }

    /// The zoom button's trailing edge in the tab view's coordinates, plus a gap; zero with no window.
    private func updateTitleClearance() {
        guard let clearance = titleClearance,
              let zoom = view.window?.standardWindowButton(.zoomButton), let buttons = zoom.superview else { return }
        let edge = tabbed.view.convert(zoom.frame, from: buttons).maxX
        let wanted = zoom.isHidden ? 0 : ceil(edge) + 12
        if clearance.constant != wanted { clearance.constant = wanted }
    }

    /// The app-wide pane spacing around the window's one pane.
    private func applySpacing() {
        ComposableTabsWindowController.applyPaneSpacing(PaneSpacing.contentInsets, to: tabbed)
    }

    private func addTab(id: UUID, source: TabPaneDataSource, content: NSViewController, closable: Bool,
                        at index: Int? = nil) {
        let card = makeCard(id: id, source: source, closable: closable)
        let tab = MultiTabbedViewController.Tab(id: id, item: .viewController(card), viewController: content)
        let edge = tabbed.primaryEdge
        if let index { tabbed.insertTab(tab, at: index, on: edge) } else { tabbed.addTab(tab, on: edge) }
    }

    /// A session card drawn for the edge the tabs are on, kept with its source in `cards`.
    private func makeCard(id: UUID, source: TabPaneDataSource, closable: Bool) -> TabPaneViewController {
        let card = TabPaneViewController(
            edge: tabbed.primaryEdge, tabID: id,
            accessibilityKey: id == partnerTabID ? Self.partnerAccessibilityKey : nil)
        card.dataSource = source
        card.showsCloseButton = closable
        card.reload()
        cards[id] = (card, source)
        return card
    }

    /// Selects the tab for the session with `sessionID`; nil, or a session no longer open, selects the partner.
    public func select(sessionID: UUID?) {
        loadViewIfNeeded()
        let id = sessionID.flatMap { cards[$0] != nil ? $0 : nil } ?? partnerTabID
        tabbed.selectTab(id: id, on: tabbed.primaryEdge)
    }

    /// Puts `text` in the partner's composer with the cursor at its end, showing the partner first.
    public func prefillComposer(_ text: String) {
        select(sessionID: nil)
        let chatView = chat.chatView
        guard let field = chatView.composerField as? NSTextField else { return }
        field.stringValue = text
        // The send button follows the delegate's text-changed call, which a programmatic set does not make.
        chatView.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
        chatView.focusInput()
        field.currentEditor()?.selectedRange = NSRange(location: (text as NSString).length, length: 0)
    }

    /// Adds a tab for each session that opened and removes the tab of each that closed; when the selected tab
    /// goes, the partner is selected.
    private func syncTabs() {
        let live = controller.sessions.sessions
        let liveIDs = Set(live.map(\.id))
        for id in cards.keys where !fixedTabIDs.contains(id) && !liveIDs.contains(id) {
            // Select the partner first, so the neighbouring session is never mounted for a moment.
            if tabbed.activeTabID == id { tabbed.selectTab(id: partnerTabID, on: tabbed.primaryEdge) }
            tabbed.removeTab(id: id)
            cards[id] = nil
        }
        for (offset, session) in live.enumerated() where cards[session.id] == nil {
            let store = controller.store
            let source = SessionCardSource(session: session) { id in
                do { return try store.review(id: id) } catch {
                    Self.logger.error("Loading review \(id) failed: \(error.localizedDescription)")
                    return nil
                }
            }
            let pane = PartnerPaneViewController(
                title: "Terminal", content: session.viewController, sessionID: session.id)
            pane.host = self
            addTab(id: session.id, source: source, content: pane, closable: true,
                   at: min(offset + fixedTabIDs.count, tabbed.tabs(on: tabbed.primaryEdge).count))
        }
        reloadCards()
    }

    private func reloadCards() {
        for entry in cards.values { entry.card.reload() }
    }

    private func observeTabs() {
        controller.$state
            .sink { [weak self] _ in self?.scheduleSync(sessionsChanged: false) }
            .store(in: &subscriptions)
        controller.sessions.$sessions
            .sink { [weak self] sessions in self?.observe(sessions) }
            .store(in: &subscriptions)
        controller.store.changes
            // Main first: the filter closure is main-actor isolated, and writes arrive from MCP calls off it.
            .receive(on: DispatchQueue.main)
            // A review's state and summary are on its session's card, and the queue is on the partner's.
            .filter { $0 == .sessions || $0 == .reviews }
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.reloadCards() } }
            .store(in: &subscriptions)
        // The partner's card names the provider and model chosen in Settings.
        controller.settings.changes
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.reloadCards() } }
            .store(in: &subscriptions)
    }

    /// A session's state is on its card, so each live session's changes reload the cards too.
    private func observe(_ sessions: [PartnerSession]) {
        sessionSubscriptions = []
        for session in sessions {
            session.$state
                .sink { [weak self] _ in self?.scheduleSync(sessionsChanged: false) }
                .store(in: &sessionSubscriptions)
        }
        scheduleSync(sessionsChanged: true)
    }

    /// `@Published` sends before the value changes, so the tabs are read on the next main-queue turn.
    private func scheduleSync(sessionsChanged: Bool) {
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                if sessionsChanged { self?.syncTabs() } else { self?.reloadCards() }
            }
        }
    }

    // MARK: - Show session

    /// A reference link was clicked. One that names a session selects its tab, or shows a closed session's
    /// final screen; anything else goes to the app.
    private func open(reference: [String: String]) {
        guard let raw = AttentionCard.sessionID(reference), !raw.isEmpty else {
            onOpenReference?(reference)
            return
        }
        if let id = UUID(uuidString: raw), cards[id] == nil, controller.sessions.session(id: id) != nil {
            syncTabs()
        }
        if let id = UUID(uuidString: raw), cards[id] != nil {
            select(sessionID: id)
        } else if let record = storedRecord(id: raw) {
            let pane = PartnerPaneViewController(title: "Final screen",
                                                 content: PartnerFinalScreenViewController(record: record))
            pane.host = self
            tabbed.overlayContentViewController = pane
        } else {
            onOpenReference?(reference)
        }
    }

    private func storedRecord(id: String) -> PartnerStore.SessionRecord? {
        do { return try controller.store.sessions().first { $0.id == id } } catch {
            Self.logger.error("Loading partner sessions failed: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Composer

    /// The owner's reply to the item under discussion: an owner line carrying the item id, so the partner
    /// can close it with `partner_attention_update`.
    static func discussionReply(itemID: String, text: String) -> PartnerInbound {
        let attribution = ChatMessage.Attribution(
            sourceID: PartnerController.attentionSourcePrefix + itemID, context: [], name: "Discuss",
            iconSymbol: "bubble.left.and.bubble.right")
        return .owner(text: "Regarding attention item \(itemID):\n\(text)", attribution: attribution)
    }

    private func sendFromComposer(_ text: String) {
        guard let itemID = discussionItemID else {
            controller.chatSession.send(text)
            return
        }
        discussionItemID = nil
        controller.enqueue(Self.discussionReply(itemID: itemID, text: text))
    }

    // MARK: - Attention

    private func wireAttention() {
        let model = attention.model
        model.onDiscuss = { [weak self] id in self?.discuss(itemID: id) }
        model.onResolved = { [weak self] id in self?.press(.resolved, itemID: id) }
        model.onConfirm = { [weak self] id in self?.press(.confirm, itemID: id) }
        model.onOpenReference = { [weak self] reference in self?.open(reference: reference) }
    }

    private func discuss(itemID: String) {
        do {
            _ = try beginDiscussion(itemID: itemID)
        } catch {
            Self.logger.error("Discuss on \(itemID) failed: \(error.localizedDescription)")
            RefusalFeedback.refuse()
        }
    }

    /// Discuss on `itemID`, for its button and for a script's `begin discussion`: marks the item discussing,
    /// puts its quoted text in the composer and makes the composer's next line the reply to it. Answers the
    /// quoted text; throws, having changed nothing, for an unknown item. Never beeps: the button's caller does.
    func beginDiscussion(itemID: String) throws -> String {
        let quoted = try controller.beginDiscussion(itemID: itemID)
        discussionItemID = itemID
        prefillComposer(quoted)
        return quoted
    }

    /// Resolved or Confirm on `itemID`, for its button and for a script's `resolve` and `confirm`; throws
    /// the controller's refusal, having written nothing.
    func pressButton(_ action: AttentionActionKind, itemID: String) throws {
        try controller.performButton(action, itemID: itemID)
        // A Resolved on the item being discussed settles it: the next composer line is ordinary again.
        if discussionItemID == itemID { discussionItemID = nil }
    }

    /// A reference opened as clicking it would: a session's tab or final screen, else `onOpenReference`.
    func openReference(_ reference: [String: String]) {
        open(reference: reference)
    }

    private func press(_ action: AttentionActionKind, itemID: String) {
        do {
            try pressButton(action, itemID: itemID)
        } catch {
            Self.logger.error("\(action.rawValue) on \(itemID) failed: \(error.localizedDescription)")
            // Nothing was written, so no reload is coming: redraw the card from the store now.
            attention.model.reload()
            RefusalFeedback.refuse()
        }
    }
}

extension PartnerSplitViewController: MultiTabbedViewControllerDelegate {
    /// A card's close closes its session; the partner's card cannot close.
    public func multiTabbedViewController(_ controller: MultiTabbedViewController,
                                          didRequestCloseTab id: UUID, on edge: Edge) {
        guard !fixedTabIDs.contains(id) else { return }
        self.controller.sessions.close(id: id)
    }

    /// The tabs have already moved; each card is drawn for one edge, so each is redrawn for the new one.
    public func multiTabbedViewController(_ controller: MultiTabbedViewController,
                                          primaryEdgeDidChange edge: Edge, from oldEdge: Edge) {
        for (id, entry) in cards {
            let card = makeCard(id: id, source: entry.source, closable: !fixedTabIDs.contains(id))
            tabbed.setTabItem(id: id, item: .viewController(card))
        }
    }
}

extension PartnerSplitViewController: PaneHost {
    public func paneDidRequestClose(_ pane: PaneViewController) {
        if let sessionID = (pane as? PartnerPaneViewController)?.sessionID {
            controller.sessions.close(id: sessionID)
        } else if pane === tabbed.overlayContentViewController {
            tabbed.overlayContentViewController = nil
        }
    }

    public func paneDidRequestZoom(_ pane: PaneViewController) {}
    public func paneDidRequestMinimize(_ pane: PaneViewController, to edge: PaneEdge) {}
    public func paneDidRequestRestore(_ pane: PaneViewController) {}
    public func availableMinimizeEdges(for pane: PaneViewController) -> Set<PaneEdge> { [] }

    /// The partner and Notifications stay; a session, and a final screen, close.
    public func canClose(_ pane: PaneViewController) -> Bool {
        (pane as? PartnerPaneViewController)?.sessionID != nil || pane === tabbed.overlayContentViewController
    }
}

extension PartnerSplitViewController: Loggable {
    public static nonisolated let logger = makeLogger()
}
