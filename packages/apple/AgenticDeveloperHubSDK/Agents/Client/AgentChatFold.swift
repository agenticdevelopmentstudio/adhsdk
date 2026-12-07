// Agents/Client/AgentChatFold.swift
import Foundation
import AgenticDeveloperHubSDKCore

/// What `AgentChatSession` reads before it folds live envelopes: the
/// session's detail, its activity and the pending approvals, and the first
/// error any of the three reads threw.
struct AgentChatHistory: Sendable {
    var detail: AgentSessionDetail?
    var activity: [ActivityEntry] = []
    var approvals: [ApprovalRequest] = []
    var errorText: String?
}

/// The pure state machine behind `AgentChatSession`: it turns the stored
/// history into a transcript, and each envelope, feed item and send into the
/// `ChatEvent`s that describe it. No I/O and no clock of its own, so every
/// rule of the recipe is a synchronous call.
///
/// Recipe: `cookbook/ai/agents/agent-chat-session.md`.
struct AgentChatFold: Sendable {

    var state: ChatSessionState = .ready
    /// True from a send, or the first live event of a turn, to the turn's end.
    var isWorking = false
    /// True while live envelopes of a turn are arriving (not merely sent).
    var liveTurnActive = false
    var usage = ChatUsage.zero
    var startedAt: Date?
    /// The text this fold sent for the turn in flight; nil once it ends.
    var lastUserText: String?
    /// The session's last stored user message as of the last load: the text
    /// of a turn this fold did not send (another client's, or one sent
    /// before a reopened window); nil once a turn ends.
    var storedUserText: String?
    /// What a failed turn's Retry resends: this fold's send, else the stored text.
    var retryText: String? { lastUserText ?? storedUserText }
    /// The activity and approval rows, by message id.
    private(set) var rows: [ChatMessage.ID: ChatMessage] = [:]
    private var openThinking: (id: ChatMessage.ID, startedAt: Date)?
    private var openAssistant: ChatMessage.ID?

    // MARK: - Row identity

    static func liveActivityRowID(callId: String) -> ChatMessage.ID { "agent.activity.call.\(callId)" }
    static func entryActivityRowID(_ entryId: UUID) -> ChatMessage.ID { "agent.activity.entry.\(entryId.uuidString)" }
    static func approvalRowID(_ requestId: UUID) -> ChatMessage.ID { "agent.approval.\(requestId.uuidString)" }
    static func messageRowID(seq: Int) -> ChatMessage.ID { "agent.message.\(seq)" }

    // MARK: - Status

    var status: ChatSessionStatus {
        var changes = 0
        var waiting = 0
        for row in rows.values {
            switch row.detail {
            case .activity(let activity):
                switch activity.state {
                case .undone, .failed: break
                default: if activity.entryId != nil { changes += 1 }
                }
            case .approval(let approval):
                if approval.state == .pending { waiting += 1 }
            default:
                break
            }
        }
        return ChatSessionStatus(
            startedAt: startedAt, changes: changes, waitingForApproval: waiting, isWorking: isWorking, usage: usage)
    }

    // MARK: - History

    /// Replaces the rows with what the history says and returns
    /// `transcriptLoaded`, then an error row when a read failed.
    mutating func load(_ history: AgentChatHistory, sessionId: UUID, now: Date) -> [ChatEvent] {
        if let created = history.detail?.info.createdAt { startedAt = created }
        storedUserText = history.detail?.messages.last { $0.role == "user" }?.content
        let transcript = Self.transcript(history, sessionId: sessionId)
        rows = [:]
        for message in transcript where message.role == .activity || message.role == .approval {
            rows[message.id] = message
        }
        openThinking = nil
        openAssistant = nil
        var events: [ChatEvent] = [.transcriptLoaded(transcript)]
        if let errorText = history.errorText {
            events.append(.rowUpserted(Self.errorRow(errorText, at: now)))
        }
        return events
    }

