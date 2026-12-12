// Tests/AgenticDeveloperHubSDKAgentsTests/Client/AgentChatSessionTests.swift
//
// The agent-chat-session recipe's vectors (agent-chat-session-001…032). The
// fold rules run synchronously against `AgentChatFold`; loading, sending,
// reloading and closing run through an `AgentChatSession` on a scripted
// transport.
import Foundation
import Testing
import AIPluginKit
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKAgents

// MARK: - Fixtures

private enum Fixture {
    static let sessionId = UUID()
    static let base = Date(timeIntervalSince1970: 1_800_000_000)

    /// 10:<minute> on the fixture day.
    static func at(minute: Int, second: Int = 0) -> Date {
        base.addingTimeInterval(TimeInterval(minute * 60 + second))
    }

    static func message(_ seq: Int, _ role: AIChatMessage.Role, _ text: String, at time: Date = base) -> AgentMessage {
        AgentMessage(seq: seq, message: AIChatMessage(role: role, content: text), createdAt: time)
    }

    static func detail(_ messages: [AgentMessage] = [], createdAt: Date = base) -> AgentSessionDetail {
        AgentSessionDetail(
            info: AgentSessionInfo(id: sessionId, agentId: "notifications", title: "Chat", createdAt: createdAt,
                                   updatedAt: createdAt),
            messages: messages)
    }

    static func entry(
        id: UUID = UUID(), at time: Date = base, session: UUID? = sessionId, summary: String = "did it",
        inverse: Bool = false, undone: Bool = false, undoOf: UUID? = nil, approval: ActivityApproval? = nil,
        callId: String? = nil
    ) -> ActivityEntry {
        ActivityEntry(
            id: id, occurredAt: time, agentId: "notifications", sessionId: session, tool: "set_urgency",
            argumentsJSON: #"{"urgency":"fyi"}"#, reason: "routine", summary: summary,
            inverse: inverse ? ToolInvocation(tool: "restore_notices", argumentsJSON: "{}") : nil,
            undoneAt: undone ? time : nil, undoOf: undoOf, approval: approval, callId: callId)
    }

    static func request(
        id: UUID = UUID(), at time: Date = base, session: UUID? = sessionId, status: ApprovalStatus = .pending,
        by approver: String? = nil
    ) -> ApprovalRequest {
        ApprovalRequest(
            id: id, createdAt: time, expiresAt: time.addingTimeInterval(120), actor: .agent, agentId: "notifications",
            caller: "notifications", sessionId: session, tool: "hide", argumentsJSON: #"{"id":"n1","reason":"noisy"}"#,
            reason: "noisy", status: status, resolvedBy: approver)
    }

    static func history(
        _ messages: [AgentMessage] = [], activity: [ActivityEntry] = [], approvals: [ApprovalRequest] = []
    ) -> AgentChatHistory {
        AgentChatHistory(detail: detail(messages), activity: activity, approvals: approvals)
    }
}

private extension ChatMessage {
    var activity: ChatActivityRow? {
        if case .activity(let row) = detail { return row }
        return nil
    }

    var approval: ChatApprovalRow? {
        if case .approval(let card) = detail { return card }
        return nil
    }
}

private extension ChatEvent {
    var upserted: ChatMessage? {
        if case .rowUpserted(let message) = self { return message }
        return nil
    }
}

private func transcript(_ events: [ChatEvent]) -> [ChatMessage] {
    for event in events {
        if case .transcriptLoaded(let messages) = event { return messages }
    }
    return []
}

// MARK: - History

@Suite("AgentChatSession history")
struct AgentChatSessionHistoryTests {

