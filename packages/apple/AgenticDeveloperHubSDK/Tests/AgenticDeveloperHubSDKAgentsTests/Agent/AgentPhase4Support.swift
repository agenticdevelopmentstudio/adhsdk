// Tests/AgenticDeveloperHubSDKAgentsTests/Agent/AgentPhase4Support.swift
//
// Helpers shared by the Phase 4 host, activity and handler suites: a host on
// two model entries (`smart` and `fast`, told apart by their API keys), a
// tool-calling script and a reader for the activity feed.
import Foundation
import AIPluginKit
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKAgents

enum Phase4Keys {
    static let smart = "smart-key"
    static let fast = "fast-key"
}

/// A host whose registry holds a `smart` entry (API key `smart-key`) and,
/// unless `withFast` is false, a `fast` one (`fast-key`), each with its own
/// thinking budget. Tools take their own default permissions.
func makePhase4Host(
    script: ScriptedRuntime,
    agents: [AgentDefinition],
    tools: [any AgentTool] = [],
    undoTools: [any AgentTool] = [],
    smartBudget: Int? = nil,
    fastBudget: Int? = nil,
    withFast: Bool = true,
    approvals: ApprovalBroker = ApprovalBroker(),
    approvalTimeout: Duration = AgentHost.defaultApprovalTimeout
) throws -> AgentHost {
    let registry = try makeRegistry(runtime: script.runtime)
    var smart = makeEntry(name: "Smart", roles: ["smart"])
    smart.thinkingBudgetTokens = smartBudget
    try registry.upsert(smart, secrets: ["apiKey": Phase4Keys.smart])
    if withFast {
        var fast = makeEntry(name: "Fast", roles: ["fast"])
        fast.thinkingBudgetTokens = fastBudget
        try registry.upsert(fast, secrets: ["apiKey": Phase4Keys.fast])
    }
    return try AgentHost(
        database: try BoundedDatabase(path: ":memory:"),
        registry: registry,
        tools: tools,
        defaults: agents,
        runtime: script.runtime,
        maxToolRounds: 16,
        undoTools: undoTools,
        approvals: approvals,
        approvalTimeout: approvalTimeout)
}

/// A script whose first round calls `tool` as `callId` and whose second answers.
func phase4Script(_ tool: String, callId: String = "c1", arguments: String = "{}") -> ScriptedRuntime {
    ScriptedRuntime(rounds: [
        [.toolUse(id: callId, name: tool, argumentsJSON: Data(arguments.utf8)), .end(stopReason: "tool_use")],
        [.textDelta("Done."), .end(stopReason: "end_turn")]
    ])
}

/// Starts a turn on a new session of `agentId`, as a chat turn or (with a
/// trigger) as an arrival turn, and collects it in the background.
func startPhase4Turn(
    _ host: AgentHost, agentId: String = "helper", trigger: String? = nil
) async throws -> (session: UUID, events: Task<[AgentEvent], Never>) {
    let session = try await host.createSession(agentId: agentId, title: nil)
    let stream = try await host.send("Go", to: session.id, trigger: trigger)
    return (session.id, Task { await collect(stream).map(\.event) })
}

/// The first `count` items of a feed, in order.
func take(_ count: Int, from feed: AsyncStream<ActivityFeedItem>) async -> [ActivityFeedItem] {
    var items: [ActivityFeedItem] = []
    guard count > 0 else { return items }
    for await item in feed {
        items.append(item)
        if items.count == count { break }
    }
    return items
}

/// `value` encoded with `AgentsJSON` and parsed back as a JSON object.
func jsonObject<T: Encodable>(_ value: T) throws -> [String: Any] {
    let data = try AgentsJSON.encode(value)
    return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
}
