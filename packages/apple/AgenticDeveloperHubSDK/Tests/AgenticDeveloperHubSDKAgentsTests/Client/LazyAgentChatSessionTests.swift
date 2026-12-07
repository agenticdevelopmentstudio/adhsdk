// Tests/AgenticDeveloperHubSDKAgentsTests/Client/LazyAgentChatSessionTests.swift
//
// The agent-chat-window recipe's session vectors (agent-chat-window-011…018):
// which session a chat window opens, and the lazy session that creates one on
// the first send. They run on a scripted transport.
import Foundation
import Testing
import AIPluginKit
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKAgents

private enum LazyFixture {
    static let agent = "notifications"
    static let createdId = UUID()
    static let base = Date(timeIntervalSince1970: 1_800_000_000)

    static func info(
        id: UUID = UUID(), agent: String = agent, title: String? = "Chat", updatedMinute: Int
    ) -> AgentSessionInfo {
        AgentSessionInfo(id: id, agentId: agent, title: title, createdAt: base,
                         updatedAt: base.addingTimeInterval(TimeInterval(updatedMinute * 60)))
    }

    static func detail(_ id: UUID, messages: [AgentMessage] = []) -> AgentSessionDetail {
        AgentSessionDetail(info: info(id: id, updatedMinute: 0), messages: messages)
    }

    static func messagesPath(_ id: UUID) -> [String] { ["agent", "sessions", id.uuidString, "messages"] }

    /// A transport that serves the history of session `id` and accepts its messages.
    static func transport(serving id: UUID, messages: [AgentMessage] = []) -> ScriptedAgentTransport {
        let transport = ScriptedAgentTransport()
        transport.route("GET", ["agent", "sessions", id.uuidString], json: detail(id, messages: messages))
        transport.route("GET", ["agent", "activity"], json: [ActivityEntry]())
        transport.route("GET", ["agent", "approvals"], json: [ApprovalRequest]())
        transport.route("POST", messagesPath(id), .reply(AgentTransportReply(status: 202, body: Data())))
        return transport
    }

    static func creates(_ transport: ScriptedAgentTransport) -> [RecordedRequest] {
        transport.requests.filter { $0.method == "POST" && $0.path == ["agent", "sessions"] }
    }
}

private extension ChatEvent {
    var upserted: ChatMessage? {
        if case .rowUpserted(let message) = self { return message }
        return nil
    }

    var isTranscript: Bool {
        if case .transcriptLoaded = self { return true }
        return false
    }

    var isUserMessage: Bool {
        if case .userMessage = self { return true }
        return false
    }
}

@Suite("Agent chat window sessions")
struct LazyAgentChatSessionTests {

    // agent-chat-window-011
    @Test func opensTheNewestChatThatIsNotAnArrival() {
        let older = LazyFixture.info(updatedMinute: 1)
        let arrival = LazyFixture.info(title: "Arrival: Build failed", updatedMinute: 5)
        let otherAgent = LazyFixture.info(agent: "someone-else", updatedMinute: 9)
        let opening = LazyAgentChatSession.openingSession(in: [arrival, older, otherAgent], agent: LazyFixture.agent)
        #expect(opening?.id == older.id)
    }

    // agent-chat-window-012
    @Test func opensNothingWithoutAChatSession() {
        #expect(LazyAgentChatSession.openingSession(in: [], agent: LazyFixture.agent) == nil)
        let arrivals = [LazyFixture.info(title: "Arrival: A", updatedMinute: 1),
                        LazyFixture.info(title: "Arrival: B", updatedMinute: 2)]
        #expect(LazyAgentChatSession.openingSession(in: arrivals, agent: LazyFixture.agent) == nil)
    }

