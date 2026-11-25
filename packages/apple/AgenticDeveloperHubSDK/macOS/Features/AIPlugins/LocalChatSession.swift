// macOS/Features/AIPlugins/LocalChatSession.swift
import Foundation
import Synchronization
import AgenticDeveloperHubSDKCore
import AIPluginKit

/// A `ChatSession` that runs turns through an `AIPlugin`. Owns conversation
/// history (plugins are stateless), builds an `AIChatContext` per turn, drives
/// an injected event-stream factory (default: `PluginTransport.run`), and emits
/// `ChatEvent`s. If a `ChatToolSource` is supplied it runs a tool loop.
public final class LocalChatSession: ChatSession, @unchecked Sendable {

    /// Injection seam for the transport, so turn logic is testable without I/O.
    public typealias EventStreamFactory =
        @Sendable (AIRequestSpec, any AIPlugin) -> AsyncThrowingStream<AIStreamEvent, Error>

    private let resolvePlugin: @Sendable () async throws -> (any AIPlugin)?
    private let makeContext: @Sendable ([AIChatMessage]) async -> AIChatContext
    private let eventStreamFactory: EventStreamFactory
    /// The tools this session offers, and who it names as the caller of each.
    public let toolSource: (any ChatToolSource)?
    public let toolCaller: String?

    private let lock = NSLock()
    private var continuation: AsyncStream<ChatEvent>.Continuation?
    private var history: [AIChatMessage] = []
    private var liveTurn: Task<Void, Never>?
    /// Guards concurrent-send: true while a turn task is active.
    /// Uses `Synchronization.Mutex` so `withLock` is safe from async contexts.
    private let turnActiveMutex = Mutex(false)

    private static let maxToolIterations = 8

    public init(
        resolvePlugin: @escaping @Sendable () async throws -> (any AIPlugin)?,
        makeContext: @escaping @Sendable ([AIChatMessage]) async -> AIChatContext,
        eventStreamFactory: @escaping EventStreamFactory = { PluginTransport.run(spec: $0, plugin: $1) },
        toolSource: (any ChatToolSource)? = nil,
        toolCaller: String? = nil
    ) {
        self.resolvePlugin = resolvePlugin
        self.makeContext = makeContext
        self.eventStreamFactory = eventStreamFactory
        self.toolSource = toolSource
        self.toolCaller = toolCaller
    }

    public func events() -> AsyncStream<ChatEvent> {
        AsyncStream { cont in
            lock.lock(); self.continuation = cont; lock.unlock()
            cont.yield(.stateChanged(.ready))
            cont.onTermination = { [weak self] _ in self?.liveTurn?.cancel() }
        }
    }

    public func send(_ text: String) {
        let busy = turnActiveMutex.withLock { state -> Bool in
            if state { return true }
            state = true
            return false
        }
        guard !busy else { return }
        liveTurn = Task { [weak self] in await self?.runTurn(userText: text) }
    }

    public func interrupt() {
        liveTurn?.cancel()
        turnActiveMutex.withLock { $0 = false }
    }

    public func clear() {
        lock.lock(); history.removeAll(); lock.unlock()
    }

    public func close() {
        liveTurn?.cancel()
        turnActiveMutex.withLock { $0 = false }
        emit(.stateChanged(.closed))
        withLock { continuation }?.finish()
    }

    // MARK: - Turn

