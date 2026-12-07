// Tests/AgenticDeveloperHubSDKAgentsTests/Client/AgentClientTests.swift
//
// The agent-client recipe's vectors (agent-client-001…018) against a
// scripted transport.
import Foundation
import Testing
@testable import AgenticDeveloperHubSDKAgents

@Suite("AgentClient")
struct AgentClientTests {

    private let transport = ScriptedAgentTransport()
    private var client: AgentClient { AgentClient(transport: transport) }

    private static func definition(_ id: String = "notifications") -> AgentDefinition {
        AgentDefinition(id: id, name: "Notifications", prompt: "Be brief.", model: .role("smart"))
    }

    private static func session(_ id: UUID = UUID()) -> AgentSessionInfo {
        let time = Date(timeIntervalSince1970: 1_800_000_000)
        return AgentSessionInfo(id: id, agentId: "notifications", title: "Chat", createdAt: time, updatedAt: time)
    }

    private static func approval(_ id: UUID = UUID()) -> ApprovalRequest {
        let time = Date(timeIntervalSince1970: 1_800_000_000)
        return ApprovalRequest(
            id: id, createdAt: time, expiresAt: time.addingTimeInterval(120), actor: .agent, agentId: "notifications",
            caller: "notifications", sessionId: nil, tool: "hide", argumentsJSON: "{}", reason: nil)
    }

    private static func entry(_ id: UUID = UUID()) -> ActivityEntry {
        ActivityEntry(id: id, occurredAt: Date(timeIntervalSince1970: 1_800_000_000), agentId: "notifications",
                      sessionId: nil, tool: "hide", argumentsJSON: "{}", reason: nil, summary: "hid 1")
    }

    private func json(_ value: some Encodable, status: Int = 200) -> ScriptedAgentTransport.Answer {
        .reply(AgentTransportReply(status: status, body: (try? AgentsJSON.encode(value)) ?? Data()))
    }

    private func object(_ json: String) -> NSDictionary? {
        try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? NSDictionary
    }

