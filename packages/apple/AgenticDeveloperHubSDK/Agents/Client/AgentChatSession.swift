// Agents/Client/AgentChatSession.swift
import Foundation
import Synchronization
import AgenticDeveloperHubSDKCore

/// The headless `ChatSession` that puts one agent session into a chat window.
///
/// `events()` subscribes to the session's live envelopes and to the activity
/// feed, then reads the stored history (messages, the session's activity and
/// the pending approvals) and emits it as one `transcriptLoaded`. Envelopes
/// and feed items that arrive during the read are held and applied after it.
/// From then on it folds them into chat events (`AgentChatFold`) and
/// publishes `sessionStatus` whenever the status changes.
///
/// Sending and interrupting go through the client; a sent turn's output is
/// the envelopes themselves. The session stores nothing: every read and
/// write goes through the `AgentClient`.
///
/// Recipe: `cookbook/ai/agents/agent-chat-session.md`.
public final class AgentChatSession: ChatSession {

    public let sessionId: UUID
    private let client: AgentClient
    private let now: @Sendable () -> Date
    private let core = Mutex(Core())

    public convenience init(client: AgentClient, sessionId: UUID) {
        self.init(client: client, sessionId: sessionId, now: { Date() })
    }

    /// `now` is the clock thinking durations are measured with.
    init(client: AgentClient, sessionId: UUID, now: @escaping @Sendable () -> Date) {
        self.client = client
        self.sessionId = sessionId
        self.now = now
    }

    deinit {
        core.withLock { $0.shutDown() }
    }

    // MARK: - ChatSession

    /// A later call replaces the earlier subscriber. Once the history is in,
    /// it reads the history again, as `reload()` does, so the new subscriber
    /// starts from the whole transcript rather than from the next envelope.
    public func events() -> AsyncStream<ChatEvent> {
        let (stream, continuation) = AsyncStream<ChatEvent>.makeStream()
        var replay: AsyncStream<Input>.Continuation?
        let start = core.withLock { core -> Bool in
            guard !core.closed else {
                continuation.finish()
                return false
            }
            core.continuation?.finish()
            core.generation += 1
            core.continuation = continuation
            let generation = core.generation
            // Never inline: a stream finished under the lock calls this at once.
            continuation.onTermination = { [weak self] _ in
                Task { self?.subscriberEnded(generation) }
            }
            guard !core.started else {
                // Before the first load the new subscriber gets that load.
                if core.loaded { replay = core.beginReload() }
                return false
            }
            core.started = true
            return true
        }
        if start { startPump() }
        if let replay {
            Task { [client, sessionId] in
                replay.yield(.history(await Self.loadHistory(client: client, sessionId: sessionId), reload: true))
            }
        }
        return stream
    }

    public func send(_ text: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let sent = core.withLock { core -> Bool in
            guard !core.closed else { return false }
            core.emit(core.fold.send(text, now: now()))
            return true
        }
        guard sent else { return }
        Task { [client, sessionId, weak self] in
            do {
                try await client.send(session: sessionId, text: text)
            } catch {
                self?.sendFailed(error, text: text)
            }
        }
    }

    public func interrupt() {
        Task { [client, sessionId] in
            try? await client.interrupt(session: sessionId)
        }
    }

    public func close() {
        core.withLock { core in
            guard !core.closed else { return }
            core.continuation?.yield(.stateChanged(.closed))
            core.shutDown()
        }
    }

    /// Puts `row` into the transcript in place of the row of its id: how a
    /// host shows the reply of Undo, Approve or Deny at once, without waiting
    /// for the envelope or feed item that says the same.
    public func upsert(_ row: ChatMessage) {
        core.withLock { core in
            guard !core.closed else { return }
            core.emit(core.fold.upsert(row))
        }
    }

    /// Shows `request`'s card as an `approval_resolved` envelope would.
    public func apply(_ request: ApprovalRequest) {
        upsert(AgentChatFold.approvalRow(request))
    }

    /// Reads the history again and emits `transcriptLoaded` again, for a host
    /// whose transport reconnected and may have missed envelopes. Envelopes
    /// and feed items that arrive during the read are held and applied after
    /// it, as on the first load, so the older snapshot never overwrites them.
    public func reload() async {
        guard let inputs = core.withLock({ $0.beginReload() }) else { return }
        inputs.yield(.history(await Self.loadHistory(client: client, sessionId: sessionId), reload: true))
    }

    // MARK: - The pump

    private enum Input: Sendable {
        case envelope(AgentEnvelope)
        /// A `turn_failed` held for the history read it started: applied as
        /// it stands once that history is in, never read for again.
        case failedTurn(AgentEnvelope)
        case feed(ActivityFeedItem)
        /// `reload` is true for a read `beginReload` started.
        case history(AgentChatHistory, reload: Bool)
    }

    /// Subscribes to both live streams first, then reads the history, and
    /// funnels all three into one ordered input stream.
    private func startPump() {
        let (inputs, sink) = AsyncStream<Input>.makeStream()
        let live = client.events(session: sessionId)
        let feed = client.activityFeed()
        let tasks: [Task<Void, Never>] = [
            Task {
                for await envelope in live { sink.yield(.envelope(envelope)) }
            },
            Task {
                for await item in feed { sink.yield(.feed(item)) }
            },
            Task { [client, sessionId] in
                sink.yield(.history(await Self.loadHistory(client: client, sessionId: sessionId), reload: false))
            },
            Task { [weak self] in
                for await input in inputs {
                    guard let self else { return }
                    self.handle(input)
                }
            }
        ]
        core.withLock { core in
            if core.closed {
                tasks.forEach { $0.cancel() }
                sink.finish()
            } else {
                core.inputs = sink
                core.tasks = tasks
            }
        }
    }

