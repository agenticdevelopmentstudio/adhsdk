// Tests/AgenticDeveloperHubSDKAgentsTests/ActivityUndoTests.swift
import Testing
import Foundation
import AIPluginKit
@testable import AgenticDeveloperHubSDKAgents

@Suite("AgentHost activity and undo")
struct ActivityUndoTests {

    private func toolUse(_ id: String, _ name: String, _ arguments: String = "{}") -> AIStreamEvent {
        .toolUse(id: id, name: name, argumentsJSON: Data(arguments.utf8))
    }

    /// A script whose first round makes one call and whose second answers.
    private func oneCall(_ name: String, _ arguments: String = "{}") -> ScriptedRuntime {
        ScriptedRuntime(rounds: [
            [toolUse("c1", name, arguments), .end(stopReason: "tool_use")],
            [.textDelta("Done."), .end(stopReason: "end_turn")]
        ])
    }

    /// Runs one turn on a new `helper` session and returns the session and its events.
    private func runTurn(_ host: AgentHost) async throws -> (session: UUID, events: [AgentEvent]) {
        let session = try await host.createSession(agentId: "helper", title: nil)
        let events = await collect(try await host.send("Go", to: session.id)).map(\.event)
        return (session.id, events)
    }

    private let undoInverse = ToolInvocation(tool: "revert", argumentsJSON: #"{"target":"t1"}"#)

    /// A host with a mutating `change` tool whose inverse is `revert`, an
    /// undo-only tool, and the entry one external run of `change` recorded.
    private func hostWithEntry(
        revert: RecordingTool = RecordingTool(
            name: "revert", inverse: ToolInvocation(tool: "change", argumentsJSON: #"{"target":"t1"}"#))
    ) async throws -> (host: AgentHost, entry: ActivityEntry, revert: RecordingTool) {
        let change = RecordingTool(name: "change", inverse: undoInverse)
        let host = try makeHost(script: ScriptedRuntime(), tools: [change], undoTools: [revert])
        _ = try await host.runTool(
            "change", argumentsJSON: #"{"target":"t1","reason":"tidy"}"#, context: ToolCallContext(caller: "cli"))
        let entry = try #require(try host.activityLog.entries(limit: 10).first)
        return (host, entry, revert)
    }

    // MARK: - What a turn records

    @Test("an agent's mutation is reported and logged with actor agent")
    func testAgentMutationLoggedWithAgentActor() async throws {
        let change = RecordingTool(name: "change", inverse: undoInverse)
        let host = try makeHost(script: oneCall("change", #"{"reason":"tidy"}"#), tools: [change])
        let turn = try await runTurn(host)

        let reported = activityEntries(turn.events)
        #expect(reported.count == 1)
        let entry = try #require(reported.first)
        #expect(entry.actor == .agent)
        #expect(entry.agentId == "helper")
        #expect(entry.sessionId == turn.session)
        #expect(entry.tool == "change")
        #expect(try host.activityLog.entries(limit: 10).map(\.id) == [entry.id])
        #expect(try host.activityLog.entries(limit: 10, agentId: "helper").map(\.id) == [entry.id])
        #expect(try host.activityLog.entries(limit: 10, sessionId: turn.session).map(\.id) == [entry.id])
    }

    @Test("an entry carries the call's arguments, reason, summary and inverse")
    func testEntryCarriesReasonSummaryInverse() async throws {
        let change = RecordingTool(name: "change", inverse: undoInverse)
        let arguments = #"{"target":"t1","reason":"clear the clutter"}"#
        let host = try makeHost(script: oneCall("change", arguments), tools: [change])
        let entry = try #require(activityEntries(try await runTurn(host).events).first)

        #expect(entry.argumentsJSON == arguments)
        #expect(entry.reason == "clear the clutter")
        #expect(entry.summary == "Ran change")
        #expect(entry.inverse == undoInverse)
        #expect(entry.undoneAt == nil)
        #expect(entry.undoOf == nil)
    }

    @Test("a mutation with no reason is still logged, with no reason")
    func testMissingReasonStillLogged() async throws {
        let change = RecordingTool(name: "change")
        let host = try makeHost(script: oneCall("change", #"{"target":"t1"}"#), tools: [change])
        let entry = try #require(activityEntries(try await runTurn(host).events).first)
        #expect(entry.reason == nil)
        #expect(try host.activityLog.entries(limit: 10).map(\.id) == [entry.id])
    }

    @Test("a read tool is never logged")
    func testReadToolNotLogged() async throws {
        let look = RecordingTool(name: "look", mutating: false)
        let host = try makeHost(script: oneCall("look"), tools: [look])
        let turn = try await runTurn(host)
        #expect(look.runs.count == 1)
        #expect(activityEntries(turn.events).isEmpty)
        #expect(try host.activityLog.entries(limit: 10).isEmpty)
    }

    @Test("a mutation that throws is never logged")
    func testFailedMutationNotLogged() async throws {
        let change = RecordingTool(name: "change", failure: FakeToolFailure())
        let host = try makeHost(script: oneCall("change"), tools: [change])
        let turn = try await runTurn(host)
        #expect(change.runs.count == 1)
        #expect(activityEntries(turn.events).isEmpty)
        #expect(try host.activityLog.entries(limit: 10).isEmpty)
    }

    @Test("a mutation that reports no change is neither reported nor logged")
    func testUnchangedNotLogged() async throws {
        let change = RecordingTool(name: "change", changed: false)
        let host = try makeHost(script: oneCall("change"), tools: [change])
        let turn = try await runTurn(host)
        #expect(change.runs.count == 1)
        #expect(activityEntries(turn.events).isEmpty)
        #expect(try host.activityLog.entries(limit: 10).isEmpty)
    }

    // MARK: - Undo

    @Test("undo runs the entry's inverse with the inverse's arguments")
    func testUndoRunsInverse() async throws {
        let (host, entry, revert) = try await hostWithEntry()
        #expect(entry.actor == .external)
        _ = try await host.undo(entry.id, by: ToolCallContext(caller: "settings"))

        #expect(revert.runs.arguments == [#"{"target":"t1"}"#])
        #expect(revert.runs.contexts == [ToolCallContext(caller: "settings")])
    }

    @Test("an undo is logged as an entry of its own and the original is marked undone")
    func testUndoIsLoggedWithInverse() async throws {
        let (host, entry, _) = try await hostWithEntry()
        let result = try await host.undo(entry.id, by: ToolCallContext(caller: "settings"))

        let undo = result.undo
        #expect(undo.actor == .user)
        #expect(undo.agentId == "settings")
        #expect(undo.tool == "revert")
        #expect(undo.argumentsJSON == #"{"target":"t1"}"#)
        #expect(undo.reason == "Undo: Ran change")
        #expect(undo.summary == "Ran revert")
        #expect(undo.inverse == ToolInvocation(tool: "change", argumentsJSON: #"{"target":"t1"}"#))
        #expect(undo.undoOf == entry.id)

        #expect(result.undone.id == entry.id)
        #expect(result.undone.undoneBy == undo.id)
        #expect(result.undone.undoneAt != nil)
        let stored = try #require(try host.activityLog.entry(entry.id))
        #expect(stored.undoneBy == undo.id)
        #expect(stored.undoneAt != nil)
        #expect(try host.activityLog.entry(undo.id)?.undoOf == entry.id)
    }

    @Test("an undo by an agent is logged with actor agent and that agent's id")
    func undoByAgent() async throws {
        let (host, entry, _) = try await hostWithEntry()
        let session = UUID()
        let result = try await host.undo(
            entry.id, by: ToolCallContext(caller: AgentHost.agentCaller, agentId: "helper", sessionId: session))
        #expect(result.undo.actor == .agent)
        #expect(result.undo.agentId == "helper")
        #expect(result.undo.sessionId == session)
    }

    @Test("undoing an unknown entry throws notFound")
    func testUndoUnknownEntry() async throws {
        let (host, _, revert) = try await hostWithEntry()
        await #expect(throws: ActivityError.notFound) {
            _ = try await host.undo(UUID(), by: ToolCallContext(caller: "settings"))
        }
        #expect(revert.runs.count == 0)
    }

    @Test("undoing an entry twice throws alreadyUndone and runs the inverse once")
    func testDoubleUndoRefused() async throws {
        let (host, entry, revert) = try await hostWithEntry()
        _ = try await host.undo(entry.id, by: ToolCallContext(caller: "settings"))
        await #expect(throws: ActivityError.alreadyUndone) {
            _ = try await host.undo(entry.id, by: ToolCallContext(caller: "settings"))
        }
        #expect(revert.runs.count == 1)
        #expect(try host.activityLog.entries(limit: 10).count == 2)
    }

    @Test("a conflicting or missing target maps to conflict or targetNotFound, records nothing, and can be retried")
    func testConflictMapsToConflict() async throws {
        let conflicting = RecordingTool(
            name: "revert", failure: ClassifiedFailure(toolFailureKind: .conflict, message: "It changed since"))
        let (host, entry, _) = try await hostWithEntry(revert: conflicting)
        await #expect(throws: ActivityError.conflict("It changed since")) {
            _ = try await host.undo(entry.id, by: ToolCallContext(caller: "settings"))
        }
        #expect(try host.activityLog.entry(entry.id)?.undoneAt == nil)
        #expect(try host.activityLog.entries(limit: 10).count == 1)
        await #expect(throws: ActivityError.conflict("It changed since")) {
            _ = try await host.undo(entry.id, by: ToolCallContext(caller: "settings"))
        }
        #expect(conflicting.runs.count == 2)

        let missing = RecordingTool(
            name: "revert", failure: ClassifiedFailure(toolFailureKind: .notFound, message: "It is gone"))
        let (other, otherEntry, _) = try await hostWithEntry(revert: missing)
        await #expect(throws: ActivityError.targetNotFound("It is gone")) {
            _ = try await other.undo(otherEntry.id, by: ToolCallContext(caller: "settings"))
        }
    }

    @Test("any other inverse error propagates unchanged and marks nothing")
    func undoOtherErrorPropagates() async throws {
        let failing = RecordingTool(name: "revert", failure: FakeToolFailure())
        let (host, entry, _) = try await hostWithEntry(revert: failing)
        await #expect(throws: FakeToolFailure.self) {
            _ = try await host.undo(entry.id, by: ToolCallContext(caller: "settings"))
        }
        #expect(try host.activityLog.entry(entry.id)?.undoneAt == nil)
    }

    @Test("an entry with no inverse throws notInvertible")
    func testNoInverseRefused() async throws {
        let change = RecordingTool(name: "change")
        let host = try makeHost(script: ScriptedRuntime(), tools: [change])
        _ = try await host.runTool("change", argumentsJSON: "{}", context: ToolCallContext(caller: "cli"))
        let entry = try #require(try host.activityLog.entries(limit: 10).first)
        await #expect(throws: ActivityError.notInvertible) {
            _ = try await host.undo(entry.id, by: ToolCallContext(caller: "settings"))
        }
    }

    @Test("an inverse no tool provides throws unknownTool")
    func undoUnknownInverseTool() async throws {
        let change = RecordingTool(name: "change", inverse: ToolInvocation(tool: "missing", argumentsJSON: "{}"))
        let host = try makeHost(script: ScriptedRuntime(), tools: [change])
        _ = try await host.runTool("change", argumentsJSON: "{}", context: ToolCallContext(caller: "cli"))
        let entry = try #require(try host.activityLog.entries(limit: 10).first)
        await #expect(throws: AgentToolError.unknownTool("missing")) {
            _ = try await host.undo(entry.id, by: ToolCallContext(caller: "settings"))
        }
        #expect(try host.activityLog.entry(entry.id)?.undoneAt == nil)
    }

