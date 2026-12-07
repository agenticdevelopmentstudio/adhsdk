// macOS/Features/AgentChat/AgentChatViewController.swift
import AppKit
import Combine
import AgenticDeveloperHubSDKAgents
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreUI
import AgenticDeveloperHubSDKCoreMacOS

/// A chat window's content: one agent's conversation, with the model it uses.
///
/// ```
/// Notifications Agent — Claude Opus 5.5                              ⚙
/// Model: Default · Claude Opus 5.5             [New Session] [Choose Model…]
/// ┌─ transcript (ChatView) ──────────────────────────────────────────────┐
/// │ …messages, thinking, activity rows with Undo, approval cards…        │
/// └──────────────────────────────────────────────────────────────────────┘
/// Session started 10:41 AM · 2 changes · 1 waiting for approval · 1.2k in · 340 out
/// [ composer                                                     ] [Send]
/// ```
///
/// It opens the agent's newest chat session (never an arrival one), or none,
/// in which case the first send creates one (`LazyAgentChatSession`). Every
/// read and write goes through the `AgentClient`; the host gives only the
/// client, the agent, the texts and what the ⚙ button does. The status and
/// model texts are pure (`AgentChatStatusText`, `AgentChatModelText`); the
/// row actions, New Session and Choose Model… are in
/// `AgentChatViewController+Actions.swift`.
///
/// Recipe: `cookbook/ai/agents/agent-chat-window`.
@MainActor
public final class AgentChatViewController: NSViewController {

    let client: AgentClient
    public let agentId: String
    /// The window title before the model, `Notifications Agent`.
    public let baseTitle: String
    let emptyState: ChatEmptyState
    /// The caller name Undo sends.
    let caller: String
    let onOpenSettings: () -> Void

    let configBar = AgentChatConfigBarView()
    private let chatContainer = NSView()
    private let spinner = NSProgressIndicator()

    /// The session shown, its view model and its view; nil until the sessions are listed.
    var session: LazyAgentChatSession?
    var viewModel: AIChatViewModel?
    var chatView: ChatView?
    private var viewModelObservers: Set<AnyCancellable> = []

    /// The agent and the registry as last read; nil before the read or after a failed one.
    var agent: AgentDefinition?
    var entries: [ModelEntry]?
    var modelText: AgentChatModelText = .unknown
    var modelLoadGeneration = 0

    /// Rows whose Undo, Approve or Deny request is running.
    var runningRows: Set<ChatMessage.ID> = []
    var isCreatingSession = false
    /// Text `send(_:)` was given before a session was shown; sent once one is.
    private var pendingSend: String?
    var modelPopover: NSPopover?
    private var settingsAccessory: NSTitlebarAccessoryViewController?
    private var openTask: Task<Void, Never>?

