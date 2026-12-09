import AppKit
import AgenticDeveloperHubSDKCore

/// An AI Chat window, as Cocoa Scripting sees it.
///
/// Holds the controller weakly, as `ScriptableFileBrowserWindow` does: a
/// closed chat answers empty values and no messages. `provider` and `model`
/// are set through the coordinator's collection, which checks them against
/// the providers and their models.
@MainActor
@objc(ScriptableChatWindow)
public final class ScriptableChatWindow: NSObject {

    public weak var controller: AIChatWindowController?

    public init(controller: AIChatWindowController) {
        self.controller = controller
        super.init()
    }

    /// The chat's own id (`AIChatWindowController.scriptingID`), never reused.
    @objc var uniqueID: String { controller?.scriptingID ?? "" }

    @objc var name: String { controller?.windowTitle ?? "" }

    /// Where the conversation is: `connecting`, `ready`, `responding`,
    /// `failed` or `closed`, and `unconfigured` when there is no AI provider
    /// to talk to.
    @objc var chatState: String {
        guard let controller else { return "closed" }
        guard let viewModel = controller.chatViewModel else {
            return controller.selection == nil ? "unconfigured" : "connecting"
        }
        switch viewModel.state {
        case .connecting: return "connecting"
        case .ready: return "ready"
        case .responding: return "responding"
        case .failed: return "failed"
        case .closed: return "closed"
        }
    }

    /// What went wrong when `state` is `failed`; empty otherwise.
    @objc var chatFailure: String {
        if case .failed(let error) = controller?.chatViewModel?.state { return error.message }
        return ""
    }

    /// The name of the AI provider the chat talks to; empty when none.
    @objc var chatProvider: String { controller?.selection?.configuration.name ?? "" }

    /// The model the chat's next message goes to; empty when none.
    @objc var chatModel: String { controller?.selection?.model ?? "" }

    /// The transcript, oldest first.
    @objc var chatMessages: [ScriptableChatMessage] {
        (controller?.chatViewModel?.messages ?? []).map { ScriptableChatMessage(message: $0, window: self) }
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: AIChatCoordinator.scriptingKey) { self.uniqueID }
    }
}

/// One message of a chat window's transcript, as it read when it was asked
/// for: who said it and what.
@MainActor
@objc(ScriptableChatMessage)
public final class ScriptableChatMessage: NSObject {

    private let message: ChatMessage
    private let window: ScriptableChatWindow

    init(message: ChatMessage, window: ScriptableChatWindow) {
        self.message = message
        self.window = window
        super.init()
    }

    @objc var uniqueID: String { message.id }

    /// `user`, `assistant`, … — the role as `get messages` spells it.
    @objc var chatRole: String { message.role.scriptingLabel }

    @objc var text: String { message.text }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        containedElementSpecifier(
            key: AIChatCoordinator.messagesKey,
            container: { self.window },
            uniqueID: { self.uniqueID })
    }
}