    // agent-chat-window-013
    @Test func firstSendCreatesTheSessionThenSends() async {
        let transport = LazyFixture.transport(serving: LazyFixture.createdId)
        transport.route("POST", ["agent", "sessions"], status: 201,
                        json: LazyFixture.info(id: LazyFixture.createdId, updatedMinute: 0))
        let session = LazyAgentChatSession(client: AgentClient(transport: transport), agentId: LazyFixture.agent,
                                           sessionId: nil)
        var reader = ChatEventReader(session.events())
        _ = await reader.until { $0 == .stateChanged(.ready) }

        session.send("hi")
        let events = await reader.until { $0.isUserMessage }
        #expect(events.first == .stateChanged(.responding))
        #expect(events.contains { $0.isTranscript })
        #expect(!events.contains(.stateChanged(.ready)))
        guard case .userMessage(let message) = events.last else {
            Issue.record("no userMessage: \(events)")
            return
        }
        #expect(message.text == "hi")
        let creates = LazyFixture.creates(transport)
        #expect(creates.count == 1)
        #expect(creates.first?.bodyObject?["title"] as? String == "Chat")
        #expect(creates.first?.bodyObject?["agent"] as? String == LazyFixture.agent)
        await reader.untilStatus { $0.isWorking }
        let sent = { transport.requests.contains { $0.path == LazyFixture.messagesPath(LazyFixture.createdId) } }
        for _ in 0..<100 where !sent() {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(sent())
        #expect(session.sessionId == LazyFixture.createdId)
        session.close()
    }

    // agent-chat-window-014
    @Test func aFailedCreateOffersRetryAndTriesAgain() async {
        let transport = ScriptedAgentTransport()
        transport.route("POST", ["agent", "sessions"], .reply(AgentTransportReply(
            status: 500, body: Data(#"{"error":"internal","message":"boom"}"#.utf8))))
        let session = LazyAgentChatSession(client: AgentClient(transport: transport), agentId: LazyFixture.agent,
                                           sessionId: nil)
        var reader = ChatEventReader(session.events())
        _ = await reader.until { $0 == .stateChanged(.ready) }

        session.send("hi")
        let failed = await reader.until { $0 == .stateChanged(.ready) }
        #expect(failed.first == .stateChanged(.responding))
        let row = failed.compactMap(\.upserted).first
        #expect(row?.role == .error)
        #expect(row?.detail == .retry(text: "hi"))

        session.send("hi")
        _ = await reader.until { $0 == .stateChanged(.ready) }
        #expect(LazyFixture.creates(transport).count == 2)
        #expect(session.sessionId == nil)
        session.close()
    }

    // agent-chat-window-015
    @Test func aSendDuringTheCreateIsIgnored() async {
        let transport = LazyFixture.transport(serving: LazyFixture.createdId)
        transport.route("POST", ["agent", "sessions"], status: 201,
                        json: LazyFixture.info(id: LazyFixture.createdId, updatedMinute: 0))
        let session = LazyAgentChatSession(client: AgentClient(transport: transport), agentId: LazyFixture.agent,
                                           sessionId: nil)
        var reader = ChatEventReader(session.events())
        _ = await reader.until { $0 == .stateChanged(.ready) }

        session.send("one")
        session.send("two")
        _ = await reader.until { $0.isUserMessage }
        #expect(LazyFixture.creates(transport).count == 1)
        session.close()
    }

    // agent-chat-window-016
    @Test func beforeAnySendItIsEmptyAndReady() async {
        let transport = ScriptedAgentTransport()
        let session = LazyAgentChatSession(client: AgentClient(transport: transport), agentId: LazyFixture.agent,
                                           sessionId: nil)
        var reader = ChatEventReader(session.events())
        #expect(await reader.take(2) == [.transcriptLoaded([]), .stateChanged(.ready)])
        #expect(transport.requests.isEmpty)
        session.close()
    }

    // agent-chat-window-017
    @Test func anOpenedSessionForwardsItsTranscriptAndRowUpdates() async {
        let id = UUID()
        let stored = AgentMessage(seq: 1, message: AIChatMessage(role: .user, content: "earlier"),
                                  createdAt: LazyFixture.base)
        let transport = LazyFixture.transport(serving: id, messages: [stored])
        let session = LazyAgentChatSession(client: AgentClient(transport: transport), agentId: LazyFixture.agent,
                                           sessionId: id)
        #expect(session.sessionId == id)
        var reader = ChatEventReader(session.events())
        let loaded = await reader.until { $0 == .stateChanged(.ready) }
        guard case .transcriptLoaded(let messages) = loaded.first else {
            Issue.record("transcript is not first: \(loaded)")
            return
        }
        #expect(messages.map(\.text) == ["earlier"])

        let request = ApprovalRequest(
            id: UUID(), createdAt: LazyFixture.base, expiresAt: LazyFixture.base.addingTimeInterval(120),
            actor: .agent, agentId: LazyFixture.agent, caller: LazyFixture.agent, sessionId: id, tool: "hide",
            argumentsJSON: "{}", reason: "noisy", status: .approved, resolvedBy: ChatApprovalRow.localApprover)
        session.apply(request)
        let card = await reader.next()?.upserted
        #expect(card?.role == .approval)
        if case .approval(let row) = card?.detail {
            #expect(row.state == .approved(by: "user"))
        } else {
            Issue.record("no approval card")
        }
        session.close()
    }

    // agent-chat-window-018: a host's reload after a reconnect reads an opened
    // session's history again and shows it; before the first send there is
    // nothing to read.
    @Test func reloadReadsAnOpenedSessionAgainAndAnUnsentOneNot() async {
        let id = UUID()
        let transport = LazyFixture.transport(serving: id)
        let session = LazyAgentChatSession(client: AgentClient(transport: transport), agentId: LazyFixture.agent,
                                           sessionId: id)
        var reader = ChatEventReader(session.events())
        _ = await reader.until { $0 == .stateChanged(.ready) }
        let historyPath = ["agent", "sessions", id.uuidString]
        let reads = { transport.requests.filter { $0.method == "GET" && $0.path == historyPath }.count }
        let before = reads()

        await session.reload()

        #expect(reads() == before + 1)
        #expect(await reader.until { $0.isTranscript }.last?.isTranscript == true)
        session.close()

        let unsentTransport = ScriptedAgentTransport()
        let unsent = LazyAgentChatSession(client: AgentClient(transport: unsentTransport), agentId: LazyFixture.agent,
                                          sessionId: nil)
        await unsent.reload()
        #expect(unsentTransport.requests.isEmpty)
        unsent.close()
    }
}
