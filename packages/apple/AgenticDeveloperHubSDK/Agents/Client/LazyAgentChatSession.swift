// Agents/Client/LazyAgentChatSession.swift
import Foundation
import Synchronization
import AgenticDeveloperHubSDKCore

/// The `ChatSession` a chat window opens on: an existing agent session, or
/// none yet, in which case the first send creates one titled `Chat` and the
/// window never leaves an empty session behind just by being opened.
///
/// Once it has an `AgentChatSession` it forwards everything to it. Before
/// that it reports an empty, ready transcript; the first send reports
/// responding at once, creates the session, subscribes to it, waits for its
/// transcript and only then sends the text, so the user's message and the
/// turn arrive in order. A failed create posts an error row offering Retry.
///
/// Recipe: `cookbook/ai/agents/agent-chat-window`.
public final class LazyAgentChatSession: ChatSession {

    /// The title of a session the first send creates.
    public static let sessionTitle = "Chat"

    private let client: AgentClient
    private let agentId: String
    private let makeSession: @Sendable (AgentClient, UUID) -> AgentChatSession
    private let core = Mutex(Core())

    /// - Parameters:
    ///   - sessionId: the session to open, or nil to create one on the first send.
    public convenience init(client: AgentClient, agentId: String, sessionId: UUID?) {
        self.init(client: client, agentId: agentId, sessionId: sessionId) { client, id in
            AgentChatSession(client: client, sessionId: id)
        }
    }

    init(
        client: AgentClient, agentId: String, sessionId: UUID?,
        makeSession: @escaping @Sendable (AgentClient, UUID) -> AgentChatSession
    ) {
        self.client = client
        self.agentId = agentId
        self.makeSession = makeSession
        if let sessionId {
            let inner = makeSession(client, sessionId)
            core.withLock { $0.inner = inner }
        }
    }

    deinit {
        let inner = core.withLock { core -> AgentChatSession? in
            core.shutDown()
            return core.inner
        }
        inner?.close()
    }

    /// The agent session, once there is one.
    public var sessionId: UUID? { core.withLock { $0.inner?.sessionId } }

    /// The newest session of `agent` that an arrival turn did not open, by
    /// `updatedAt`: the one a chat window or `rooster agent chat` resumes.
    public static func openingSession(in sessions: [AgentSessionInfo], agent: String) -> AgentSessionInfo? {
        sessions.filter { $0.agentId == agent && !$0.isArrival }.max { $0.updatedAt < $1.updatedAt }
    }

    // MARK: - ChatSession

    public func events() -> AsyncStream<ChatEvent> {
        let (stream, continuation) = AsyncStream<ChatEvent>.makeStream()
        let inner = core.withLock { core -> AgentChatSession? in
            guard !core.closed else {
                continuation.finish()
                return nil
            }
            core.continuation?.finish()
            core.forward?.cancel()
            core.forward = nil
            core.generation += 1
            core.continuation = continuation
            let generation = core.generation
            // Never inline: a stream finished under the lock calls this at once.
            continuation.onTermination = { [weak self] _ in
                Task { self?.subscriberEnded(generation) }
            }
            if core.inner == nil {
                continuation.yield(.transcriptLoaded([]))
                continuation.yield(.stateChanged(core.creating ? .responding : .ready))
            }
            return core.inner
        }
        if let inner { forward(inner, then: nil) }
        return stream
    }

    public func send(_ text: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        enum Step { case forward(AgentChatSession), create, ignore }
        let step = core.withLock { core -> Step in
            if core.closed || core.creating { return .ignore }
            if let inner = core.inner { return .forward(inner) }
            core.creating = true
            core.continuation?.yield(.stateChanged(.responding))
            return .create
        }
        switch step {
        case .forward(let inner): inner.send(text)
        case .ignore: return
        case .create:
            Task { [client, agentId, weak self] in
                do {
                    let info = try await client.createSession(agent: agentId, title: Self.sessionTitle)
                    self?.created(info.id, firstText: text)
                } catch {
                    self?.createFailed(error, text: text)
                }
            }
        }
    }