    /// - Parameters:
    ///   - title: the window title before the model, `Notifications Agent`.
    ///   - emptyState: what the transcript shows with no messages.
    ///   - caller: the caller name Undo sends.
    ///   - onOpenSettings: what the title bar's ⚙ button does.
    public init(
        client: AgentClient, agentId: String, title: String, emptyState: ChatEmptyState,
        caller: String = "Agent Chat", onOpenSettings: @escaping () -> Void
    ) {
        self.client = client
        self.agentId = agentId
        self.baseTitle = title
        self.emptyState = emptyState
        self.caller = caller
        self.onOpenSettings = onOpenSettings
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    isolated deinit {
        openTask?.cancel()
        session?.close()
    }

    // MARK: - Lifecycle

    public override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 640, height: 560))
        chatContainer.translatesAutoresizingMaskIntoConstraints = false
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isIndeterminate = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            spinner.widthAnchor.constraint(equalToConstant: 12),
            spinner.heightAnchor.constraint(equalToConstant: 12)
        ])
        configBar.onNewSession = { [weak self] in
            Task { await self?.startNewSession() }
        }
        configBar.onChooseModel = { [weak self] button in self?.showModelChoice(from: button) }
        root.addSubview(configBar)
        root.addSubview(chatContainer)
        NSLayoutConstraint.activate([
            configBar.topAnchor.constraint(equalTo: root.topAnchor),
            configBar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            configBar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            chatContainer.topAnchor.constraint(equalTo: configBar.bottomAnchor),
            chatContainer.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            chatContainer.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            chatContainer.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])
        view = root
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        openTask = Task { [weak self] in await self?.openSession() }
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        addSettingsAccessory()
        Task { await reloadModel() }
    }

    // MARK: - Session

    /// Lists the agent's sessions and shows the newest chat one, or a lazy
    /// session when there is none (or the list cannot be read).
    func openSession() async {
        let sessions = (try? await client.sessions(agent: agentId)) ?? []
        guard !Task.isCancelled, session == nil else { return }
        let opening = LazyAgentChatSession.openingSession(in: sessions, agent: agentId)
        show(LazyAgentChatSession(client: client, agentId: agentId, sessionId: opening?.id))
    }

    /// Closes the session shown and shows `newSession` in a new chat view.
    func show(_ newSession: LazyAgentChatSession) {
        session?.close()
        chatView?.removeFromSuperview()
        viewModelObservers = []

        let model = AIChatViewModel(session: newSession)
        let view = ChatView(viewModel: model)
        view.emptyState = emptyState
        view.isInterruptEnabled = true
        view.rowActions = rowActions()
        view.translatesAutoresizingMaskIntoConstraints = false
        chatContainer.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: chatContainer.topAnchor),
            view.leadingAnchor.constraint(equalTo: chatContainer.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: chatContainer.trailingAnchor),
            view.bottomAnchor.constraint(equalTo: chatContainer.bottomAnchor)
        ])
        session = newSession
        viewModel = model
        chatView = view
        runningRows = []
        if let text = pendingSend {
            pendingSend = nil
            model.sendMessage(text)
        }

        // On the main queue, after the published value has landed.
        model.$sessionStatus.combineLatest(model.$state, model.$usage)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateStatus() }
            .store(in: &viewModelObservers)
        updateStatus()
    }

    /// Shows a fresh, empty session in place of the one shown. Like a window
    /// with no chat session yet, it creates nothing until the first send.
    public func showNewSession() {
        loadViewIfNeeded()
        show(LazyAgentChatSession(client: client, agentId: agentId, sessionId: nil))
    }

    /// Reads the session shown and the agent's model again: what a host calls
    /// when its transport reconnected, since envelopes sent while it was down
    /// were lost (a finished turn, an approval answered elsewhere).
    public func reload() {
        Task { [weak self] in
            await self?.session?.reload()
            await self?.reloadModel()
        }
    }

    /// Sends `text` as if typed into the composer: through the session shown,
    /// or through the first one shown when the sessions are still being listed.
    public func send(_ text: String) {
        loadViewIfNeeded()
        guard let viewModel else {
            pendingSend = text
            return
        }
        viewModel.sendMessage(text)
    }

    /// The status row's text, as the view model stands now.
    var statusText: String? {
        guard let viewModel else { return nil }
        var status = viewModel.sessionStatus
        status?.usage = viewModel.usage
        return AgentChatStatusText.text(status: status, isResponding: viewModel.isResponding)
    }

    private func updateStatus() {
        guard let viewModel, let chatView else { return }
        let working = viewModel.isResponding || (viewModel.sessionStatus?.isWorking ?? false)
        if working { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        chatView.setStatus(statusText, icon: working ? spinner : nil)
    }

    // MARK: - Model

    /// Shows `text` in the config bar and the title.
    func showModel(_ text: AgentChatModelText) {
        modelText = text
        configBar.show(text)
        title = text.windowTitle(baseTitle)
    }

    // MARK: - Title bar

    private func addSettingsAccessory() {
        guard settingsAccessory == nil, let window = view.window else { return }
        let image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: AgentChatStrings.settings)
            ?? NSImage()
        let button = NSButton(image: image, target: self, action: #selector(openSettings(_:)))
        button.isBordered = false
        button.toolTip = AgentChatStrings.settings
        button.setAccessibilityLabel(AgentChatStrings.settings)
        button.setAccessibilityIdentifier("agent-chat.settings")
        button.frame = NSRect(x: 0, y: 0, width: 32, height: 24)
        let accessory = NSTitlebarAccessoryViewController()
        accessory.layoutAttribute = .trailing
        accessory.view = button
        window.addTitlebarAccessoryViewController(accessory)
        settingsAccessory = accessory
    }

    @objc private func openSettings(_ sender: Any?) { onOpenSettings() }
}