    private func runTurn(userText: String) async {
        emit(.userMessage(ChatMessage(role: .user, text: userText)))
        appendHistory(AIChatMessage(role: .user, content: userText))
        emit(.stateChanged(.responding))

        // nil is "nothing chosen"; a throw is a chosen provider that would not
        // load, and saying "configure one" under its name would be wrong.
        let resolved: (any AIPlugin)?
        do {
            resolved = try await resolvePlugin()
        } catch {
            let message = "Could not load the AI provider: \(error.localizedDescription)"
            emit(.turnFailed(ChatError(message: message, isRetryable: false)))
            endTurn()
            return
        }
        guard let plugin = resolved else {
            emit(.turnFailed(ChatError(message: "No AI provider is configured.", isRetryable: false)))
            endTurn()
            return
        }

        let assistantID = UUID().uuidString
        var responseOpened = false

        do {
            for _ in 0..<Self.maxToolIterations {
                let toolDefs = await toolSource?.toolDefinitions() ?? []
                let context = await makeContext(snapshotHistory()).withTools(toolDefs)
                let spec = try plugin.buildRequest(context)

                var turnText = ""
                var pendingTools: [(id: String, name: String, args: Data)] = []

                for try await event in eventStreamFactory(spec, plugin) {
                    if Task.isCancelled { break }
                    switch event {
                    case .textDelta(let chunk):
                        if !responseOpened {
                            emit(.responseStarted(messageID: assistantID))
                            responseOpened = true
                        }
                        turnText += chunk
                        emit(.responseDelta(messageID: assistantID, text: chunk))
                    case .toolUse(let id, let name, let args):
                        pendingTools.append((id, name, args))
                        emit(.toolCall(messageID: assistantID, name: name, phase: .started))
                    case .end, .thinkingDelta, .usage:
                        continue
                    }
                }

                if !turnText.isEmpty {
                    appendHistory(AIChatMessage(role: .assistant, content: turnText))
                }

                if pendingTools.isEmpty || toolSource == nil { break }

                for use in pendingTools {
                    appendHistory(AIChatMessage(
                        role: .toolUse,
                        content: "",
                        toolUseId: use.id,
                        toolName: use.name,
                        toolArgumentsJSON: use.args
                    ))
                    let result = await toolSource!.callTool(name: use.name, argumentsJSON: use.args, caller: toolCaller)
                    appendHistory(AIChatMessage(
                        role: .toolResult,
                        content: Self.historyContent(ofToolResult: result.content),
                        toolUseId: use.id,
                        toolIsError: result.isError
                    ))
                    emit(.toolCall(messageID: assistantID, name: use.name, phase: .completed))
                }
            }
            if responseOpened { emit(.responseFinished(messageID: assistantID, stopReason: nil)) }
            endTurn()
        } catch {
            emit(.turnFailed(ChatError(from: error, isRetryable: true)))
            endTurn()
        }
    }

    /// Ends a turn: clears the busy flag, THEN says `.ready`. The order is the
    /// contract — a consumer that answers `.ready` with `send` (the chat
    /// bridge drains its queue that way) must find the session accepting.
    /// Emitting first let that send land while the flag was still set, and the
    /// busy guard dropped it without a trace.
    private func endTurn() {
        turnActiveMutex.withLock { $0 = false }
        emit(.stateChanged(.ready))
    }

    // MARK: - Helpers

    /// What an image tool result reads as in history. The plugins carry text
    /// only, so a `data:image/...` URL would reach the model as a megabyte of
    /// base64 it cannot see; it is recorded as this sentence instead.
    static let imageToolResultPlaceholder = "screenshot taken (image not shown to text-only models)"

    static func historyContent(ofToolResult content: String) -> String {
        content.hasPrefix("data:image/") ? imageToolResultPlaceholder : content
    }

    private func emit(_ event: ChatEvent) {
        let (continuation, hook) = withLock { (self.continuation, _emitHook) }
        hook?(event)
        continuation?.yield(event)
    }

    /// Test seam: called synchronously with each event as it is emitted, on
    /// the emitting task, so a test can see the session's state at that exact
    /// moment, which a stream consumer (always a hop later) cannot.
    var emitHook: (@Sendable (ChatEvent) -> Void)? {
        get { withLock { _emitHook } }
        set { withLock { _emitHook = newValue } }
    }
    private var _emitHook: (@Sendable (ChatEvent) -> Void)?

    /// Whether a turn holds the busy flag (what `send` checks).
    var isTurnActive: Bool { turnActiveMutex.withLock { $0 } }
    private func appendHistory(_ msg: AIChatMessage) { lock.lock(); history.append(msg); lock.unlock() }
    private func snapshotHistory() -> [AIChatMessage] { lock.lock(); defer { lock.unlock() }; return history }
    private func withLock<T>(_ body: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return body() }
}

private extension AIChatContext {
    /// Returns a copy with `tools` replaced by the given definitions.
    /// `makeContext` is the one place that knows `AIChatContext`'s shape;
    /// this helper lets the tool loop vary the tool list per turn.
    func withTools(_ defs: [ToolDefinition]) -> AIChatContext {
        AIChatContext(
            messages: messages,
            model: model,
            systemPrompt: systemPrompt,
            maxTokens: maxTokens,
            tools: defs.map {
                AIToolSpec(name: $0.name, description: $0.description, parametersJSONSchema: $0.parametersJSONSchema)
            },
            thinkingBudgetTokens: thinkingBudgetTokens,
            config: config
        )
    }
}
