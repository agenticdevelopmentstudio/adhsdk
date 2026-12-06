// Tests/AgenticDeveloperHubSDKAgentsTests/AgentEventTests.swift
import Testing
import Foundation
import AIPluginKit
@testable import AgenticDeveloperHubSDKAgents

@Suite("AgentEvent JSON")
struct AgentEventTests {

    private static let activity = ActivityEntry(
        id: UUID(), occurredAt: Date(timeIntervalSince1970: 1_700_000_000), agentId: "helper",
        sessionId: UUID(), tool: "bump", argumentsJSON: #"{"reason":"r"}"#, reason: "r", summary: "Bumped")

    // Whole seconds, because the wire's ISO 8601 dates drop fractions.
    private static let approval = ApprovalRequest(
        createdAt: Date(timeIntervalSince1970: 1_700_000_000), expiresAt: Date(timeIntervalSince1970: 1_700_000_120),
        actor: .agent, agentId: "helper", caller: "agent", sessionId: UUID(), tool: "bump",
        argumentsJSON: #"{"reason":"r"}"#, reason: "r")

    private static let resolvedApproval: ApprovalRequest = {
        var request = approval
        request.status = .approved
        request.resolvedAt = Date(timeIntervalSince1970: 1_700_000_030)
        request.resolvedBy = "mike"
        return request
    }()

    private static let externalApproval = ApprovalRequest(
        createdAt: Date(timeIntervalSince1970: 1_700_000_000), expiresAt: Date(timeIntervalSince1970: 1_700_000_120),
        actor: .external, agentId: nil, caller: "claude-code", sessionId: nil, tool: "bump",
        argumentsJSON: "{}", reason: nil, status: .expired, resolvedAt: Date(timeIntervalSince1970: 1_700_000_120))

    static let events: [AgentEvent] = [
        .textDelta("Hello"),
        .thinkingDelta("Hmm"),
        .toolStarted(callId: "c1", tool: "echo", argumentsJSON: #"{"text":"x"}"#),
        .toolFinished(callId: "c1", tool: "echo", summary: "Echoed", error: nil),
        .toolFinished(callId: "c2", tool: "broken", summary: "broken failed", error: "boom"),
        .activity(activity),
        .usage(AIUsage(inputTokens: 1, outputTokens: 2, cacheReadTokens: 3, cacheWriteTokens: 4)),
        .approvalRequested(approval),
        .approvalResolved(resolvedApproval),
        .approvalResolved(externalApproval),
        .turnFinished(stopReason: "end_turn"),
        .turnFinished(stopReason: nil),
        .turnFailed(message: "No model")
    ]

    @Test("every event round-trips", arguments: events)
    func roundTrips(_ event: AgentEvent) throws {
        let data = try AgentsJSON.encode(event)
        #expect(try AgentsJSON.decode(AgentEvent.self, from: data) == event)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["type"] as? String == event.type)
    }

    @Test("the wire is flat snake_case")
    func wireKeys() throws {
        let started = try object(.toolStarted(callId: "c1", tool: "echo", argumentsJSON: "{}"))
        #expect(Set(started.keys) == ["type", "call_id", "tool", "arguments"])
        #expect(started["type"] as? String == "tool_started")

        let usage = try object(.usage(AIUsage(inputTokens: 5)))
        #expect(usage["input_tokens"] as? Int == 5)
        #expect(usage["cache_write_tokens"] as? Int == 0)

        let finished = try object(.turnFinished(stopReason: "end_turn"))
        #expect(finished["stop_reason"] as? String == "end_turn")

        let activity = try object(.activity(Self.activity))
        #expect(activity["agent_id"] as? String == "helper")
        #expect(activity["at"] != nil)
        #expect(activity["session_id"] != nil)
    }

    @Test("approval events carry the request's fields flat and snake_case")
    func approvalWireKeys() throws {
        let requested = try object(.approvalRequested(Self.approval))
        #expect(requested["type"] as? String == "approval_requested")
        #expect(Set(requested.keys) == [
            "type", "id", "created_at", "expires_at", "actor", "agent_id", "caller", "session_id",
            "tool", "arguments", "reason", "status"
        ])
        #expect(requested["status"] as? String == "pending")
        #expect(requested["actor"] as? String == "agent")
        #expect(requested["arguments"] as? String == #"{"reason":"r"}"#)

        let resolved = try object(.approvalResolved(Self.resolvedApproval))
        #expect(resolved["type"] as? String == "approval_resolved")
        #expect(resolved["status"] as? String == "approved")
        #expect(resolved["resolved_by"] as? String == "mike")
        #expect(resolved["resolved_at"] != nil)

        let external = try object(.approvalResolved(Self.externalApproval))
        #expect(external["agent_id"] == nil)
        #expect(external["session_id"] == nil)
        #expect(external["reason"] == nil)
        #expect(external["resolved_by"] == nil)
        #expect(external["actor"] as? String == "external")
        #expect(!AgentEvent.approvalRequested(Self.approval).isTerminal)
        #expect(!AgentEvent.approvalResolved(Self.resolvedApproval).isTerminal)
    }

    @Test("only turn_finished and turn_failed are terminal")
    func terminal() {
        #expect(AgentEvent.turnFinished(stopReason: nil).isTerminal)
        #expect(AgentEvent.turnFailed(message: "x").isTerminal)
        #expect(!AgentEvent.textDelta("x").isTerminal)
    }

    @Test("an unknown type does not decode")
    func unknownType() {
        #expect(throws: DecodingError.self) {
            try AgentsJSON.decode(AgentEvent.self, from: #"{"type":"mystery"}"#)
        }
    }

    @Test("the envelope carries session_id, seq and the event")
    func envelope() throws {
        let envelope = AgentEnvelope(sessionId: UUID(), seq: 7, event: .textDelta("x"))
        let data = try AgentsJSON.encode(envelope)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(object.keys) == ["session_id", "seq", "event"])
        #expect(try AgentsJSON.decode(AgentEnvelope.self, from: data) == envelope)
    }