    @Test("undo skips the gate: an inverse set to never in every set still runs")
    func undoIsUngated() async throws {
        let unbump = RecordingTool(name: "unbump", permission: .never)
        let host = try makeHost(
            script: oneCall("bump", #"{"reason":"count it"}"#),
            tools: [EchoTool(), CounterTool(), FailingTool(), unbump],
            agentPermissions: ["bump": .auto, "unbump": .never])
        try await host.setPermission(.never, tool: "unbump", in: AgentHost.externalPermissionSet)
        let entry = try #require(activityEntries(try await runTurn(host).events).first)

        let result = try await host.undo(entry.id, by: ToolCallContext(caller: "settings"))
        #expect(unbump.runs.count == 1)
        #expect(result.undo.tool == "unbump")
        #expect(await host.pendingApprovals().isEmpty)
    }

    @Test("undo runs an undo-only tool the model never sees")
    func undoRunsUndoOnlyTool() async throws {
        let (host, entry, revert) = try await hostWithEntry()
        #expect(!host.tools.map(\.name).contains("revert"))
        _ = try await host.undo(entry.id, by: ToolCallContext(caller: "settings"))
        #expect(revert.runs.count == 1)
    }

    @Test("an undo's own entry can itself be undone")
    func undoTheUndo() async throws {
        let change = RecordingTool(name: "change", inverse: undoInverse)
        let revert = RecordingTool(
            name: "revert", inverse: ToolInvocation(tool: "change", argumentsJSON: #"{"target":"t1"}"#))
        let host = try makeHost(script: ScriptedRuntime(), tools: [change], undoTools: [revert])
        _ = try await host.runTool("change", argumentsJSON: "{}", context: ToolCallContext(caller: "cli"))
        let entry = try #require(try host.activityLog.entries(limit: 10).first)

        let first = try await host.undo(entry.id, by: ToolCallContext(caller: "settings"))
        let second = try await host.undo(first.undo.id, by: ToolCallContext(caller: "settings"))
        #expect(second.undo.tool == "change")
        #expect(second.undo.undoOf == first.undo.id)
        #expect(change.runs.arguments == ["{}", #"{"target":"t1"}"#])
    }
}