    /// The stored history as one transcript: messages, activity rows and
    /// approval cards, by time; at one time message, activity, approval, then
    /// read order.
    static func transcript(_ history: AgentChatHistory, sessionId: UUID) -> [ChatMessage] {
        var items: [(at: Date, rank: Int, index: Int, message: ChatMessage)] = []
        func add(_ message: ChatMessage, rank: Int) {
            items.append((message.timestamp, rank, items.count, message))
        }
        for stored in history.detail?.messages ?? [] {
            guard let message = historyMessage(stored) else { continue }
            add(message, rank: 0)
        }
        let approvals = history.approvals.filter { $0.sessionId == sessionId }
        var cardIds = Set(approvals.map(\.id))
        // The host answers newest first; read them oldest first.
        for entry in history.activity.reversed() where entry.undoOf == nil {
            if let approval = entry.approval, approval.outcome != .approved {
                let requestId = UUID(uuidString: approval.requestId) ?? entry.id
                guard !cardIds.contains(requestId) else { continue }
                cardIds.insert(requestId)
                add(refusedCard(entry, approval: approval, requestId: requestId), rank: 2)
            } else {
                add(historyActivityRow(entry), rank: 1)
            }
        }
        for request in approvals {
            add(approvalRow(request), rank: 2)
        }
        items.sort { lhs, rhs in
            if lhs.at != rhs.at { return lhs.at < rhs.at }
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            return lhs.index < rhs.index
        }
        return items.map(\.message)
    }

    private static func historyMessage(_ stored: AgentMessage) -> ChatMessage? {
        let role: ChatMessage.Role
        switch stored.role {
        case "user": role = .user
        case "assistant": role = .assistant
        default: return nil
        }
        guard !stored.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return ChatMessage(
            id: messageRowID(seq: stored.seq), role: role, text: stored.content, timestamp: stored.createdAt)
    }

    private static func historyActivityRow(_ entry: ActivityEntry) -> ChatMessage {
        let state: ChatActivityRow.State
        if entry.undoneAt != nil {
            state = .undone
        } else if entry.inverse != nil {
            state = .undoable
        } else {
            state = .done
        }
        let row = ChatActivityRow(
            callId: entry.callId ?? entry.id.uuidString, tool: entry.tool, summary: entry.summary,
            reason: entry.reason, entryId: entry.id, state: state)
        return activityMessage(row, id: entryActivityRowID(entry.id), at: entry.occurredAt)
    }

    private static func refusedCard(
        _ entry: ActivityEntry, approval: ActivityApproval, requestId: UUID
    ) -> ChatMessage {
        let state: ChatApprovalRow.State = approval.outcome == .expired
            ? .expired : .denied(by: approval.answeredBy ?? "")
        let card = ChatApprovalRow(
            requestId: requestId, tool: entry.tool,
            summary: AgentClient.describe(tool: entry.tool, argumentsJSON: entry.argumentsJSON),
            reason: entry.reason, expiresAt: entry.occurredAt, state: state)
        return approvalMessage(card, at: entry.occurredAt)
    }

    static func approvalRow(_ request: ApprovalRequest) -> ChatMessage {
        let state: ChatApprovalRow.State
        switch request.status {
        case .pending: state = .pending
        case .approved: state = .approved(by: request.resolvedBy ?? "")
        case .denied: state = .denied(by: request.resolvedBy ?? "")
        case .expired: state = .expired
        }
        let card = ChatApprovalRow(
            requestId: request.id, tool: request.tool,
            summary: AgentClient.describe(tool: request.tool, argumentsJSON: request.argumentsJSON),
            reason: request.reason, expiresAt: request.expiresAt, state: state)
        return approvalMessage(card, at: request.createdAt)
    }

    private static func activityMessage(_ row: ChatActivityRow, id: ChatMessage.ID, at time: Date) -> ChatMessage {
        ChatMessage(id: id, role: .activity, text: row.summary, timestamp: time, isWorkOutput: true,
                    detail: .activity(row))
    }

    private static func approvalMessage(_ card: ChatApprovalRow, at time: Date) -> ChatMessage {
        ChatMessage(id: approvalRowID(card.requestId), role: .approval, text: card.summary, timestamp: time,
                    detail: .approval(card))
    }

    static func errorRow(_ text: String, retry: String? = nil, at time: Date) -> ChatMessage {
        ChatMessage(id: "agent.error.\(UUID().uuidString)", role: .error, text: text, timestamp: time,
                    detail: retry.map { .retry(text: $0) })
    }

    // MARK: - Sending

    /// A local send: the user's message and the responding state.
    mutating func send(_ text: String, now: Date) -> [ChatEvent] {
        lastUserText = text
        isWorking = true
        state = .responding
        return [.userMessage(ChatMessage(role: .user, text: text, timestamp: now)), .stateChanged(.responding)]
    }

