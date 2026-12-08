import AppKit
import AgenticDeveloperHubSDKCore

extension MainActorScriptCommandBase {
    @MainActor
    fileprivate var aiChat: AIChatCoordinator? {
        requireFeature(AIChatCoordinator.self, unavailable: "AI Chat is not available.")
    }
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
        // Say what the fix is rather than build a chat that has nothing to talk to.
        guard !AIProviderConfigStore.backing.configurations.isEmpty else {
            scriptErrorNumber = errOSACantAssign
            scriptErrorString = "No AI connection is configured. Add one in Settings, under AI Providers."
            return nil
        }
        let createdChat = aiChat.windows.isEmpty
        aiChat.ensureWindow()
        guard let viewModel = aiChat.viewModel else {
            // Never leave behind a hidden chat this command made and cannot use.
            if createdChat { aiChat.windowController?.close() }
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
        guard let viewModel = aiChat.viewModel else { return [] }
        return viewModel.messages.map { "\($0.role.scriptingLabel): \($0.text)" }
    }
}

@objc(ClearChatCommand)
public final class ClearChatCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        aiChat?.viewModel?.clearHistory()
        return nil
    }
}