    private func handle(_ input: Input) {
        let time = now()
        core.withLock { core in
            guard !core.closed else { return }
            switch input {
            case .history(let history, let reload):
                let firstLoad = !core.loaded
                core.loaded = true
                if reload { core.reloading = max(0, core.reloading - 1) }
                core.emit(core.fold.load(history, sessionId: sessionId, now: time), forceStatus: true)
                if firstLoad { core.emit([.stateChanged(core.fold.state)]) }
                // Another read still running holds on until its own history.
                guard !core.holdsInput else { return }
                let held = core.held
                core.held = []
                for item in held {
                    // A replayed failure may start another read; what follows it waits too.
                    if core.holdsInput { core.held.append(item) } else { apply(item, to: &core, now: time) }
                }
            case .envelope, .feed, .failedTurn:
                if core.holdsInput {
                    core.held.append(input)
                } else {
                    apply(input, to: &core, now: time)
                }
            }
        }
    }

    private func apply(_ input: Input, to core: inout Core, now time: Date) {
        switch input {
        case .envelope(let envelope):
            guard envelope.sessionId == sessionId else { return }
            // A failed turn this session did not send: its text is only in the
            // stored history, so read it before the failure is folded and Retry
            // can resend it.
            if case .turnFailed = envelope.event, core.fold.lastUserText == nil,
               let inputs = core.beginReload() {
                core.held.append(.failedTurn(envelope))
                Task { [client, sessionId] in
                    inputs.yield(.history(await Self.loadHistory(client: client, sessionId: sessionId), reload: true))
                }
                return
            }
            core.emit(core.fold.apply(envelope.event, now: time))
        case .failedTurn(let envelope):
            core.emit(core.fold.apply(envelope.event, now: time))
        case .feed(let item):
            core.emit(core.fold.apply(item, sessionId: sessionId))
        case .history:
            break
        }
    }

    private func sendFailed(_ error: any Error, text: String) {
        let time = now()
        core.withLock { core in
            guard !core.closed else { return }
            core.emit(core.fold.sendFailed(error, text: text, now: time))
        }
    }

    /// A consumer that stops listening ends the session, unless a later
    /// `events()` call already replaced it.
    private func subscriberEnded(_ generation: Int) {
        let current = core.withLock { $0.generation == generation && !$0.closed }
        if current { close() }
    }

    /// The three reads, run together. A failed read leaves its part empty and
    /// names the first error.
    static func loadHistory(client: AgentClient, sessionId: UUID) async -> AgentChatHistory {
        async let detail = capture { try await client.session(sessionId) }
        async let activity = capture { try await client.activity(limit: -1, session: sessionId) }
        async let approvals = capture { try await client.approvals() }
        let results = await (detail, activity, approvals)
        var history = AgentChatHistory()
        var errors: [any Error] = []
        switch results.0 {
        case .success(let value): history.detail = value
        case .failure(let error): errors.append(error)
        }
        switch results.1 {
        case .success(let value): history.activity = value
        case .failure(let error): errors.append(error)
        }
        switch results.2 {
        case .success(let value): history.approvals = value
        case .failure(let error): errors.append(error)
        }
        history.errorText = errors.first.map(AgentChatFold.describe)
        return history
    }

    private static func capture<Value: Sendable>(
        _ read: @Sendable () async throws -> Value
    ) async -> Result<Value, any Error> {
        do {
            return .success(try await read())
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Locked state

    private struct Core {
        var fold = AgentChatFold()
        var continuation: AsyncStream<ChatEvent>.Continuation?
        var generation = 0
        var started = false
        var loaded = false
        /// Reloads whose history has not come in yet.
        var reloading = 0
        var closed = false
        var held: [Input] = []
        var inputs: AsyncStream<Input>.Continuation?
        var tasks: [Task<Void, Never>] = []
        var lastStatus: ChatSessionStatus?

        /// Live input waits while the first load or a reload is reading.
        var holdsInput: Bool { !loaded || reloading > 0 }

        /// Starts holding live input for one more history read, and answers
        /// where to send its history; nil once closed.
        mutating func beginReload() -> AsyncStream<Input>.Continuation? {
            guard !closed, let inputs else { return nil }
            reloading += 1
            return inputs
        }

        /// Yields `events`, then the status when it changed (or always, when forced).
        mutating func emit(_ events: [ChatEvent], forceStatus: Bool = false) {
            guard !events.isEmpty || forceStatus else { return }
            for event in events { continuation?.yield(event) }
            let status = fold.status
            if forceStatus || status != lastStatus {
                lastStatus = status
                continuation?.yield(.sessionStatus(status))
            }
        }

        mutating func shutDown() {
            closed = true
            tasks.forEach { $0.cancel() }
            tasks = []
            inputs?.finish()
            inputs = nil
            continuation?.finish()
            continuation = nil
        }
    }
}