    /// A send of `text` the client refused: an error row offering Retry and,
    /// unless a live turn is already running (a 409 `conflict` beside another
    /// client's turn), ready.
    mutating func sendFailed(_ error: any Error, text: String, now: Date) -> [ChatEvent] {
        var events: [ChatEvent] = [.rowUpserted(Self.errorRow(Self.describe(error), retry: text, at: now))]
        let conflict = (error as? AgentClientError)?.code == "conflict"
        if !(conflict && liveTurnActive) {
            state = .ready
            isWorking = false
            events.append(.stateChanged(.ready))
        }
        return events
    }

    static func describe(_ error: any Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }

    // MARK: - Row updates from the host

    /// A row the host built from a route's reply (Undo, Approve, Deny): kept
    /// as the row of its id when it is an activity row or a card, so the
    /// status counts it, and emitted.
    mutating func upsert(_ row: ChatMessage) -> [ChatEvent] {
        if row.role == .activity || row.role == .approval { rows[row.id] = row }
        return [.rowUpserted(row)]
    }

    // MARK: - The activity feed

    /// An `undone` item for this session marks its row undone; anything else
    /// changes nothing.
    mutating func apply(_ item: ActivityFeedItem, sessionId: UUID) -> [ChatEvent] {
        guard item.kind == .undone, item.entry.sessionId == sessionId else { return [] }
        guard let (id, row) = rows.first(where: { _, message in
            if case .activity(let activity) = message.detail { return activity.entryId == item.entry.id }
            return false
        }), case .activity(var activity) = row.detail else { return [] }
        activity.state = .undone
        return [upsertActivity(activity, id: id, at: row.timestamp)]
    }

    // MARK: - Envelopes

    // swiftlint:disable:next function_body_length
    mutating func apply(_ event: AgentEvent, now: Date) -> [ChatEvent] {
        var events: [ChatEvent] = []
        switch event {
        case .thinkingDelta(let text):
            beginTurnIfNeeded(&events)
            let id: ChatMessage.ID
            if let open = openThinking {
                id = open.id
            } else {
                id = "agent.thinking.\(UUID().uuidString)"
                openThinking = (id, now)
                events.append(.rowUpserted(ChatMessage(
                    id: id, role: .thinking, text: "", isStreaming: true, timestamp: now, isWorkOutput: true,
                    detail: .thinking(durationSeconds: nil))))
            }
            events.append(.thinkingDelta(messageID: id, text: text))

        case .textDelta(let text):
            beginTurnIfNeeded(&events)
            finishThinking(now, &events)
            let id: ChatMessage.ID
            if let open = openAssistant {
                id = open
            } else {
                id = "agent.assistant.\(UUID().uuidString)"
                openAssistant = id
                events.append(.responseStarted(messageID: id))
            }
            events.append(.responseDelta(messageID: id, text: text))

        case let .toolStarted(callId, tool, argumentsJSON):
            beginTurnIfNeeded(&events)
            finishThinking(now, &events)
            finishAssistant(stopReason: nil, &events)
            let row = ChatActivityRow(
                callId: callId, tool: tool,
                summary: AgentClient.describe(tool: tool, argumentsJSON: argumentsJSON),
                reason: Self.reason(in: argumentsJSON), state: .running)
            events.append(upsertActivity(row, id: Self.liveActivityRowID(callId: callId), at: now))

        case .activity(let entry):
            events.append(contentsOf: applyActivity(entry, now: now))

        case let .toolFinished(callId, _, _, error):
            let id = Self.liveActivityRowID(callId: callId)
            if let row = rows[id], case .activity(var activity) = row.detail {
                if let error {
                    activity.state = .failed(error)
                    events.append(upsertActivity(activity, id: id, at: row.timestamp))
                } else if activity.state == .running {
                    activity.state = .done
                    events.append(upsertActivity(activity, id: id, at: row.timestamp))
                }
            }

        case .approvalRequested(let request), .approvalResolved(let request):
            if case .approvalRequested = event { finishThinking(now, &events) }
            let card = Self.approvalRow(request)
            rows[card.id] = card
            events.append(.rowUpserted(card))

        case .usage(let counts):
            usage += ChatUsage(inputTokens: counts.inputTokens, outputTokens: counts.outputTokens)
            events.append(.usage(usage))

        case .turnFinished(let stopReason):
            finishThinking(now, &events)
            finishAssistant(stopReason: stopReason, &events)
            endTurn(&events)

        case .turnFailed(let message):
            finishThinking(now, &events)
            finishAssistant(stopReason: nil, &events)
            // The row first, so the reducer sees it and adds no plain row of its own.
            let retry = retryText
            events.append(.rowUpserted(Self.errorRow(message, retry: retry, at: now)))
            events.append(.turnFailed(ChatError(message: message, isRetryable: retry != nil)))
            endTurn(&events)
        }
        return events
    }

