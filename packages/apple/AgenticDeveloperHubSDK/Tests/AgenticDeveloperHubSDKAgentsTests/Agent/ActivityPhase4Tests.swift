// Tests/AgenticDeveloperHubSDKAgentsTests/Agent/ActivityPhase4Tests.swift
import Testing
import Foundation
import AIPluginKit
import AgenticDeveloperHubSDKDatabase
import GRDB
@testable import AgenticDeveloperHubSDKAgents

/// activity-log 1.1.0, vectors 026–031 and agent-host-077: refused asks, the
/// approval and the trigger on an entry, and `describe(arguments:)`.
@Suite("Activity phase 4: approvals and triggers")
struct ActivityApprovalTests {

    private func askTool() -> RecordingTool {
        RecordingTool(name: "change", permission: .ask, inverse: ToolInvocation(tool: "change", argumentsJSON: "{}"))
    }

    @Test("activity-log-026, agent-host-077: a denied ask is recorded before tool_finished and cannot be undone")
    func deniedAskRecorded() async throws {
        let arguments = #"{"id":"n1","reason":"tidy"}"#
        let tool = askTool()
        let host = try makePhase4Host(
            script: phase4Script("change", arguments: arguments), agents: [makeAgent()], tools: [tool])
        let turn = try await startPhase4Turn(host)
        let pending = try await firstPendingApproval(host)
        _ = try await host.resolveApproval(pending.id, approve: false, by: "user")
        let events = await turn.events.value

        let entries = try host.activityLog.entries(limit: -1)
        #expect(entries.count == 1)
        let entry = try #require(entries.first)
        #expect(entry.actor == .agent)
        #expect(entry.approval == ActivityApproval(
            requestId: pending.id.uuidString, outcome: .denied, answeredBy: "user"))
        #expect(entry.inverse == nil)
        #expect(entry.reason == "tidy")
        #expect(entry.summary == tool.describe(arguments: arguments))
        #expect(!entry.isUndoable)
        #expect(tool.runs.count == 0)

        let activityIndex = try #require(events.firstIndex { if case .activity = $0 { return true }; return false })
        let finishedIndex = try #require(events.firstIndex {
            if case .toolFinished(callId: "c1", _, _, _) = $0 { return true }
            return false
        })
        #expect(activityIndex < finishedIndex)
        let denied = AgentToolError.denied(tool: "change").localizedDescription
        #expect(events.contains(.toolFinished(callId: "c1", tool: "change", summary: "change failed", error: denied)))
        await #expect(throws: ActivityError.notInvertible) {
            _ = try await host.undo(entry.id, by: ToolCallContext(caller: "user"))
        }
    }

    @Test("activity-log-027: a timed-out ask is recorded as expired, by nobody")
    func expiredAskRecorded() async throws {
        let clock = ManualApprovalClock()
        let host = try makePhase4Host(
            script: phase4Script("change"), agents: [makeAgent()], tools: [askTool()],
            approvals: ApprovalBroker(clock: clock.approvalClock), approvalTimeout: .seconds(30))
        let turn = try await startPhase4Turn(host)
        let pending = try await firstPendingApproval(host)
        clock.advance(by: 31)
        let events = await turn.events.value

        let entry = try #require(try host.activityLog.entries(limit: -1).first)
        #expect(entry.approval == ActivityApproval(
            requestId: pending.id.uuidString, outcome: .expired, answeredBy: nil))
        #expect(entry.inverse == nil)
        let timedOut = AgentToolError.approvalTimedOut(tool: "change").localizedDescription
        #expect(events.contains(.toolFinished(callId: "c1", tool: "change", summary: "change failed", error: timedOut)))
    }

    @Test("activity-log-028: an approved ask that changes something carries the approval and its inverse")
    func approvedAskStamped() async throws {
        let host = try makePhase4Host(script: phase4Script("change"), agents: [makeAgent()], tools: [askTool()])
        let turn = try await startPhase4Turn(host)
        let pending = try await firstPendingApproval(host)
        _ = try await host.resolveApproval(pending.id, approve: true, by: "tester")
        let events = await turn.events.value

        let entry = try #require(activityEntries(events).first)
        #expect(entry.approval == ActivityApproval(
            requestId: pending.id.uuidString, outcome: .approved, answeredBy: "tester"))
        #expect(entry.inverse != nil)
        #expect(entry.isUndoable)
        #expect(try host.activityLog.entry(entry.id)?.approval == entry.approval)
    }

    @Test("activity-log-029: an auto call's entry has no approval")
    func autoCallHasNoApproval() async throws {
        let tool = RecordingTool(name: "change", inverse: ToolInvocation(tool: "change", argumentsJSON: "{}"))
        let host = try makePhase4Host(script: phase4Script("change"), agents: [makeAgent()], tools: [tool])
        let events = await (try await startPhase4Turn(host)).events.value
        let entry = try #require(activityEntries(events).first)
        #expect(entry.approval == nil)
    }

    @Test("activity-log-030: an arrival turn's entry has trigger notice; a chat turn's has none")
    func triggerStamped() async throws {
        let script = ScriptedRuntime(rounds: [
            [.toolUse(id: "a1", name: "change", argumentsJSON: Data("{}".utf8)), .end(stopReason: "tool_use")],
            [.textDelta("Done."), .end(stopReason: "end_turn")],
            [.toolUse(id: "b1", name: "change", argumentsJSON: Data("{}".utf8)), .end(stopReason: "tool_use")],
            [.textDelta("Done."), .end(stopReason: "end_turn")]
        ])
        var agent = makeAgent()
        agent.arrival = .before
        let tool = RecordingTool(name: "change")
        let host = try makePhase4Host(script: script, agents: [agent], tools: [tool])

        let input = TriggerInput(kind: "notice", title: "Build failed", payloadJSON: "{}")
        guard case .decided = await host.trigger(agentId: "helper", input: input) else {
            Issue.record("Expected the arrival turn to decide")
            return
        }
        _ = await (try await startPhase4Turn(host)).events.value

        let entries = try host.activityLog.entries(limit: -1)
        #expect(entries.count == 2)
        // Newest first: the chat turn's entry, then the arrival turn's.
        #expect(entries.map(\.trigger) == [nil, "notice"])
    }

    @Test("a denied external call is recorded with actor external")
    func deniedExternalRecorded() async throws {
        let host = try makePhase4Host(script: ScriptedRuntime(), agents: [makeAgent()], tools: [askTool()])
        let call = Task {
            try await host.runTool("change", argumentsJSON: "{}", context: ToolCallContext(caller: "mcp"))
        }
        let pending = try await firstPendingApproval(host)
        _ = try await host.resolveApproval(pending.id, approve: false, by: "user")
        await #expect(throws: AgentToolError.self) { _ = try await call.value }

        let entry = try #require(try host.activityLog.entries(limit: -1).first)
        #expect(entry.actor == .external)
        #expect(entry.agentId == "mcp")
        #expect(entry.approval?.outcome == .denied)
        #expect(entry.trigger == nil)
    }

    @Test("activity-log-036: a never refusal records nothing and yields no feed item")
    func neverRecordsNothing() async throws {
        let refused = RecordingTool(name: "change", permission: .never)
        let marker = RecordingTool(name: "marker")
        let host = try makePhase4Host(
            script: ScriptedRuntime(rounds: [
                [.toolUse(id: "c1", name: "change", argumentsJSON: Data("{}".utf8)),
                 .toolUse(id: "c2", name: "marker", argumentsJSON: Data("{}".utf8)),
                 .end(stopReason: "tool_use")],
                [.textDelta("Done."), .end(stopReason: "end_turn")]
            ]),
            agents: [makeAgent()], tools: [refused, marker])
        let feed = host.activityFeed()
        _ = await (try await startPhase4Turn(host)).events.value

        #expect(try host.activityLog.entries(limit: -1).map(\.tool) == ["marker"])
        // The first item is the marker's: the refusal yielded nothing before it.
        #expect(await take(1, from: feed).map(\.entry.tool) == ["marker"])
    }

    // MARK: - Wire and describe

    @Test("activity-log-031: approval and trigger are optional on decode and snake_case on encode")
    func entryWire() throws {
        // A whole-second time: the wire's ISO 8601 dates carry no fractional
        // seconds, so `Date()` would never survive the round trip below.
        let bare = ActivityEntry(
            occurredAt: Date(timeIntervalSince1970: 1_800_000_000), agentId: "a", sessionId: nil,
            tool: "archive", argumentsJSON: "{}", reason: nil, summary: "Archived")
        let bareJSON = try jsonObject(bare)
        #expect(bareJSON["approval"] == nil)
        #expect(bareJSON["trigger"] == nil)
        #expect(bareJSON["call_id"] == nil)
        let decoded = try AgentsJSON.decode(ActivityEntry.self, from: try AgentsJSON.encode(bare))
        #expect(decoded.approval == nil)
        #expect(decoded.trigger == nil)

        var full = bare
        full.approval = ActivityApproval(requestId: "r1", outcome: .denied, answeredBy: "user")
        full.trigger = "notice"
        let fullJSON = try jsonObject(full)
        let approval = try #require(fullJSON["approval"] as? [String: Any])
        #expect(approval["request_id"] as? String == "r1")
        #expect(approval["outcome"] as? String == "denied")
        #expect(approval["by"] as? String == "user")
        #expect(fullJSON["trigger"] as? String == "notice")
        #expect(try AgentsJSON.decode(ActivityEntry.self, from: try AgentsJSON.encode(full)) == full)
    }

    @Test("describe(arguments:) defaults to the tool name and its sorted, shortened arguments")
    func describeDefault() {
        let tool = CounterTool()
        #expect(tool.describe(arguments: #"{"reason":"tidy","id":3}"#) == #"bump(id: 3, reason: "tidy")"#)
        #expect(tool.describe(arguments: "not json") == "bump")
        #expect(tool.describe(arguments: "[1,2]") == "bump")
        let long = String(repeating: "x", count: 60)
        let described = tool.describe(arguments: #"{"note":"\#(long)"}"#)
        #expect(described.hasSuffix("…)"))
        #expect(described.count < 60)
    }
}

