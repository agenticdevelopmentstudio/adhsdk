import AppKit
import OSLog
import AIPluginKit
import AgenticDeveloperHubSDKCore

/// Owns the AI Chat windows. "New AI Chat…" opens a new ``AIChatWindowController``
/// every time — each its own conversation, with its own provider and model chosen
/// in the window. Lazy: nothing is built until a chat is asked for.
///
/// The chat is the toolkit's, end to end: the coordinator needs only the plugin
/// manager the providers live in and, optionally, the host's tools.
@MainActor
public final class AIChatCoordinator: AppFeature {

    /// The windows scripts name (`open window`, `close window`, `list windows`):
    /// every chat window, as `chat`.
    public override var scriptWindows: [ScriptWindow] {
        [.kind("chat",
               windows: { [weak self] in self?.windows.compactMap(\.window) ?? [] },
               open: { [weak self] in self?.newChat() })]
    }

    private let pluginManager: AIPluginManager
    private let toolSource: (any ChatToolSource)?
    /// Every chat window still open, oldest first.
    public private(set) var windows: [AIChatWindowController] = []

    /// The ids this feature's actions answer to. One command, two menu items:
    /// the AI menu entry and the status-item entry are the same action, and the
    /// registry is what lets them say so instead of each holding its own copy
    /// of the closure (`dry`).
    public enum CommandID {
        public static let newChat = "aichat.action.newChat"
    }

    /// - Parameters:
    ///   - toolSource: tools every chat may call (the host's browser tools, say);
    ///     nil for plain chats.
    ///   - commandRegistry: See `ProjectsCoordinator.init` — required, so a
    ///     dropped registry is a compile error rather than a palette that
    ///     silently lost this feature.
    public init(
        pluginManager: AIPluginManager,
        toolSource: (any ChatToolSource)? = nil,
        commandRegistry registry: CommandRegistry
    ) {
        self.pluginManager = pluginManager
        self.toolSource = toolSource
        super.init()

        registry.register(AppCommand(
            id: CommandID.newChat,
            title: "New AI Chat…",
            category: "AI Chat",
            run: { [weak self] in self?.newChat() }
        ))

        self.menuContributions = [
            MenuContribution(
                slot: .ai,
                title: "New AI Chat…",
                commandID: CommandID.newChat,
                registry: registry,
                order: 30,
                key: "3"
            ),
            MenuContribution(
                slot: .statusItem(section: 1),
                title: "New AI Chat…",
                commandID: CommandID.newChat,
                registry: registry,
                order: 20
            )
        ]

        self.scriptingKeys.insert("scriptingAIChatVisible")
        self.scriptingKeys.insert("scriptingChatViewModel")
    }

    // MARK: - Public API

    /// Opens a new chat window, in front of any already open, and returns it.
    @discardableResult
    public func newChat() -> AIChatWindowController {
        let controller = makeWindow()
        controller.showWindow()
        return controller
    }

    /// Shows the chat in front (or the newest one), opening a new chat when none
    /// is open.
    public func showWindow() {
        if let existing = windowController {
            existing.showWindow()
        } else {
            newChat()
        }
    }

    /// The chat window scripting and the app's "open chat" hooks act on: the key
    /// one if a chat is key, else the newest open one.
    public var windowController: AIChatWindowController? {
        windows.first { $0.window?.isKeyWindow == true } ?? windows.last
    }

    /// The transcript of ``windowController``.
    public var viewModel: AIChatViewModel? { windowController?.chatViewModel }

    /// Idempotent — makes sure there is a chat (built, not shown) so scripting can
    /// read `viewModel` before any window has been opened.
    public func ensureWindow() {
        guard windows.isEmpty else { return }
        // The session is built when the view loads, which showing the window
        // would do; nothing shows this one, so load it here or `viewModel` stays
        // nil.
        makeWindow().loadContent()
    }

    private func makeWindow() -> AIChatWindowController {
        let used = Set(windows.map(\.index))
        let index = (1...).first { !used.contains($0) } ?? windows.count + 1
        let controller = AIChatWindowController(
            pluginManager: pluginManager, toolSource: toolSource, index: index)
        controller.onClose = { [weak self] closed in
            self?.windows.removeAll { $0 === closed }
        }
        windows.append(controller)
        return controller
    }