    public func interrupt() {
        core.withLock { $0.inner }?.interrupt()
    }

    public func close() {
        let inner = core.withLock { core -> AgentChatSession? in
            guard !core.closed else { return nil }
            core.continuation?.yield(.stateChanged(.closed))
            core.shutDown()
            return core.inner
        }
        inner?.close()
    }

    /// Reads the session's history again (`AgentChatSession.reload()`), for a
    /// host whose transport reconnected and may have missed envelopes. Before
    /// the first send there is no session on the daemon, so nothing to read.
    public func reload() async {
        await core.withLock { $0.inner }?.reload()
    }

    /// Puts `row` into the transcript in place of the row of its id
    /// (`AgentChatSession.upsert`); before there is a session, it is shown only.
    public func upsert(_ row: ChatMessage) {
        let inner = core.withLock { core -> AgentChatSession? in
            guard !core.closed else { return nil }
            if core.inner == nil { core.continuation?.yield(.rowUpserted(row)) }
            return core.inner
        }
        inner?.upsert(row)
    }

    /// Shows `request`'s card as an `approval_resolved` envelope would.
    public func apply(_ request: ApprovalRequest) {
        upsert(AgentChatFold.approvalRow(request))
    }

    /// Adds an error row saying what `error` was, as a failed send does: how a
    /// host reports a request of its own (New Session, a model save) failing.
    public func showError(_ error: any Error) {
        upsert(AgentChatFold.errorRow(AgentChatFold.describe(error), at: Date()))
    }

    // MARK: - Creating

    private func created(_ id: UUID, firstText: String) {
        let inner = makeSession(client, id)
        let kept = core.withLock { core -> Bool in
            core.creating = false
            guard !core.closed else { return false }
            core.inner = inner
            return true
        }
        guard kept else {
            inner.close()
            return
        }
        forward(inner, then: firstText)
    }

    private func createFailed(_ error: any Error, text: String) {
        core.withLock { core in
            core.creating = false
            guard !core.closed else { return }
            let row = AgentChatFold.errorRow(AgentChatFold.describe(error), retry: text, at: Date())
            core.continuation?.yield(.rowUpserted(row))
            core.continuation?.yield(.stateChanged(.ready))
        }
    }

    /// Pipes `inner`'s events into the current subscriber; `firstText` is sent
    /// through it once its transcript has loaded.
    private func forward(_ inner: AgentChatSession, then firstText: String?) {
        let events = inner.events()
        let task = Task { [weak self] in
            var pending = firstText
            // Until the first text is in, the new session's own `ready` would
            // flicker the window out of responding; it is not passed on.
            var holdingReady = firstText != nil
            for await event in events {
                guard let self else { return }
                if holdingReady {
                    if event == .stateChanged(.ready) { continue }
                    if case .userMessage = event { holdingReady = false }
                }
                let delivered = self.core.withLock { core -> Bool in
                    guard !core.closed, let continuation = core.continuation else { return false }
                    continuation.yield(event)
                    return true
                }
                guard delivered else { return }
                if case .transcriptLoaded = event, let text = pending {
                    pending = nil
                    inner.send(text)
                }
            }
        }
        core.withLock { core in
            if core.closed {
                task.cancel()
            } else {
                core.forward?.cancel()
                core.forward = task
            }
        }
    }

    /// A consumer that stops listening ends the session, unless a later
    /// `events()` call already replaced it.
    private func subscriberEnded(_ generation: Int) {
        let current = core.withLock { $0.generation == generation && !$0.closed }
        if current { close() }
    }

    // MARK: - Locked state

    private struct Core {
        var inner: AgentChatSession?
        var continuation: AsyncStream<ChatEvent>.Continuation?
        var forward: Task<Void, Never>?
        var generation = 0
        var creating = false
        var closed = false

        mutating func shutDown() {
            closed = true
            forward?.cancel()
            forward = nil
            continuation?.finish()
            continuation = nil
        }
    }
}