/// activity-log 1.1.0, vectors 032–035: the feed and the `agents-v3`
/// migration.
@Suite("Activity phase 4: the feed")
struct ActivityFeedTests {

    private func entry(_ tool: String = "archive") -> ActivityEntry {
        ActivityEntry(
            occurredAt: Date(timeIntervalSince1970: 1_800_000_000), actor: .agent, agentId: "a", sessionId: nil,
            tool: tool, argumentsJSON: "{}", reason: nil, summary: "Did \(tool)",
            inverse: ToolInvocation(tool: "restore", argumentsJSON: "{}"))
    }

    private func makeLog() throws -> ActivityLog {
        let database = try BoundedDatabase(path: ":memory:")
        _ = try AgentStore(database: database)
        return try ActivityLog(database: database)
    }

    @Test("activity-log-032: every open feed yields a record; a feed opened later does not replay it")
    func feedRecordedLiveMulti() async throws {
        let log = try makeLog()
        let first = log.feed()
        let second = log.feed()
        let recorded = entry("one")
        try log.record(recorded)
        let late = log.feed()
        try log.record(entry("two"))

        #expect(await take(1, from: first) == [ActivityFeedItem(kind: .recorded, entry: recorded)])
        #expect(await take(1, from: second) == [ActivityFeedItem(kind: .recorded, entry: recorded)])
        #expect(await take(1, from: late).map(\.entry.tool) == ["two"])
    }