    public override func value(forScriptingKey key: String) -> Any? {
        switch key {
        case "scriptingAIChatVisible":
            return windows.contains { $0.isVisible }
        case "scriptingChatViewModel":
            return viewModel
        default:
            return nil
        }
    }

    public override func setValue(_ value: Any?, forScriptingKey key: String) {
        switch key {
        case "scriptingAIChatVisible":
            if (value as? Bool) == true {
                showWindow()
            } else if (value as? Bool) == false {
                // Closed, as `hide chat` does, and every one: a chat only
                // ordered out keeps its session and nothing can reach it again.
                // A copy, because each close takes its window out of `windows`.
                for controller in Array(windows) { controller.close() }
            }
        default:
            break
        }
    }

    // MARK: - Scripting

    /// The `application` element key for chat windows.
    public nonisolated static let scriptingKey = "chatWindows"
    /// A chat window's element key for its messages.
    public nonisolated static let messagesKey = "chatMessages"

    /// The chat window `id` names, while it is open.
    public func scriptableWindow(uniqueID id: String) -> ScriptableChatWindow? {
        windows.first { $0.scriptingID == id }.map(ScriptableChatWindow.init(controller:))
    }

    /// The chat window `send message`, `get messages`, `clear messages` and
    /// `interrupt chat` act on without an `in`: the key one, else the newest.
    public var frontScriptableWindow: ScriptableChatWindow? {
        windowController.map(ScriptableChatWindow.init(controller:))
    }

    public override func registerScripting(with router: ScriptingRouter) {
        let className = "chat window"
        func controller(_ element: AnyObject) throws -> AIChatWindowController {
            guard let controller = (element as? ScriptableChatWindow)?.controller else {
                throw ScriptingError.failed(class: className, operation: "changed", reason: "it has closed.")
            }
            return controller
        }
        router.register(ScriptableElementCollection(
            key: Self.scriptingKey, className: className,
            elements: { [weak self] in (self?.windows ?? []).map(ScriptableChatWindow.init(controller:)) },
            lookup: { [weak self] in self?.scriptableWindow(uniqueID: $0) },
            make: { [weak self] properties in
                guard let self else { throw ScriptingError.unsupported(class: className, operation: "make") }
                // Resolve the provider before anything opens, so a refused
                // name leaves no window behind.
                let configuration = try (properties["chatProvider"] as? String).map {
                    try AIProviderScripting.configuration(named: $0, className: className)
                }
                let controller = self.newChat()
                do {
                    if let configuration { controller.select(configuration: configuration) }
                    if let model = properties["chatModel"] as? String {
                        try self.chooseModel(model, in: controller, className: className)
                    }
                } catch {
                    controller.close()
                    throw error
                }
                return ScriptableChatWindow(controller: controller)
            },
            delete: { element in
                try controller(element).close()
            },
            properties: ["uniqueID", "name", "chatState", "chatFailure"].map { ScriptableProperty.readOnly($0) } + [
                // Another provider starts a fresh transcript, as choosing it
                // in the window's pop-up does; it is not stored as anyone's
                // default.
                .readWrite("chatProvider", as: String.self, apply: { element, value in
                    let controller = try controller(element)
                    let configuration = try AIProviderScripting.configuration(
                        named: value as? String ?? "", className: className)
                    guard configuration.id != controller.selection?.configuration.id else { return }
                    controller.select(configuration: configuration)
                }),
                // Stored against the provider, as the window's Model chooser
                // does, because that is the model the next turn goes to.
                .readWrite("chatModel", as: String.self, apply: { [weak self] element, value in
                    try self?.chooseModel(value as? String ?? "", in: try controller(element), className: className)
                })
            ]))
    }

    /// Checks `model` against the chat's provider and chooses it; nothing
    /// changes when it is already the chat's model.
    private func chooseModel(_ model: String, in controller: AIChatWindowController, className: String) throws {
        guard let selection = controller.selection else {
            throw ScriptingError.failed(
                class: className, operation: "changed", reason: "it has no AI provider to choose a model of.")
        }
        let config = selection.configuration
        let template = try AIProviderScripting.template(of: config, pluginManager: pluginManager, className: className)
        let resolved = try AIProviderScripting.resolveModel(
            model, config: config, template: template, pluginManager: pluginManager, className: className)
        guard resolved != selection.model else { return }
        controller.chooseModel(resolved)
    }
}

extension AIChatCoordinator: Loggable {
    public static nonisolated let logger = makeLogger()
}