    // agent-client-001
    @Test func agentGetsOneRouteWithNoQueryOrBody() async throws {
        transport.enqueue(json(Self.definition()))
        let agent = try await client.agent("notifications")
        #expect(agent.id == "notifications")
        #expect(transport.requests == [
            RecordedRequest(method: "GET", path: ["agent", "agents", "notifications"], query: [:], body: nil)
        ])
    }

    // agent-client-002
    @Test func saveAgentPutsTheWholeDefinition() async throws {
        let definition = Self.definition()
        var saved = definition
        saved.name = "Saved"
        transport.enqueue(json(saved))
        let reply = try await client.saveAgent(definition)
        #expect(reply.name == "Saved")
        let request = try #require(transport.requests.first)
        #expect(request.method == "PUT")
        #expect(request.path == ["agent", "agents", "notifications"])
        #expect(request.body == (try AgentsJSON.encode(definition)))
    }

    // agent-client-003
    @Test func defaultAgentDecodesTheHostsRefusal() async {
        transport.enqueue(status: 404, body: #"{"error":"no_default","message":"No default for 'x'"}"#)
        await #expect(throws: AgentClientError(status: 404, code: "no_default", message: "No default for 'x'")) {
            _ = try await client.defaultAgent("x")
        }
        #expect(transport.requests.first?.path == ["agent", "agents", "x", "default"])
    }

    // agent-client-004
    @Test func sessionsFilterByAgentOnlyWhenGiven() async throws {
        transport.enqueue(json([Self.session()]))
        transport.enqueue(json([Self.session()]))
        _ = try await client.sessions(agent: nil)
        _ = try await client.sessions(agent: "notifications")
        #expect(transport.requests.map(\.query) == [[:], ["agent": "notifications"]])
    }

    // agent-client-005
    @Test func createSessionPostsAgentAndTitle() async throws {
        let info = Self.session()
        transport.enqueue(json(info, status: 201))
        let created = try await client.createSession(agent: "notifications", title: "Chat")
        #expect(created == info)
        let request = try #require(transport.requests.first)
        #expect(request.method == "POST")
        #expect(request.path == ["agent", "sessions"])
        #expect(request.bodyObject == object(#"{"agent":"notifications","title":"Chat"}"#))
    }

    // agent-client-006
    @Test func sendReturnsOnAcceptWithoutDecoding() async throws {
        let id = UUID()
        transport.enqueue(status: 202)
        try await client.send(session: id, text: "hi")
        let request = try #require(transport.requests.first)
        #expect(request.path == ["agent", "sessions", id.uuidString, "messages"])
        #expect(request.bodyObject == object(#"{"text":"hi"}"#))
    }

    // agent-client-007
    @Test func setPermissionSendsTheValueOrAnExplicitNull() async throws {
        let info = ToolPermissionInfo(tool: "hide", permission: .ask, defaultPermission: .auto, overridden: true,
                                      mutating: true)
        transport.enqueue(json(info))
        transport.enqueue(json(info))
        _ = try await client.setPermission(set: "external", tool: "hide", permission: .ask)
        _ = try await client.setPermission(set: "external", tool: "hide", permission: nil)
        let requests = transport.requests
        #expect(requests.map(\.path) == Array(repeating: ["agent", "permissions", "external", "hide"], count: 2))
        #expect(requests.map(\.method) == ["PUT", "PUT"])
        #expect(requests[0].bodyObject == object(#"{"permission":"ask"}"#))
        #expect(requests[1].bodyObject == object(#"{"permission":null}"#))
    }

    // agent-client-008
    @Test func approveAndDenyNameTheApprover() async throws {
        let id = UUID()
        transport.enqueue(json(Self.approval(id)))
        transport.enqueue(json(Self.approval(id)))
        _ = try await client.approve(id, by: "Rooster app")
        _ = try await client.deny(id, by: "Rooster app")
        let requests = transport.requests
        #expect(requests.map { $0.path.last } == ["approve", "deny"])
        #expect(requests.allSatisfy { $0.path.dropLast() == ["agent", "approvals", id.uuidString] })
        #expect(requests.allSatisfy { $0.bodyObject == object(#"{"by":"Rooster app"}"#) })
    }

    // agent-client-009
    @Test func activityAlwaysSendsTheLimit() async throws {
        let session = UUID()
        transport.enqueue(json([Self.entry()]))
        _ = try await client.activity(limit: -1, agent: nil, session: session)
        #expect(transport.requests.first?.query == ["limit": "-1", "session": session.uuidString])
    }

    // agent-client-010
    @Test func undoNamesTheCallerAndDecodesAConflict() async throws {
        let id = UUID()
        transport.enqueue(status: 409, body: #"{"error":"conflict","message":"changed since"}"#)
        do {
            _ = try await client.undo(entry: id, caller: "Rooster app")
            Issue.record("undo did not throw")
        } catch let error as AgentClientError {
            #expect(error.status == 409)
            #expect(error.code == "conflict")
        }
        let request = try #require(transport.requests.first)
        #expect(request.path == ["agent", "activity", id.uuidString, "undo"])
        #expect(request.bodyObject == object(#"{"caller":"Rooster app"}"#))
    }

    // agent-client-011
    @Test func resolveSendsTheRoleAndReportsA404() async throws {
        transport.enqueue(status: 404)
        do {
            _ = try await client.resolve(role: "smart")
            Issue.record("resolve did not throw")
        } catch let error as AgentClientError {
            #expect(error.status == 404)
        }
        let request = try #require(transport.requests.first)
        #expect(request.path == ["models", "resolve"])
        #expect(request.query == ["role": "smart"])
    }

    // agent-client-012
    @Test func errorBodiesWithoutAMessageOrNotJSON() async {
        transport.enqueue(status: 500, body: "<html>oops</html>")
        await #expect(throws: AgentClientError(status: 500, code: "http_500", message: "")) {
            _ = try await client.agents()
        }
        transport.enqueue(status: 400, body: #"{"error":"bad","code":"bad_request"}"#)
        await #expect(throws: AgentClientError(status: 400, code: "bad_request", message: "bad")) {
            _ = try await client.agents()
        }
    }

    // agent-client-013
    @Test func aTransportFailureIsUnreachable() async {
        transport.enqueue(.fail(TransportDown()))
        do {
            _ = try await client.agents()
            Issue.record("agents did not throw")
        } catch let error as AgentClientError {
            #expect(error.status == 0)
            #expect(error.code == "unreachable")
            #expect(error.isUnreachable)
        } catch {
            Issue.record("unexpected \(error)")
        }
    }

    // agent-client-014
    @Test func cancellationPropagatesUnwrapped() async {
        transport.enqueue(.fail(CancellationError()))
        await #expect(throws: CancellationError.self) {
            _ = try await client.agents()
        }
    }

    // agent-client-015
    @Test func aSuccessThatDoesNotDecodeIsABadReply() async {
        transport.enqueue(status: 200, body: "[]")
        do {
            _ = try await client.agent("notifications")
            Issue.record("agent did not throw")
        } catch let error as AgentClientError {
            #expect(error.status == 200)
            #expect(error.code == "bad_reply")
        } catch {
            Issue.record("unexpected \(error)")
        }
    }

    // agent-client-016
    @Test func eventsAreTheTransportsInOrder() async {
        let session = UUID()
        let stream = client.events(session: session)
        for seq in 1...3 {
            transport.push(AgentEnvelope(sessionId: session, seq: seq, event: .textDelta("t\(seq)")))
        }
        var seqs: [Int] = []
        for await envelope in stream {
            seqs.append(envelope.seq)
            if seqs.count == 3 { break }
        }
        #expect(seqs == [1, 2, 3])
    }

    // agent-client-017
    @Test func describeRendersSortedArgumentsWithoutTheReason() {
        let summary = AgentClient.describe(
            tool: "set_urgency", argumentsJSON: #"{"ids":[1,2,3,4],"urgency":"fyi","reason":"r"}"#)
        #expect(summary == "ids=4 items, urgency=fyi")
        #expect(AgentClient.describe(tool: "t", argumentsJSON: #"{"ids":[1,2],"on":true,"n":null}"#)
                == "ids=[1, 2], n=null, on=true")
    }

    // agent-client-018
    @Test func describeTruncatesAndHandlesEmptyArguments() {
        let long = String(repeating: "x", count: 60)
        let summary = AgentClient.describe(tool: "t", argumentsJSON: #"{"title":"\#(long)"}"#)
        let value = String(summary.dropFirst("title=".count))
        #expect(value.count == 40)
        #expect(value.hasSuffix("…"))
        #expect(AgentClient.describe(tool: "t", argumentsJSON: "[]").isEmpty)
        #expect(AgentClient.describe(tool: "t", argumentsJSON: #"{"reason":"r"}"#).isEmpty)
    }
}