    @Test("text deltas of one session merge, keeping the later seq")
    func mergesDeltas() {
        let session = UUID()
        let first = AgentEnvelope(sessionId: session, seq: 1, event: .textDelta("Hel"))
        let second = AgentEnvelope(sessionId: session, seq: 2, event: .textDelta("lo"))
        let merged = AgentEnvelope.merging(first, second)
        #expect(merged == AgentEnvelope(sessionId: session, seq: 2, firstSeq: 1, event: .textDelta("Hello")))
        let third = AgentEnvelope(sessionId: session, seq: 3, event: .textDelta("!"))
        #expect(merged.flatMap { AgentEnvelope.merging($0, third) }
            == AgentEnvelope(sessionId: session, seq: 3, firstSeq: 1, event: .textDelta("Hello!")))
        let thinkA = AgentEnvelope(sessionId: session, seq: 3, event: .thinkingDelta("a"))
        let thinkB = AgentEnvelope(sessionId: session, seq: 4, event: .thinkingDelta("b"))
        #expect(AgentEnvelope.merging(thinkA, thinkB)?.event == .thinkingDelta("ab"))
    }

    @Test("mixed kinds, other events and other sessions never merge")
    func refusesOtherMerges() {
        let session = UUID()
        let text = AgentEnvelope(sessionId: session, seq: 1, event: .textDelta("a"))
        let thinking = AgentEnvelope(sessionId: session, seq: 2, event: .thinkingDelta("b"))
        let done = AgentEnvelope(sessionId: session, seq: 3, event: .turnFinished(stopReason: nil))
        let elsewhere = AgentEnvelope(sessionId: UUID(), seq: 2, event: .textDelta("b"))
        #expect(AgentEnvelope.merging(text, thinking) == nil)
        #expect(AgentEnvelope.merging(text, done) == nil)
        #expect(AgentEnvelope.merging(text, elsewhere) == nil)
    }

    private func object(_ event: AgentEvent) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: AgentsJSON.encode(event)) as? [String: Any])
    }
}
