import AppKit
import AgenticDeveloperHubSDKCore

extension MainActorScriptCommandBase {
    @MainActor
    fileprivate var aiChat: AIChatCoordinator? {
        requireFeature(AIChatCoordinator.self, unavailable: "AI Chat is not available.")
    }

    /// The chat window a command's `in` argument names (a chat window or its
    /// id), or `.front` when it names none. `.missing`, with the command's
    /// error set, when it names a chat that is not open.
    @MainActor
    fileprivate func namedChat(_ aiChat: AIChatCoordinator) -> NamedChat {
        var reference = ScriptDescriptorValue.decode(evaluatedArguments?["Window"])
        if let specifier = reference as? NSScriptObjectSpecifier {
            reference = specifier.objectsByEvaluatingSpecifier
                ?? (specifier as? NSUniqueIDSpecifier)?.uniqueID
        }
        let controller: AIChatWindowController?
        switch reference {
        case nil, is NSNull: return .front
        case let found as ScriptableChatWindow: controller = found.controller
        case let id as String: controller = aiChat.scriptableWindow(uniqueID: id)?.controller
        default: controller = nil
        }
        guard let controller else {
            scriptErrorNumber = Int(errAENoSuchObject)
            scriptErrorString = "No such chat window is open."
            return .missing
        }
        return .window(controller)
    }
}

private enum NamedChat {
    case front
    case window(AIChatWindowController)
    case missing
}

@objc(ShowAIChatCommand)
public final class ShowAIChatCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        aiChat?.showWindow()
        return nil
    }
}

@objc(HideAIChatCommand)
public final class HideAIChatCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        // Close, not order out: a chat that is only hidden keeps its session and
        // its ai-chat-N slot, and no command or menu can reach it again.
        aiChat?.windowController?.close()
        return nil
    }
}

@objc(SendChatMessageCommand)
public final class SendChatMessageCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        guard let text = directParameter as? String,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            scriptErrorNumber = errOSACantAssign
            scriptErrorString = "Message text is required."
            return nil
        }
        guard let aiChat else { return nil }
        let viewModel: AIChatViewModel?
        switch namedChat(aiChat) {
        case .missing:
            return nil
        case .window(let controller):
            guard controller.selection != nil else {
                scriptErrorNumber = errOSACantAssign
                scriptErrorString = "The chat window has no AI provider. Set its provider first."
                return nil
            }
            controller.loadContent()
            viewModel = controller.chatViewModel
        case .front:
            // Say what the fix is rather than build a chat that has nothing to talk to.
            guard !AIProviderConfigStore.backing.configurations.isEmpty else {
                scriptErrorNumber = errOSACantAssign
                scriptErrorString = "No AI connection is configured. Add one in Settings, under AI Providers."
                return nil
            }
            let createdChat = aiChat.windows.isEmpty
            aiChat.ensureWindow()
            viewModel = aiChat.viewModel
            // Never leave behind a hidden chat this command made and cannot use.
            if viewModel == nil, createdChat { aiChat.windowController?.close() }
        }
        guard let viewModel else {
            scriptErrorNumber = errOSACantAssign
            scriptErrorString = "Could not create chat view model."
            return nil
        }
        viewModel.sendMessage(text)
        return viewModel.messages.count
    }
}

@objc(GetChatMessagesCommand)
public final class GetChatMessagesCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        guard let aiChat else { return nil }
        let viewModel: AIChatViewModel?
        switch namedChat(aiChat) {
        case .missing: return nil
        case .window(let controller): viewModel = controller.chatViewModel
        case .front: viewModel = aiChat.viewModel
        }
        guard let viewModel else { return [String]() }
        return viewModel.messages.map { "\($0.role.scriptingLabel): \($0.text)" }
    }
}

@objc(ClearChatCommand)
public final class ClearChatCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        guard let aiChat else { return nil }
        switch namedChat(aiChat) {
        case .missing: break
        case .window(let controller): controller.chatViewModel?.clearHistory()
        case .front: aiChat.viewModel?.clearHistory()
        }
        return nil
    }
}

/// `interrupt chat`: stops the reply under way, as the chat's Stop button
/// does. Nothing happens when no reply is.
@objc(InterruptChatCommand)
public final class InterruptChatCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        guard let aiChat else { return nil }
        switch namedChat(aiChat) {
        case .missing: break
        case .window(let controller): controller.chatViewModel?.interrupt()
        case .front: aiChat.viewModel?.interrupt()
        }
        return nil
    }
}