    // agent-chat-session-001
    @Test func keepsOnlyUserAndNonEmptyAssistantMessages() {
        let history = Fixture.history([
            Fixture.message(1, .user, "hello"),
            Fixture.message(2, .toolUse, #"{"tool":"hide"}"#),
            Fixture.message(3, .assistant, "  "),
            Fixture.message(4, .assistant, "Done.")
        ])
        var fold = AgentChatFold()
        let events = fold.load(history, sessionId: Fixture.sessionId, now: Fixture.base)
        guard case .transcriptLoaded(let messages) = events.first else {
            Issue.record("first event is not the transcript")
            return
        }
        #expect(messages.map(\.role) == [.user, .assistant])
        #expect(messages.map(\.text) == ["hello", "Done."])
    }

    // agent-chat-session-002
    @Test func activityStatesFollowTheEntry() {
        let undone = Fixture.entry(inverse: true, undone: true)
        let undoable = Fixture.entry(inverse: true)
        let done = Fixture.entry()
        let undo = Fixture.entry(undoOf: undoable.id)
        let rows = AgentChatFold.transcript(
            Fixture.history(activity: [undo, done, undoable, undone]), sessionId: Fixture.sessionId)
        #expect(rows.compactMap(\.activity?.entryId) == [undone.id, undoable.id, done.id])
        #expect(rows.compactMap(\.activity?.state) == [.undone, .undoable, .done])
        #expect(rows.first?.activity?.reason == "routine")
    }

    // agent-chat-session-003
    @Test func refusedAsksBecomeCardsUnlessAlreadyPresent() {
        let pending = Fixture.request()
        let denied = Fixture.entry(approval: ActivityApproval(
            requestId: UUID().uuidString, outcome: .denied, answeredBy: "user"))
        let duplicate = Fixture.entry(approval: ActivityApproval(
            requestId: pending.id.uuidString, outcome: .denied, answeredBy: "user"))
        let rows = AgentChatFold.transcript(
            Fixture.history(activity: [duplicate, denied], approvals: [pending]), sessionId: Fixture.sessionId)
        #expect(rows.count == 2)
        #expect(rows.allSatisfy { $0.activity == nil })
        let states = rows.compactMap(\.approval?.state)
        #expect(states.contains(.pending))
        #expect(states.contains(.denied(by: "user")))
        let card = rows.compactMap(\.approval).first { $0.state == .pending }
        #expect(card?.summary == #"id=n1"#)
        #expect(card?.reason == "noisy")
        #expect(card?.expiresAt == pending.expiresAt)
    }

    // agent-chat-session-003, history-approvals: only this session's cards.
    @Test func approvalsOfOtherSessionsAreLeftOut() {
        let rows = AgentChatFold.transcript(
            Fixture.history(approvals: [Fixture.request(session: UUID()), Fixture.request(session: nil)]),
            sessionId: Fixture.sessionId)
        #expect(rows.isEmpty)
    }

    // agent-chat-session-004
    @Test func interleavesByTimeWithMessagesFirstAtATie() {
        let request = Fixture.request(at: Fixture.at(minute: 43))
        let entry = Fixture.entry(at: Fixture.at(minute: 41))
        let rows = AgentChatFold.transcript(Fixture.history(
            [Fixture.message(1, .user, "first", at: Fixture.at(minute: 41)),
             Fixture.message(2, .assistant, "second", at: Fixture.at(minute: 42))],
            activity: [entry], approvals: [request]), sessionId: Fixture.sessionId)
        #expect(rows.map(\.role) == [.user, .activity, .assistant, .approval])
        #expect(rows.map(\.timestamp) == [41, 41, 42, 43].map { Fixture.at(minute: $0) })
    }

    // agent-chat-session-005
    @Test func historyHasNoThinkingRows() {
        let rows = AgentChatFold.transcript(Fixture.history(
            [Fixture.message(1, .user, "hi"), Fixture.message(2, .assistant, "ok")],
            activity: [Fixture.entry()], approvals: [Fixture.request()]), sessionId: Fixture.sessionId)
        #expect(!rows.contains { $0.role == .thinking })
    }

    // row-ids-distinct
    @Test func rowIdsAreDistinctAndStable() {
        let one = UUID()
        let two = UUID()
        #expect(AgentChatFold.liveActivityRowID(callId: "c1") == AgentChatFold.liveActivityRowID(callId: "c1"))
        #expect(AgentChatFold.liveActivityRowID(callId: "c1") != AgentChatFold.liveActivityRowID(callId: "c2"))
        #expect(AgentChatFold.entryActivityRowID(one) != AgentChatFold.entryActivityRowID(two))
        #expect(AgentChatFold.approvalRowID(one) != AgentChatFold.entryActivityRowID(one))
        #expect(AgentChatFold.liveActivityRowID(callId: one.uuidString) != AgentChatFold.entryActivityRowID(one))
    }

    // agent-chat-session-006
    @Test func aFailedReadLoadsWhatItHasThenAnErrorRow() async {
        let transport = ScriptedAgentTransport()
        transport.route("GET", ["agent", "sessions", Fixture.sessionId.uuidString],
                        json: Fixture.detail([Fixture.message(1, .user, "hi")]))
        transport.route("GET", ["agent", "activity"], json: [Fixture.entry()])
        transport.route("GET", ["agent", "approvals"], .reply(AgentTransportReply(
            status: 500, body: Data(#"{"error":"internal","message":"store closed"}"#.utf8))))
        let session = AgentChatSession(client: AgentClient(transport: transport), sessionId: Fixture.sessionId)
        var reader = ChatEventReader(session.events())
        let events = await reader.take(2)
        #expect(transcript(events).map(\.role) == [.user, .activity])
        #expect(events.last?.upserted?.role == .error)
        #expect(events.last?.upserted?.text == "store closed")
        session.close()
    }
}

// MARK: - Live envelopes

@Suite("AgentChatSession live fold")
struct AgentChatSessionFoldTests {

    private static func loaded() -> AgentChatFold {
        var fold = AgentChatFold()
        _ = fold.load(Fixture.history(), sessionId: Fixture.sessionId, now: Fixture.base)
        return fold
    }

    private static func started(_ fold: inout AgentChatFold, callId: String = "c1") -> ChatMessage? {
        let events = fold.apply(
            .toolStarted(callId: callId, tool: "set_urgency", argumentsJSON: #"{"urgency":"fyi","reason":"routine"}"#),
            now: Fixture.base)
        return events.compactMap(\.upserted).last
    }

    // agent-chat-session-007
    @Test func thinkingOpensStreamsAndFinishesOnText() throws {
        var fold = Self.loaded()
        _ = fold.send("hi", now: Fixture.base)
        let first = fold.apply(.thinkingDelta("a"), now: Fixture.base)
        let row = try #require(first.first?.upserted)
        #expect(row.role == .thinking)
        #expect(row.text.isEmpty)
        #expect(row.detail == .thinking(durationSeconds: nil))
        #expect(first.dropFirst().elementsEqual([.thinkingDelta(messageID: row.id, text: "a")]))
        #expect(fold.apply(.thinkingDelta("b"), now: Fixture.base.addingTimeInterval(1))
                == [.thinkingDelta(messageID: row.id, text: "b")])
        let text = fold.apply(.textDelta("Hi"), now: Fixture.base.addingTimeInterval(3))
        #expect(text.count == 3)
        #expect(text.first == .thinkingFinished(messageID: row.id, durationSeconds: 3))
        guard case .responseStarted(let assistant) = text[1] else {
            Issue.record("no responseStarted")
            return
        }
        #expect(text[2] == .responseDelta(messageID: assistant, text: "Hi"))
    }

    // agent-chat-session-008
    @Test func thinkingFinishesBeforeTheToolRow() {
        var fold = Self.loaded()
        _ = fold.send("hi", now: Fixture.base)
        _ = fold.apply(.thinkingDelta("a"), now: Fixture.base)
        let events = fold.apply(.toolStarted(callId: "c1", tool: "hide", argumentsJSON: "{}"), now: Fixture.base)
        guard case .thinkingFinished = events.first else {
            Issue.record("thinking did not finish first: \(events)")
            return
        }
        #expect(events.last?.upserted?.role == .activity)
    }

    // agent-chat-session-009
    @Test func toolStartedAddsARunningRow() throws {
        var fold = Self.loaded()
        let row = try #require(Self.started(&fold)?.activity)
        #expect(row.state == .running)
        #expect(row.summary == "urgency=fyi")
        #expect(row.reason == "routine")
        #expect(row.callId == "c1")
        #expect(row.entryId == nil)
    }

    // agent-chat-session-010
    @Test func activitySettlesTheRowOfItsCall() throws {
        var fold = Self.loaded()
        let running = try #require(Self.started(&fold))
        let entry = Fixture.entry(summary: "6 notices → fyi", inverse: true, callId: "c1")
        let settled = try #require(fold.apply(.activity(entry), now: Fixture.base).first?.upserted)
        #expect(settled.id == running.id)
        #expect(settled.activity?.summary == "6 notices → fyi")
        #expect(settled.activity?.entryId == entry.id)
        #expect(settled.activity?.state == .undoable)
    }

    // agent-chat-session-011
    @Test func activityThatCannotBeUndoneIsDone() throws {
        var fold = Self.loaded()
        _ = Self.started(&fold)
        let settled = fold.apply(.activity(Fixture.entry(callId: "c1")), now: Fixture.base).first?.upserted
        #expect(settled?.activity?.state == .done)
    }

    // agent-chat-session-012
    @Test func activityWithAnUnknownCallAddsItsOwnRow() throws {
        var fold = Self.loaded()
        let running = try #require(Self.started(&fold))
        let entry = Fixture.entry(callId: "elsewhere")
        let row = try #require(fold.apply(.activity(entry), now: Fixture.base).first?.upserted)
        #expect(row.id != running.id)
        #expect(row.id == AgentChatFold.entryActivityRowID(entry.id))
        #expect(row.activity?.entryId == entry.id)
    }

    @Test func aRefusedAskIsItsCardAndNeverADoneRow() throws {
        var fold = Self.loaded()
        let running = try #require(Self.started(&fold))
        let request = Fixture.request()
        _ = fold.apply(.approvalRequested(request), now: Fixture.base)
        let entry = Fixture.entry(approval: ActivityApproval(
            requestId: request.id.uuidString, outcome: .denied, answeredBy: "user"), callId: "c1")
        let events = fold.apply(.activity(entry), now: Fixture.base)
        let rows = events.compactMap(\.upserted)
        #expect(rows.first { $0.id == running.id }?.activity?.state == .failed("Denied"))
        #expect(rows.compactMap(\.activity).allSatisfy { $0.state != .done && $0.entryId == nil })
        let card = try #require(rows.compactMap(\.approval).first)
        #expect(card.requestId == request.id)
        #expect(card.state == .denied(by: "user"))
        #expect(fold.status.changes == 0)
        #expect(fold.status.waitingForApproval == 0)
        // The history of the same entry shows the same card.
        let history = AgentChatFold.transcript(Fixture.history(activity: [entry]), sessionId: Fixture.sessionId)
        #expect(history.compactMap(\.approval).map(\.state) == [card.state])
    }

    // agent-chat-session-013
    @Test func toolFinishedWithAnErrorFails() {
        var fold = Self.loaded()
        _ = Self.started(&fold)
        let events = fold.apply(.toolFinished(callId: "c1", tool: "set_urgency", summary: "", error: "boom"),
                                now: Fixture.base)
        #expect(events.first?.upserted?.activity?.state == .failed("boom"))
    }

    // agent-chat-session-014
    @Test func toolFinishedSettlesOnlyARunningRow() {
        var fold = Self.loaded()
        _ = Self.started(&fold, callId: "read")
        let read = fold.apply(.toolFinished(callId: "read", tool: "list", summary: "", error: nil), now: Fixture.base)
        #expect(read.first?.upserted?.activity?.state == .done)
        #expect(read.first?.upserted?.activity?.entryId == nil)

        _ = Self.started(&fold, callId: "write")
        _ = fold.apply(.activity(Fixture.entry(inverse: true, callId: "write")), now: Fixture.base)
        let write = fold.apply(.toolFinished(callId: "write", tool: "hide", summary: "", error: nil),
                               now: Fixture.base)
        #expect(write.isEmpty)
        #expect(fold.rows[AgentChatFold.liveActivityRowID(callId: "write")]?.activity?.state == .undoable)
    }

    // agent-chat-session-015
    @Test func textAfterAToolStartsANewAssistantMessage() {
        var fold = Self.loaded()
        _ = fold.send("hi", now: Fixture.base)
        var events = fold.apply(.textDelta("Looking."), now: Fixture.base)
        events += fold.apply(.toolStarted(callId: "c1", tool: "hide", argumentsJSON: "{}"), now: Fixture.base)
        events += fold.apply(.toolFinished(callId: "c1", tool: "hide", summary: "", error: nil), now: Fixture.base)
        events += fold.apply(.textDelta("Done."), now: Fixture.base)
        var messages: [ChatMessage] = []
        var state = ChatSessionState.ready
        for event in events { ChatTranscriptReducer.apply(event, to: &messages, state: &state) }
        #expect(messages.map(\.role) == [.assistant, .activity, .assistant])
        let ids = messages.filter { $0.role == .assistant }.map(\.id)
        #expect(Set(ids).count == 2)
    }

    // agent-chat-session-016
    @Test func approvalCardsUpsertOneId() {
        var fold = Self.loaded()
        let request = Fixture.request()
        let pending = fold.apply(.approvalRequested(request), now: Fixture.base).first?.upserted
        var resolved = request
        resolved.status = .approved
        resolved.resolvedBy = "user"
        let approved = fold.apply(.approvalResolved(resolved), now: Fixture.base).first?.upserted
        #expect(pending?.id == approved?.id)
        #expect(pending?.approval?.state == .pending)
        #expect(approved?.approval?.state == .approved(by: "user"))
    }

    // agent-chat-session-017
    @Test func usageAccumulates() {
        var fold = Self.loaded()
        let first = fold.apply(.usage(AIUsage(inputTokens: 100, outputTokens: 20)), now: Fixture.base)
        let second = fold.apply(.usage(AIUsage(inputTokens: 50, outputTokens: 10)), now: Fixture.base)
        #expect(first == [.usage(ChatUsage(inputTokens: 100, outputTokens: 20))])
        #expect(second == [.usage(ChatUsage(inputTokens: 150, outputTokens: 30))])
        #expect(fold.status.usage == ChatUsage(inputTokens: 150, outputTokens: 30))
    }

    // agent-chat-session-018
    @Test func turnFinishedEndsWork() {
        var fold = Self.loaded()
        _ = fold.send("hi", now: Fixture.base)
        #expect(fold.status.isWorking)
        _ = fold.apply(.textDelta("ok"), now: Fixture.base)
        let events = fold.apply(.turnFinished(stopReason: "end_turn"), now: Fixture.base)
        guard case .responseFinished(_, let stopReason) = events.first else {
            Issue.record("no responseFinished: \(events)")
            return
        }
        #expect(stopReason == "end_turn")
        #expect(events.last == .stateChanged(.ready))
        #expect(!fold.status.isWorking)
    }

    // agent-chat-session-019
    @Test func turnFailedAfterASendOffersRetry() {
        var fold = Self.loaded()
        _ = fold.send("snooze it", now: Fixture.base)
        let events = fold.apply(.turnFailed(message: "529 overloaded"), now: Fixture.base)
        #expect(events.count == 3)
        #expect(events[0].upserted?.role == .error)
        #expect(events[0].upserted?.detail == .retry(text: "snooze it"))
        #expect(events[1] == .turnFailed(ChatError(message: "529 overloaded", isRetryable: true)))
        #expect(events[2] == .stateChanged(.ready))
    }

    // agent-chat-session-020
    @Test func turnFailedWithNoSendHasNoRetry() {
        var fold = Self.loaded()
        let row = fold.apply(.turnFailed(message: "boom"), now: Fixture.base).first?.upserted
        #expect(row?.role == .error)
        #expect(row?.detail == nil)
    }

    // agent-chat-session-030
    @Test func turnFailedWithNoSendRetriesTheStoredText() {
        var fold = AgentChatFold()
        _ = fold.load(Fixture.history([Fixture.message(1, .user, "first"), Fixture.message(2, .assistant, "ok"),
                                       Fixture.message(3, .user, "from the cli")]),
                      sessionId: Fixture.sessionId, now: Fixture.base)
        let events = fold.apply(.turnFailed(message: "boom"), now: Fixture.base)
        #expect(events.first?.upserted?.detail == .retry(text: "from the cli"))
        #expect(events.dropFirst().first == .turnFailed(ChatError(message: "boom", isRetryable: true)))
    }

    // agent-chat-session-031
    @Test func aFinishedTurnsTextIsNeverRetriedForALaterTurn() {
        var fold = Self.loaded()
        _ = fold.send("snooze it", now: Fixture.base)
        _ = fold.apply(.turnFinished(stopReason: "end_turn"), now: Fixture.base)
        let row = fold.apply(.turnFailed(message: "boom"), now: Fixture.base).first?.upserted
        #expect(row?.detail == nil)
    }

    // agent-chat-session-021
    @Test func anotherClientsTurnStartsResponding() {
        var fold = Self.loaded()
        let events = fold.apply(.toolStarted(callId: "c1", tool: "hide", argumentsJSON: "{}"), now: Fixture.base)
        #expect(events.first == .stateChanged(.responding))
        #expect(fold.status.isWorking)
    }

    // agent-chat-session-022
    @Test func feedMarksOnlyThisSessionsUndoneEntry() {
        var fold = AgentChatFold()
        let mine = Fixture.entry(inverse: true)
        let other = Fixture.entry(inverse: true)
        _ = fold.load(Fixture.history(activity: [mine, other]), sessionId: Fixture.sessionId, now: Fixture.base)
        var undone = mine
        undone.undoneAt = Fixture.base
        let events = fold.apply(ActivityFeedItem(kind: .undone, entry: undone), sessionId: Fixture.sessionId)
        #expect(events.count == 1)
        #expect(events.first?.upserted?.id == AgentChatFold.entryActivityRowID(mine.id))
        #expect(events.first?.upserted?.activity?.state == .undone)
        #expect(fold.apply(ActivityFeedItem(kind: .recorded, entry: other), sessionId: Fixture.sessionId).isEmpty)
        var elsewhere = other
        elsewhere.sessionId = UUID()
        #expect(fold.apply(ActivityFeedItem(kind: .undone, entry: elsewhere), sessionId: Fixture.sessionId).isEmpty)
        elsewhere.sessionId = nil
        #expect(fold.apply(ActivityFeedItem(kind: .undone, entry: elsewhere), sessionId: Fixture.sessionId).isEmpty)
    }

    // agent-chat-session-025
    @Test func statusCountsChangesAndWaitingCards() {
        var fold = AgentChatFold()
        let created = Fixture.at(minute: 30)
        _ = fold.load(AgentChatHistory(
            detail: Fixture.detail(createdAt: created),
            activity: [Fixture.entry(inverse: true), Fixture.entry(inverse: true),
                       Fixture.entry(inverse: true, undone: true)],
            approvals: [Fixture.request()]), sessionId: Fixture.sessionId, now: Fixture.base)
        let status = fold.status
        #expect(status.changes == 2)
        #expect(status.waitingForApproval == 1)
        #expect(status.startedAt == created)
        #expect(!status.isWorking)
    }
}

// MARK: - The session object

@Suite("AgentChatSession object")
struct AgentChatSessionObjectTests {

    private static func transport(
        messages: [AgentMessage] = [], activity: [ActivityEntry] = []
    ) -> ScriptedAgentTransport {
        let transport = ScriptedAgentTransport()
        transport.route("GET", ["agent", "sessions", Fixture.sessionId.uuidString], json: Fixture.detail(messages))
        transport.route("GET", ["agent", "activity"], json: activity)
        transport.route("GET", ["agent", "approvals"], json: [ApprovalRequest]())
        return transport
    }

    private static func messagesPath() -> [String] {
        ["agent", "sessions", Fixture.sessionId.uuidString, "messages"]
    }

    // agent-chat-session-001, history-order, fold-from-live
    @Test func transcriptComesFirstAndHeldEnvelopesFollow() async {
        let transport = Self.transport(messages: [Fixture.message(1, .user, "hi")])
        let session = AgentChatSession(client: AgentClient(transport: transport), sessionId: Fixture.sessionId)
        transport.push(AgentEnvelope(sessionId: Fixture.sessionId, seq: 1,
                                     event: .toolStarted(callId: "c1", tool: "hide", argumentsJSON: "{}")))
        var reader = ChatEventReader(session.events())
        let events = await reader.until { $0.upserted?.role == .activity }
        guard case .transcriptLoaded(let messages) = events.first else {
            Issue.record("transcript is not first: \(events)")
            return
        }
        #expect(messages.map(\.text) == ["hi"])
        #expect(events.contains(.stateChanged(.responding)))
        #expect(events.last?.upserted?.activity?.state == .running)
        #expect(transport.requests.first { $0.path == ["agent", "activity"] }?.query
                == ["limit": "-1", "session": Fixture.sessionId.uuidString])
        session.close()
    }

    // agent-chat-session-023
    @Test func blankSendDoesNothing() async {
        let transport = Self.transport()
        let session = AgentChatSession(client: AgentClient(transport: transport), sessionId: Fixture.sessionId)
        var reader = ChatEventReader(session.events())
        _ = await reader.until { $0 == .stateChanged(.ready) }
        session.send("  ")
        session.close()
        let rest = await reader.take(10)
        #expect(rest == [.stateChanged(.closed)])
        #expect(!transport.requests.contains { $0.path == Self.messagesPath() })
    }

    // agent-chat-session-024, agent-chat-session-018 (isWorking from the send)
    @Test func sendFlowsAndAFailedSendReturnsToReady() async {
        let transport = Self.transport()
        transport.enqueue(status: 202)
        let session = AgentChatSession(client: AgentClient(transport: transport), sessionId: Fixture.sessionId)
        var reader = ChatEventReader(session.events())
        _ = await reader.until { $0 == .stateChanged(.ready) }

        session.send("hi")
        let sent = await reader.take(2)
        guard case .userMessage(let message) = sent.first else {
            Issue.record("no userMessage: \(sent)")
            return
        }
        #expect(message.text == "hi")
        #expect(sent.last == .stateChanged(.responding))
        await reader.untilStatus { $0.isWorking }
        // Each send posts from its own task: let the first take the 202
        // before the failure is queued, or "x" could take the 202 and "hi"
        // the failure.
        while !transport.requests.contains(where: { $0.path == Self.messagesPath() }) { await Task.yield() }

        transport.enqueue(.fail(TransportDown()))
        session.send("x")
        let failed = await reader.until { $0 == .stateChanged(.ready) }
        #expect(failed.contains { $0.upserted?.role == .error && $0.upserted?.text == "Connection refused" })
        #expect(failed.contains { $0.upserted?.detail == .retry(text: "x") })
        #expect(transport.requests.filter { $0.path == Self.messagesPath() }.count == 2)
        session.close()
    }

    // agent-chat-session-026
    @Test func reloadReplacesALiveRunningRow() async {
        let transport = Self.transport()
        let session = AgentChatSession(client: AgentClient(transport: transport), sessionId: Fixture.sessionId)
        var reader = ChatEventReader(session.events())
        _ = await reader.until { $0 == .stateChanged(.ready) }
        transport.push(AgentEnvelope(sessionId: Fixture.sessionId, seq: 1,
                                     event: .toolStarted(callId: "c1", tool: "hide", argumentsJSON: "{}")))
        _ = await reader.until { $0.upserted?.activity?.state == .running }

        let stored = Fixture.entry(inverse: true, callId: "c1")
        transport.route("GET", ["agent", "activity"], json: [stored])
        await session.reload()
        let events = await reader.until {
            if case .transcriptLoaded = $0 { return true }
            return false
        }
        let rows = transcript(events)
        #expect(rows.compactMap(\.activity?.state) == [.undoable])
        #expect(rows.first?.activity?.entryId == stored.id)
        session.close()
    }

    @Test func reloadHoldsEnvelopesThatArriveDuringItsRead() async {
        let transport = Self.transport()
        let session = AgentChatSession(client: AgentClient(transport: transport), sessionId: Fixture.sessionId)
        var reader = ChatEventReader(session.events())
        _ = await reader.until { $0 == .stateChanged(.ready) }

        let activityPath = ["agent", "activity"]
        transport.holdNext("GET", activityPath)
        let reload = Task { await session.reload() }
        while !transport.arrived("GET", activityPath) { await Task.yield() }
        // Arrives while the history read is still out.
        transport.push(AgentEnvelope(sessionId: Fixture.sessionId, seq: 1,
                                     event: .toolStarted(callId: "c1", tool: "hide", argumentsJSON: "{}")))
        try? await Task.sleep(for: .milliseconds(100))
        transport.release("GET", activityPath)
        await reload.value
        transport.push(AgentEnvelope(sessionId: Fixture.sessionId, seq: 2,
                                     event: .toolStarted(callId: "c2", tool: "hide", argumentsJSON: "{}")))

        let events = await reader.until { $0.upserted?.activity?.callId == "c2" }
        guard let loaded = events.firstIndex(where: {
            if case .transcriptLoaded = $0 { return true }
            return false
        }) else {
            Issue.record("no transcript: \(events)")
            return
        }
        // The envelope is applied after the snapshot, so the snapshot cannot erase it.
        let afterSnapshot = events[(loaded + 1)...].compactMap { $0.upserted?.activity?.callId }
        #expect(afterSnapshot == ["c1", "c2"])
        session.close()
    }

    @Test func aLaterSubscriberStartsFromTheTranscript() async {
        let transport = Self.transport(messages: [Fixture.message(1, .user, "hi")])
        let session = AgentChatSession(client: AgentClient(transport: transport), sessionId: Fixture.sessionId)
        var first = ChatEventReader(session.events())
        _ = await first.until { $0 == .stateChanged(.ready) }

        var second = ChatEventReader(session.events())
        transport.push(AgentEnvelope(sessionId: Fixture.sessionId, seq: 1,
                                     event: .toolStarted(callId: "c1", tool: "hide", argumentsJSON: "{}")))
        let events = await second.until { $0.upserted?.activity?.callId == "c1" }
        #expect(transcript(events).map(\.text) == ["hi"])
        session.close()
    }

    // agent-chat-session-032
    @Test func anotherClientsFailedTurnReadsItsTextForRetry() async {
        let transport = Self.transport()
        let session = AgentChatSession(client: AgentClient(transport: transport), sessionId: Fixture.sessionId)
        var reader = ChatEventReader(session.events())
        _ = await reader.until { $0 == .stateChanged(.ready) }

        // Another client sent this; no envelope carries it.
        transport.route("GET", ["agent", "sessions", Fixture.sessionId.uuidString],
                        json: Fixture.detail([Fixture.message(1, .user, "from the cli")]))
        transport.push(AgentEnvelope(sessionId: Fixture.sessionId, seq: 1, event: .turnFailed(message: "boom")))
        let events = await reader.until { $0.upserted?.role == .error }
        #expect(transcript(events).map(\.text) == ["from the cli"])
        #expect(events.last?.upserted?.detail == .retry(text: "from the cli"))
        session.close()
    }

    // agent-chat-session-027
    @Test func closeTwiceFinishesOnce() async {
        let transport = Self.transport()
        let session = AgentChatSession(client: AgentClient(transport: transport), sessionId: Fixture.sessionId)
        var reader = ChatEventReader(session.events())
        _ = await reader.until { $0 == .stateChanged(.ready) }
        session.close()
        session.close()
        #expect(await reader.take(10) == [.stateChanged(.closed)])
        #expect(await reader.next() == nil)
    }
}

// MARK: - Row updates from the host

@Suite("AgentChatSession row updates")
struct AgentChatSessionRowUpdateTests {

    // agent-chat-session-028
    @Test func upsertReplacesTheRowAndRecountsChanges() {
        var fold = AgentChatFold()
        let history = Fixture.history(activity: [Fixture.entry(inverse: true)])
        _ = fold.load(history, sessionId: Fixture.sessionId, now: Fixture.base)
        #expect(fold.status.changes == 1)
        guard var row = AgentChatFold.transcript(history, sessionId: Fixture.sessionId).first,
              var activity = row.activity else {
            Issue.record("no activity row")
            return
        }
        activity.state = .undone
        row.detail = .activity(activity)
        #expect(fold.upsert(row) == [.rowUpserted(row)])
        #expect(fold.status.changes == 0)
    }

    // agent-chat-session-029
    @Test func applyingAnApprovedRequestResolvesTheCard() {
        var fold = AgentChatFold()
        let request = Fixture.request()
        _ = fold.load(Fixture.history(approvals: [request]), sessionId: Fixture.sessionId, now: Fixture.base)
        #expect(fold.status.waitingForApproval == 1)
        var approved = request
        approved.status = .approved
        approved.resolvedBy = ChatApprovalRow.localApprover
        let events = fold.upsert(AgentChatFold.approvalRow(approved))
        #expect(events.first?.upserted?.approval?.state == .approved(by: "user"))
        #expect(fold.status.waitingForApproval == 0)
    }
}
