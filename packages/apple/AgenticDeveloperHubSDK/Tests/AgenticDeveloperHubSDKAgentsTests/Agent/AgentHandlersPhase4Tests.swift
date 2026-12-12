// Tests/AgenticDeveloperHubSDKAgentsTests/Agent/AgentHandlersPhase4Tests.swift
import Testing
import Foundation
import AIPluginKit
@testable import AgenticDeveloperHubSDKAgents

/// agent-handlers 1.4.0, vectors 067–071, 073 and 075: `agents/<id>/default`,
/// `activity/stream` and `arrival_model` on the wire. 072 (the keep-alive)
/// and 074 (XPC) belong to the transport, roosterd.
@Suite("AgentHandlers phase 4")
struct AgentHandlersPhase4Tests {

    private func shipped() -> AgentDefinition {
        var agent = makeAgent(id: "notifications")
        agent.arrivalModel = .role("fast")
        return agent
    }

    private func makeHandlers(tools: [any AgentTool] = []) throws -> (AgentHandlers, AgentHost) {
        let host = try makePhase4Host(script: ScriptedRuntime(), agents: [shipped()], tools: tools)
        return (AgentHandlers(host: host), host)
    }

    private func get(_ handlers: AgentHandlers, _ path: String) async -> HandlerResponse {
        await handlers.handle(HandlerRequest(method: "GET", path: path))
    }

    private func put(_ handlers: AgentHandlers, _ path: String, _ object: [String: Any]) async throws
        -> HandlerResponse {
        await handlers.handle(HandlerRequest(method: "PUT", path: path, body: try jsonBody(object)))
    }

    private let smartModel: [String: Any] = ["type": "role", "role": "smart"]

    // MARK: - agents/<id>/default

    @Test("agent-handlers-067, 069: the default is the shipped definition; agents/<id> the stored one")
    func defaultRoute() async throws {
        let (handlers, host) = try makeHandlers()
        let edited = try await put(
            handlers, "agents/notifications", ["name": "Mine", "prompt": "Edited.", "model": smartModel])
        #expect(edited.status == 200)

        let reply = await get(handlers, "agents/notifications/default")
        #expect(reply.status == 200)
        let fallback = try AgentsJSON.decode(AgentDefinition.self, from: body(reply))
        #expect(fallback == shipped())
        let wire = try #require(try JSONSerialization.jsonObject(with: body(reply)) as? [String: Any])
        #expect((wire["arrival_model"] as? [String: Any])?["role"] as? String == "fast")

        let storedReply = await get(handlers, "agents/notifications")
        let stored = try AgentsJSON.decode(AgentDefinition.self, from: body(storedReply))
        #expect(stored.prompt == "Edited.")
        #expect(try await host.agent("notifications")?.prompt == "Edited.")
    }

    @Test("agent-handlers-068: an agent with no shipped default answers 404 no_default")
    func noDefault() async throws {
        let (handlers, _) = try makeHandlers()
        _ = try await put(handlers, "agents/mine", ["name": "Mine", "prompt": "p", "model": smartModel])
        let reply = await get(handlers, "agents/mine/default")
        #expect(reply.status == 404)
        #expect(errorCode(reply) == "no_default")
    }

    @Test("an agent whose id is default is reached through agents/default")
    func agentNamedDefault() async throws {
        let (handlers, _) = try makeHandlers()
        _ = try await put(handlers, "agents/default", ["name": "D", "prompt": "p", "model": smartModel])
        let reply = await get(handlers, "agents/default")
        #expect(reply.status == 200)
        #expect(try AgentsJSON.decode(AgentDefinition.self, from: body(reply)).id == "default")
    }

    @Test("agent-handlers-075: PUT stores arrival_model; a PUT without it clears it")
    func arrivalModelOnTheWire() async throws {
        let (handlers, host) = try makeHandlers()
        let set = try await put(handlers, "agents/notifications", [
            "name": "N", "prompt": "p", "model": smartModel, "arrival_model": ["type": "role", "role": "fast"]
        ])
        #expect(set.status == 200)
        #expect(try await host.agent("notifications")?.arrivalModel == .role("fast"))
        let read = try #require(
            try JSONSerialization.jsonObject(with: body(await get(handlers, "agents/notifications"))) as? [String: Any])
        #expect(read["arrival_model"] != nil)

        _ = try await put(handlers, "agents/notifications", ["name": "N", "prompt": "p", "model": smartModel])
        #expect(try await host.agent("notifications")?.arrivalModel == nil)
    }

    // MARK: - activity/stream

    @Test("agent-handlers-070, 071, 073: activity/stream is the live feed: recorded, then recorded and undone")
    func activityStream() async throws {
        let tool = RecordingTool(name: "change", inverse: ToolInvocation(tool: "change", argumentsJSON: "{}"))
        let (handlers, host) = try makeHandlers(tools: [tool])
        // An entry recorded before the stream opens is never replayed.
        _ = try await host.runTool("change", argumentsJSON: "{}", context: ToolCallContext(caller: "early"))

        let reply = await get(handlers, "activity/stream")
        #expect(reply.status == 200)
        guard case .activity(let feed) = reply else {
            Issue.record("Expected the activity feed")
            return
        }
        _ = try await host.runTool("change", argumentsJSON: "{}", context: ToolCallContext(caller: "late"))
        let recorded = await take(1, from: feed)
        #expect(recorded.map(\.kind) == [.recorded])
        let entry = try #require(recorded.first?.entry)
        #expect(entry.agentId == "late")
        // The table keeps the time as seconds since 1970, a Double, and a
        // `Date` keeps seconds since 2001, so the read can differ from the
        // fed entry in the last bit; everything else is the same.
        var stored = try #require(try host.activityLog.entry(entry.id))
        #expect(abs(stored.occurredAt.timeIntervalSince(entry.occurredAt)) < 0.000_001)
        stored.occurredAt = entry.occurredAt
        #expect(stored == entry)

        let undo = await handlers.handle(HandlerRequest(
            method: "POST", path: "activity/\(entry.id.uuidString)/undo", body: try jsonBody(["caller": "user"])))
        #expect(undo.status == 200)
        let afterUndo = await take(2, from: feed)
        #expect(afterUndo.map(\.kind) == [.recorded, .undone])
        #expect(afterUndo.first?.entry.undoOf == entry.id)
        #expect(afterUndo.last?.entry.id == entry.id)
        #expect(afterUndo.last?.entry.undoneAt != nil)
        #expect(afterUndo.last?.entry.undoneBy == afterUndo.first?.entry.id)
    }

    @Test("HandlerResponse.activity answers status 200")
    func activityStatus() {
        let (stream, continuation) = AsyncStream.makeStream(of: ActivityFeedItem.self)
        continuation.finish()
        #expect(HandlerResponse.activity(stream).status == 200)
    }
}