    @Test("activity-log-033: an undo yields recorded (the undo entry), then undone (the original)")
    func feedUndoOrder() async throws {
        let tool = RecordingTool(name: "change", inverse: ToolInvocation(tool: "change", argumentsJSON: "{}"))
        let host = try makePhase4Host(script: ScriptedRuntime(), agents: [makeAgent()], tools: [tool])
        _ = try await host.runTool("change", argumentsJSON: "{}", context: ToolCallContext(caller: "mcp"))
        let original = try #require(try host.activityLog.entries(limit: -1).first)

        let feed = host.activityFeed()
        let result = try await host.undo(original.id, by: ToolCallContext(caller: "user"))
        let items = await take(2, from: feed)

        #expect(items.map(\.kind) == [.recorded, .undone])
        let undoEntry = try #require(items.first?.entry)
        #expect(undoEntry.undoOf == original.id)
        #expect(undoEntry.approval == nil)
        #expect(undoEntry.trigger == nil)
        let undone = try #require(items.last?.entry)
        #expect(undone.id == original.id)
        #expect(undone.undoneAt != nil)
        #expect(undone.undoneBy == undoEntry.id)
        #expect(result.undo.id == undoEntry.id)
        #expect(result.undone.id == original.id)
    }

    @Test("activity-log-035: cancelling one feed's consumer ends it; the other still receives")
    func feedTerminate() async throws {
        let log = try makeLog()
        let cancelled = log.feed()
        let open = log.feed()
        let consumer = Task {
            var count = 0
            for await _ in cancelled { count += 1 }
            return count
        }
        consumer.cancel()
        _ = await consumer.value
        let recorded = entry()
        try log.record(recorded)
        #expect(await take(1, from: open) == [ActivityFeedItem(kind: .recorded, entry: recorded)])
    }

    @Test("activity-log-034: agents-v3 adds approval and trigger; older rows read both as nil")
    func migrationAddsColumns() throws {
        let database = try BoundedDatabase(path: ":memory:")
        try AgentStore.migrator().migrate(database.writer, upTo: "agents-v2")
        let id = UUID()
        try database.write { conn in
            try conn.execute(
                sql: """
                    INSERT INTO agent_activity (id, occurred_at, actor, agent_id, tool, arguments, summary)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    """,
                arguments: [id.uuidString, 1_800_000_000.0, "agent", "a", "archive", "{}", "Archived"])
        }
        let before = try database.read { conn in try conn.columns(in: "agent_activity").map(\.name) }
        #expect(!before.contains("approval"))

        let log = try ActivityLog(database: database)
        let after = try database.read { conn in try conn.columns(in: "agent_activity").map(\.name) }
        #expect(after.contains("approval"))
        #expect(after.contains("trigger"))
        let old = try #require(try log.entry(id))
        #expect(old.approval == nil)
        #expect(old.trigger == nil)
        #expect(old.summary == "Archived")
    }
}
