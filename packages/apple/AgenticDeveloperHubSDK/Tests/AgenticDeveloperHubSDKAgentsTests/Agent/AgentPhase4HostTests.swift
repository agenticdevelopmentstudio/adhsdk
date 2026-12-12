// Tests/AgenticDeveloperHubSDKAgentsTests/Agent/AgentPhase4HostTests.swift
import Testing
import Foundation
import AIPluginKit
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKAgents

/// agent-host 1.7.0, vectors 066–076: the arrival model, thinking
/// inheritance, the default lookup, the feed and the `activity` event.
@Suite("AgentHost phase 4")
struct AgentPhase4HostTests {

    private let input = TriggerInput(kind: "notice", title: "Build failed", payloadJSON: #"{"id":"n1"}"#)

    private func agent(
        arrivalModel: ModelSelector? = nil, thinking: Int? = nil, arrival: ArrivalMode = .off
    ) -> AgentDefinition {
        var agent = makeAgent(thinking: thinking)
        agent.arrivalModel = arrivalModel
        agent.arrival = arrival
        return agent
    }

    // MARK: - Arrival model

    @Test("agent-host-066: arrival_model encodes when set and decodes as nil when absent")
    func arrivalModelWire() throws {
        let encoded = try jsonObject(agent(arrivalModel: .role("fast")))
        let selector = try #require(encoded["arrival_model"] as? [String: Any])
        #expect(selector["type"] as? String == "role")
        #expect(selector["role"] as? String == "fast")
        #expect(try jsonObject(agent())["arrival_model"] == nil)

        let stored = #"{"id":"x","name":"X","prompt":"p","model":{"type":"role","role":"smart"}}"#
        #expect(try AgentsJSON.decode(AgentDefinition.self, from: Data(stored.utf8)).arrivalModel == nil)
        let camel = #"{"id":"x","name":"X","prompt":"p","model":{"type":"role","role":"smart"},"#
            + #""arrivalModel":{"type":"role","role":"fast"}}"#
        #expect(try AgentsJSON.decode(AgentDefinition.self, from: Data(camel.utf8)).arrivalModel == .role("fast"))
    }

    @Test("agent-host-067: a triggered turn runs on the arrival model, a chat turn on the agent's model")
    func arrivalModelUse() async throws {
        let script = ScriptedRuntime()
        let host = try makePhase4Host(
            script: script, agents: [agent(arrivalModel: .role("fast"), arrival: .before)])

        guard case .decided = await host.trigger(agentId: "helper", input: input) else {
            Issue.record("Expected the arrival turn to decide")
            return
        }
        #expect(script.plugin.builtContexts.last?.config.apiKey == Phase4Keys.fast)

        let session = try await host.createSession(agentId: "helper", title: nil)
        _ = await collect(try await host.send("Hi", to: session.id))
        #expect(script.plugin.builtContexts.last?.config.apiKey == Phase4Keys.smart)
    }

    @Test("agent-host-068: an arrival model no entry satisfies fails the turn with no fallback")
    func arrivalModelUnresolvable() async throws {
        let script = ScriptedRuntime()
        let host = try makePhase4Host(script: script, agents: [agent(arrivalModel: .role("absent"))])
        let turn = try await startPhase4Turn(host, trigger: "notice")
        let events = await turn.events.value

        guard case .turnFailed(let message) = events.last else {
            Issue.record("Expected turn_failed, got \(String(describing: events.last))")
            return
        }
        #expect(message.contains("role 'absent'"))
        #expect(script.plugin.builtContexts.isEmpty)
        #expect(script.roundsStarted == 0)
    }

    @Test("an agent with no arrival model runs a triggered turn on its own model")
    func noArrivalModelUsesAgentModel() async throws {
        let script = ScriptedRuntime()
        let host = try makePhase4Host(script: script, agents: [agent()])
        _ = await (try await startPhase4Turn(host, trigger: "notice")).events.value
        #expect(script.plugin.builtContexts.last?.config.apiKey == Phase4Keys.smart)
    }

    // MARK: - Thinking

    private func context(
        thinking: Int?, smartBudget: Int?, fastBudget: Int? = nil, trigger: String? = nil,
        arrivalModel: ModelSelector? = nil
    ) async throws -> AIChatContext {
        let script = ScriptedRuntime()
        let host = try makePhase4Host(
            script: script, agents: [agent(arrivalModel: arrivalModel, thinking: thinking)],
            smartBudget: smartBudget, fastBudget: fastBudget)
        _ = await (try await startPhase4Turn(host, trigger: trigger)).events.value
        return try #require(script.plugin.builtContexts.last)
    }

    @Test("agent-host-069: no definition budget inherits the entry's")
    func thinkingInherits() async throws {
        let context = try await context(thinking: nil, smartBudget: 2000)
        #expect(context.thinkingBudgetTokens == 2000)
        #expect(context.maxTokens == 6096)
    }

    @Test("agent-host-070: a definition budget of 0 turns thinking off")
    func thinkingZeroIsOff() async throws {
        let context = try await context(thinking: 0, smartBudget: 2000)
        #expect(context.thinkingBudgetTokens == nil)
        #expect(context.maxTokens == 4096)
    }

    @Test("agent-host-071: a positive budget is used as is; a negative one counts as 0")
    func thinkingExplicitAndNegative() async throws {
        let explicit = try await context(thinking: 1500, smartBudget: 2000)
        #expect(explicit.thinkingBudgetTokens == 1500)
        #expect(explicit.maxTokens == 5596)
        let negative = try await context(thinking: -5, smartBudget: 2000)
        #expect(negative.thinkingBudgetTokens == nil)
        #expect(negative.maxTokens == 4096)
    }

    // The vector's 800 is below `ModelEntry.thinkingBudgetRange` (1024...),
    // which the registry refuses, so the arrival entry holds 1200.
    @Test("agent-host-072: an arrival turn inherits the arrival entry's budget")
    func thinkingArrivalEntry() async throws {
        let context = try await context(
            thinking: nil, smartBudget: 3000, fastBudget: 1200, trigger: "notice", arrivalModel: .role("fast"))
        #expect(context.thinkingBudgetTokens == 1200)
        #expect(context.config.apiKey == Phase4Keys.fast)
    }

    @Test("the thinking rule: nil inherits, 0 or less is off, N is N")
    func thinkingRule() {
        #expect(AgentHost.thinkingBudget(agent: nil, entry: 2000) == 2000)
        #expect(AgentHost.thinkingBudget(agent: nil, entry: nil) == nil)
        #expect(AgentHost.thinkingBudget(agent: 0, entry: 2000) == nil)
        #expect(AgentHost.thinkingBudget(agent: -5, entry: 2000) == nil)
        #expect(AgentHost.thinkingBudget(agent: 1500, entry: 2000) == 1500)
    }

    // MARK: - Default agent

    @Test("agent-host-073: defaultAgent answers the built-in definition, never the edited one")
    func defaultAgentLookup() async throws {
        let shipped = agent(arrivalModel: .role("fast"))
        let host = try makePhase4Host(script: ScriptedRuntime(), agents: [shipped])
        var edited = shipped
        edited.prompt = "Edited."
        edited.arrivalModel = nil
        try await host.save(edited)

        #expect(host.defaultAgent("helper") == shipped)
        #expect(try await host.agent("helper") == edited)
        #expect(host.defaultAgent("nope") == nil)
    }

    // MARK: - Feed and the activity event

    @Test("agent-host-075: the feed yields the entry the turn emitted, as recorded")
    func feedCarriesTurnEntry() async throws {
        let tool = RecordingTool(name: "change", inverse: ToolInvocation(tool: "change", argumentsJSON: "{}"))
        let host = try makePhase4Host(script: phase4Script("change"), agents: [agent()], tools: [tool])
        let feed = host.activityFeed()
        let events = await (try await startPhase4Turn(host)).events.value

        let emitted = try #require(activityEntries(events).first)
        let items = await take(1, from: feed)
        #expect(items.map(\.kind) == [.recorded])
        var stored = emitted
        stored.callId = nil
        #expect(items.first?.entry == stored)
    }

    @Test("agent-host-076: the activity event carries call_id, actor and undoable")
    func activityEventWire() async throws {
        let tool = RecordingTool(name: "change", inverse: ToolInvocation(tool: "change", argumentsJSON: "{}"))
        let host = try makePhase4Host(
            script: phase4Script("change", callId: "call-7"), agents: [agent()], tools: [tool])
        let events = await (try await startPhase4Turn(host)).events.value
        let entry = try #require(activityEntries(events).first)
        #expect(entry.callId == "call-7")

        let wire = try jsonObject(AgentEvent.activity(entry))
        #expect(wire["type"] as? String == "activity")
        #expect(wire["call_id"] as? String == "call-7")
        #expect(wire["actor"] as? String == "agent")
        #expect(wire["undoable"] as? Bool == true)
        #expect(wire["inverse"] != nil)

        let decoded = try AgentsJSON.decode(AgentEvent.self, from: try AgentsJSON.encode(AgentEvent.activity(entry)))
        // The wire's ISO 8601 `at` carries whole seconds, so the entry comes
        // back with its time truncated to the second.
        var sent = entry
        sent.occurredAt = Date(timeIntervalSince1970: entry.occurredAt.timeIntervalSince1970.rounded(.down))
        #expect(decoded == .activity(sent))
        #expect(try host.activityLog.entry(entry.id)?.callId == nil)
    }
}