    /// An `activity` envelope settles the row of its call, or adds its own.
    /// A refused ask (denied or expired) changed nothing: it shows as the
    /// refused card the history builds for it, and its call's row fails.
    private mutating func applyActivity(_ entry: ActivityEntry, now: Date) -> [ChatEvent] {
        if let approval = entry.approval, approval.outcome != .approved {
            return applyRefusal(entry, approval: approval)
        }
        var id = Self.entryActivityRowID(entry.id)
        var time = entry.occurredAt
        if let callId = entry.callId, let row = rows[Self.liveActivityRowID(callId: callId)] {
            id = row.id
            time = row.timestamp
        } else if let row = rows[id] {
            time = row.timestamp
        }
        let activity = ChatActivityRow(
            callId: entry.callId ?? entry.id.uuidString, tool: entry.tool, summary: entry.summary,
            reason: entry.reason, entryId: entry.id, state: entry.isUndoable ? .undoable : .done)
        return [upsertActivity(activity, id: id, at: time)]
    }

    private mutating func applyRefusal(_ entry: ActivityEntry, approval: ActivityApproval) -> [ChatEvent] {
        var events: [ChatEvent] = []
        if let callId = entry.callId {
            let id = Self.liveActivityRowID(callId: callId)
            if let row = rows[id], case .activity(var activity) = row.detail, activity.state == .running {
                activity.state = .failed(approval.outcome == .expired ? "The approval expired" : "Denied")
                events.append(upsertActivity(activity, id: id, at: row.timestamp))
            }
        }
        let requestId = UUID(uuidString: approval.requestId) ?? entry.id
        let card = Self.refusedCard(entry, approval: approval, requestId: requestId)
        // The card of the request, kept at the time it was asked.
        let shown = rows[card.id].map {
            ChatMessage(id: card.id, role: card.role, text: card.text, timestamp: $0.timestamp, detail: card.detail)
        } ?? card
        rows[shown.id] = shown
        events.append(.rowUpserted(shown))
        return events
    }

    private mutating func upsertActivity(_ row: ChatActivityRow, id: ChatMessage.ID, at time: Date) -> ChatEvent {
        let message = Self.activityMessage(row, id: id, at: time)
        rows[id] = message
        return .rowUpserted(message)
    }

    /// A turn another client started reaches us first as one of its events.
    private mutating func beginTurnIfNeeded(_ events: inout [ChatEvent]) {
        liveTurnActive = true
        isWorking = true
        guard state != .responding else { return }
        state = .responding
        events.append(.stateChanged(.responding))
    }

    private mutating func finishThinking(_ now: Date, _ events: inout [ChatEvent]) {
        guard let open = openThinking else { return }
        openThinking = nil
        events.append(.thinkingFinished(
            messageID: open.id, durationSeconds: max(0, now.timeIntervalSince(open.startedAt))))
    }

    private mutating func finishAssistant(stopReason: String?, _ events: inout [ChatEvent]) {
        guard let open = openAssistant else { return }
        openAssistant = nil
        events.append(.responseFinished(messageID: open, stopReason: stopReason))
    }

    private mutating func endTurn(_ events: inout [ChatEvent]) {
        // The next turn's text is its own: a later failure never resends this one.
        lastUserText = nil
        storedUserText = nil
        liveTurnActive = false
        isWorking = false
        state = .ready
        events.append(.stateChanged(.ready))
    }

    /// The arguments' `reason` when it is a non-empty string.
    static func reason(in argumentsJSON: String) -> String? {
        guard let object = (try? JSONSerialization.jsonObject(with: Data(argumentsJSON.utf8))) as? [String: Any],
              let reason = object["reason"] as? String, !reason.isEmpty else { return nil }
        return reason
    }
}
