// Tests/AgenticDeveloperHubSDKAgentsTests/AgentGateTests.swift
import Testing
import Foundation
import AIPluginKit
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKAgents

@Suite("AgentHost gate")
struct AgentGateTests {

    private func toolUse(_ id: String, _ name: String, _ arguments: String = "{}") -> AIStreamEvent {
        .toolUse(id: id, name: name, argumentsJSON: Data(arguments.utf8))
    }

    /// A script whose first round calls each of `calls` and whose second answers.
    private func script(_ calls: [(id: String, name: String, arguments: String)]) -> ScriptedRuntime {
        ScriptedRuntime(rounds: [
            calls.map { toolUse($0.id, $0.name, $0.arguments) } + [.end(stopReason: "tool_use")],
            [.textDelta("Done."), .end(stopReason: "end_turn")]
        ])
    }

    private func failed(_ callId: String, _ tool: String, _ error: AgentToolError) -> AgentEvent {
        .toolFinished(callId: callId, tool: tool, summary: "\(tool) failed", error: error.localizedDescription)
    }

    private func approvalEvents(
        _ events: [AgentEvent]
    ) -> (requested: [ApprovalRequest], resolved: [ApprovalRequest]) {
        var requested: [ApprovalRequest] = []
        var resolved: [ApprovalRequest] = []
        for event in events {
            if case .approvalRequested(let request) = event { requested.append(request) }
            if case .approvalResolved(let request) = event { resolved.append(request) }
        }
        return (requested, resolved)
    }

    /// Starts a turn on a new `helper` session and collects it in the background.
    private func startTurn(
        _ host: AgentHost
    ) async throws -> (session: UUID, events: Task<[AgentEvent], Never>) {
        let session = try await host.createSession(agentId: "helper", title: nil)
        let stream = try await host.send("Go", to: session.id)
        return (session.id, Task { await collect(stream).map(\.event) })
    }

    // MARK: - auto, never, defaults

    @Test("auto runs the tool without opening an approval")
    func testAutoRunsWithoutAsking() async throws {
        let tool = RecordingTool(name: "t", permission: .auto)
        let host = try makeHost(script: script([("c1", "t", "{}")]), tools: [tool], agentPermissions: [:])
        let turn = try await startTurn(host)
        let events = await turn.events.value

        #expect(tool.runs.count == 1)
        #expect(events.contains(.toolFinished(callId: "c1", tool: "t", summary: "Ran t", error: nil)))
        #expect(approvalEvents(events).requested.isEmpty)
        #expect(await host.pendingApprovals().isEmpty)
        #expect(events.last == .turnFinished(stopReason: "end_turn"))
    }

    @Test("ask suspends the call and emits approval_requested before the tool runs")
    func testAskSuspendsAndEmitsApprovalRequested() async throws {
        let tool = RecordingTool(name: "t", permission: .ask)
        let host = try makeHost(
            script: script([("c1", "t", #"{"reason":"tidy up"}"#)]), tools: [tool], agentPermissions: [:])
        let turn = try await startTurn(host)

        let pending = try await firstPendingApproval(host)
        #expect(tool.runs.count == 0)
        #expect(pending.status == .pending)
        #expect(pending.actor == .agent)
        #expect(pending.agentId == "helper")
        #expect(pending.caller == AgentHost.agentCaller)
        #expect(pending.sessionId == turn.session)
        #expect(pending.tool == "t")
        #expect(pending.reason == "tidy up")
        #expect(pending.argumentsJSON == #"{"reason":"tidy up"}"#)

        try await host.resolveApproval(pending.id, approve: true, by: "tester")
        let events = await turn.events.value
        let started = try #require(events.firstIndex { if case .toolStarted = $0 { return true }; return false })
        let requested = try #require(events.firstIndex(of: .approvalRequested(pending)))
        let finished = try #require(events.firstIndex {
            if case .toolFinished = $0 { return true }
            return false
        })
        #expect(started < requested)
        #expect(requested < finished)
    }

    @Test("never refuses the call without running the tool or asking")
    func testNeverRefusesWithoutRunning() async throws {
        let tool = RecordingTool(name: "t", permission: .auto)
        let host = try makeHost(
            script: script([("c1", "t", "{}")]), tools: [tool], agents: [makeAgent()], agentPermissions: ["t": .never])
        let turn = try await startTurn(host)
        let events = await turn.events.value

        #expect(tool.runs.count == 0)
        #expect(events.contains(failed("c1", "t", .refused(tool: "t"))))
        #expect(approvalEvents(events).requested.isEmpty)
        #expect(events.last == .turnFinished(stopReason: "end_turn"))
        let results = try #require(try await host.session(turn.session)).messages.filter { $0.role == "tool_result" }
        #expect(results.map(\.toolIsError) == [true])
        #expect(results.first?.content.contains("refused: t is set to never") == true)
    }

    @Test("a tool the agent sets nothing for gets its own default")
    func testUnsetPermissionUsesToolDefault() async throws {
        let open = RecordingTool(name: "open", permission: .auto)
        let closed = RecordingTool(name: "closed", permission: .never)
        let host = try makeHost(
            script: script([("c1", "open", "{}"), ("c2", "closed", "{}")]), tools: [open, closed],
            agentPermissions: [:])
        let events = try await startTurn(host).events.value

        #expect(open.runs.count == 1)
        #expect(closed.runs.count == 0)
        #expect(events.contains(failed("c2", "closed", .refused(tool: "closed"))))
        let permissions = try await host.permissions(in: "helper")
        #expect(permissions.map(\.permission) == [.auto, .never])
        #expect(permissions.allSatisfy { !$0.overridden })
    }

    @Test("a permission changed mid-turn applies to the next call of the same turn")
    func testPermissionChangeAppliesToNextCall() async throws {
        let gatekeeper = RecordingTool(name: "gatekeeper", permission: .ask, mutating: false)
        let target = RecordingTool(name: "t", permission: .auto)
        let script = ScriptedRuntime(rounds: [
            [toolUse("c1", "gatekeeper"), .end(stopReason: "tool_use")],
            [toolUse("c2", "t"), .end(stopReason: "tool_use")],
            [.textDelta("Done."), .end(stopReason: "end_turn")]
        ])
        let host = try makeHost(script: script, tools: [gatekeeper, target], agentPermissions: [:])
        let turn = try await startTurn(host)

        let pending = try await firstPendingApproval(host)
        try await host.setPermission(.never, tool: "t", in: "helper")
        try await host.resolveApproval(pending.id, approve: true, by: "tester")
        let events = await turn.events.value

        #expect(gatekeeper.runs.count == 1)
        #expect(target.runs.count == 0)
        #expect(events.contains(failed("c2", "t", .refused(tool: "t"))))
    }

    @Test("a read tool set to never is refused, in a turn and through runTool")
    func testReadToolSetToNeverIsRefused() async throws {
        let read = RecordingTool(name: "look", permission: .auto, mutating: false)
        let host = try makeHost(
            script: script([("c1", "look", "{}")]), tools: [read], agentPermissions: ["look": .never])
        let events = try await startTurn(host).events.value
        #expect(events.contains(failed("c1", "look", .refused(tool: "look"))))

        try await host.setPermission(.never, tool: "look", in: AgentHost.externalPermissionSet)
        await #expect(throws: AgentToolError.refused(tool: "look")) {
            _ = try await host.runTool("look", argumentsJSON: "{}", context: ToolCallContext(caller: "cli"))
        }
        #expect(read.runs.count == 0)
    }

    // MARK: - ask outcomes

    @Test("an approved call runs the tool, emits approval_resolved and the turn goes on")
    func testAskApprovedRunsAndResumes() async throws {
        let tool = RecordingTool(name: "t", permission: .ask)
        let host = try makeHost(script: script([("c1", "t", "{}")]), tools: [tool], agentPermissions: [:])
        let turn = try await startTurn(host)

        let pending = try await firstPendingApproval(host)
        let approved = try await host.resolveApproval(pending.id, approve: true, by: "tester")
        let events = await turn.events.value

        #expect(approved.status == .approved)
        #expect(tool.runs.count == 1)
        #expect(approvalEvents(events).resolved == [approved])
        #expect(events.contains(.toolFinished(callId: "c1", tool: "t", summary: "Ran t", error: nil)))
        #expect(events.last == .turnFinished(stopReason: "end_turn"))
        #expect(await host.pendingApprovals().isEmpty)
    }

    @Test("a denied call goes back to the model as denied, and the turn goes on")
    func testAskDeniedResumesWithDenial() async throws {
        let tool = RecordingTool(name: "t", permission: .ask)
        let host = try makeHost(script: script([("c1", "t", "{}")]), tools: [tool], agentPermissions: [:])
        let turn = try await startTurn(host)

        let pending = try await firstPendingApproval(host)
        let denied = try await host.resolveApproval(pending.id, approve: false, by: "tester")
        let events = await turn.events.value

        #expect(denied.status == .denied)
        #expect(tool.runs.count == 0)
        #expect(approvalEvents(events).resolved == [denied])
        #expect(events.contains(failed("c1", "t", .denied(tool: "t"))))
        #expect(events.last == .turnFinished(stopReason: "end_turn"))
    }

    @Test("an unanswered approval expires at its timeout: the call times out and the approval closes")
    func testAskTimeoutResumesAndClosesApproval() async throws {
        let clock = ManualApprovalClock()
        let tool = RecordingTool(name: "t", permission: .ask)
        let host = try makeHost(
            script: script([("c1", "t", "{}")]), tools: [tool], agentPermissions: [:],
            approvals: ApprovalBroker(clock: clock.approvalClock), approvalTimeout: .seconds(30))
        let turn = try await startTurn(host)

        let pending = try await firstPendingApproval(host)
        #expect(pending.expiresAt == pending.createdAt.addingTimeInterval(30))
        clock.advance(by: 31)
        let events = await turn.events.value

        #expect(tool.runs.count == 0)
        #expect(events.contains(failed("c1", "t", .approvalTimedOut(tool: "t"))))
        #expect(approvalEvents(events).resolved.map(\.status) == [.expired])
        #expect(await host.approval(pending.id)?.status == .expired)
        #expect(await host.pendingApprovals().isEmpty)
        await #expect(throws: ApprovalError.self) {
            try await host.resolveApproval(pending.id, approve: true, by: "late")
        }
        #expect(tool.runs.count == 0)
    }

    @Test("approving the same request twice runs the tool once")
    func testApprovedToolRunsOnce() async throws {
        let tool = RecordingTool(name: "t", permission: .ask)
        let host = try makeHost(script: script([("c1", "t", "{}")]), tools: [tool], agentPermissions: [:])
        let turn = try await startTurn(host)

        let pending = try await firstPendingApproval(host)
        let first = try await host.resolveApproval(pending.id, approve: true, by: "tester")
        let second = try await host.resolveApproval(pending.id, approve: true, by: "tester")
        _ = await turn.events.value

        #expect(first == second)
        #expect(tool.runs.count == 1)
    }

    @Test("several asks in one turn each open and wait for their own approval")
    func testSeveralAsksInOneTurnEachGetApproval() async throws {
        let tool = RecordingTool(name: "t", permission: .ask)
        let host = try makeHost(
            script: script([("c1", "t", #"{"n":1}"#), ("c2", "t", #"{"n":2}"#)]), tools: [tool], agentPermissions: [:])
        let turn = try await startTurn(host)

        let first = try await firstPendingApproval(host)
        #expect(first.argumentsJSON == #"{"n":1}"#)
        try await host.resolveApproval(first.id, approve: true, by: "tester")
        let second = try await eventually { await host.pendingApprovals().first { $0.id != first.id } }
        #expect(second.argumentsJSON == #"{"n":2}"#)
        #expect(tool.runs.count == 1)
        try await host.resolveApproval(second.id, approve: true, by: "tester")
        let events = await turn.events.value

        #expect(tool.runs.arguments == [#"{"n":1}"#, #"{"n":2}"#])
        #expect(approvalEvents(events).requested.map(\.id) == [first.id, second.id])
        #expect(approvalEvents(events).resolved.map(\.status) == [.approved, .approved])
    }

    @Test("turns in two sessions wait on their own approvals")
    func testConcurrentTurnsWaitIndependently() async throws {
        let tool = RecordingTool(name: "t", permission: .ask)
        let script = ScriptedRuntime(rounds: [
            [toolUse("c1", "t"), .end(stopReason: "tool_use")],
            [toolUse("c1", "t"), .end(stopReason: "tool_use")]
        ])
        let host = try makeHost(script: script, tools: [tool], agentPermissions: [:])
        let first = try await startTurn(host)
        let second = try await startTurn(host)

        let pending = try await eventually { () -> [ApprovalRequest]? in
            let all = await host.pendingApprovals()
            return all.count == 2 ? all : nil
        }
        let forFirst = try #require(pending.first { $0.sessionId == first.session })
        let forSecond = try #require(pending.first { $0.sessionId == second.session })
        try await host.resolveApproval(forSecond.id, approve: true, by: "tester")
        let secondEvents = await second.events.value
        #expect(tool.runs.contexts.map(\.sessionId) == [second.session])
        #expect(await host.pendingApprovals().map(\.id) == [forFirst.id])

        try await host.resolveApproval(forFirst.id, approve: false, by: "tester")
        let firstEvents = await first.events.value
        #expect(firstEvents.contains(failed("c1", "t", .denied(tool: "t"))))
        #expect(secondEvents.contains(.toolFinished(callId: "c1", tool: "t", summary: "Ran t", error: nil)))
        #expect(tool.runs.count == 1)
    }

    @Test("a tool that throws after its approval goes back to the model as an error")
    func testToolErrorAfterApprovalIsError() async throws {
        let tool = RecordingTool(name: "t", permission: .ask, failure: FakeToolFailure())
        let host = try makeHost(script: script([("c1", "t", "{}")]), tools: [tool], agentPermissions: [:])
        let turn = try await startTurn(host)

        let pending = try await firstPendingApproval(host)
        try await host.resolveApproval(pending.id, approve: true, by: "tester")
        let events = await turn.events.value

        #expect(tool.runs.count == 1)
        #expect(events.contains(.toolFinished(callId: "c1", tool: "t", summary: "t failed", error: "The tool broke")))
        #expect(activityEntries(events).isEmpty)
        #expect(try host.activityLog.entries(limit: 10).isEmpty)
        #expect(events.last == .turnFinished(stopReason: "end_turn"))
    }

    @Test("a refused call is neither reported nor logged; a denied one is logged with no inverse")
    func testRefusedOrDeniedCallNotLogged() async throws {
        let refused = RecordingTool(name: "refused", permission: .never)
        let denied = RecordingTool(name: "denied", permission: .ask)
        let host = try makeHost(
            script: script([("c1", "refused", "{}"), ("c2", "denied", "{}")]), tools: [refused, denied],
            agentPermissions: [:])
        let turn = try await startTurn(host)

        let pending = try await firstPendingApproval(host)
        try await host.resolveApproval(pending.id, approve: false, by: "tester")
        let events = await turn.events.value

        #expect(events.contains(failed("c1", "refused", .refused(tool: "refused"))))
        #expect(events.contains(failed("c2", "denied", .denied(tool: "denied"))))
        // Phase 4 (activity-log-026): a denied `ask` is recorded, with its
        // approval and no inverse; a `never` refusal still is not.
        let reported = activityEntries(events)
        #expect(reported.map(\.tool) == ["denied"])
        #expect(reported.first?.approval?.outcome == .denied)
        #expect(reported.first?.approval?.answeredBy == "tester")
        #expect(reported.first?.inverse == nil)
        #expect(try host.activityLog.entries(limit: 10).map(\.tool) == ["denied"])
    }

    // MARK: - Cancellation and the external path

    @Test("interrupting a turn that waits on an approval expires it and ends the turn as interrupted")
    func interruptWhileAsking() async throws {
        let tool = RecordingTool(name: "t", permission: .ask)
        let host = try makeHost(script: script([("c1", "t", "{}")]), tools: [tool], agentPermissions: [:])
        let turn = try await startTurn(host)

        let pending = try await firstPendingApproval(host)
        await host.interrupt(turn.session)
        let events = await turn.events.value

        #expect(events.last == .turnFinished(stopReason: "interrupted"))
        // gate-wait-cancel: the cancelled wait still tells the session its
        // request resolved, as expired, so no client keeps a stale card.
        let resolved = approvalEvents(events).resolved
        #expect(resolved.map(\.id) == [pending.id])
        #expect(resolved.map(\.status) == [.expired])
        #expect(tool.runs.count == 0)
        let closed = try await eventually {
            await host.approval(pending.id).flatMap { $0.status == .expired ? $0 : nil }
        }
        #expect(closed.status == .expired)
    }

    @Test("an external ask opens an approval with actor external and no session event")
    func externalAsk() async throws {
        let tool = RecordingTool(name: "t", permission: .ask)
        let host = try makeHost(script: ScriptedRuntime(), tools: [tool])
        let session = try await host.createSession(agentId: "helper", title: nil)
        let tail = await host.events(session.id)
        let run = Task {
            try await host.runTool(
                "t", argumentsJSON: "{}", context: ToolCallContext(caller: "cli", sessionId: session.id))
        }

        let pending = try await firstPendingApproval(host)
        #expect(pending.actor == .external)
        #expect(pending.caller == "cli")
        #expect(pending.sessionId == nil)
        try await host.resolveApproval(pending.id, approve: true, by: "tester")
        let outcome = try await run.value
        #expect(outcome.summary == "Ran t")
        try await host.deleteSession(session.id)
        let events = await collect(tail).map(\.event)
        #expect(approvalEvents(events).requested.isEmpty)
        #expect(activityEntries(events).map(\.actor) == [.external])
    }

    @Test("runTool checks the permission set it is given")
    func runToolNamedSet() async throws {
        let tool = RecordingTool(name: "t", permission: .ask)
        let host = try makeHost(script: ScriptedRuntime(), tools: [tool], agentPermissions: ["t": .auto])
        let outcome = try await host.runTool(
            "t", argumentsJSON: "{}", context: ToolCallContext(caller: "cli"), permissionSet: "helper")
        #expect(outcome.summary == "Ran t")
        await #expect(throws: AgentHostError.agentNotFound("ghost")) {
            _ = try await host.runTool(
                "t", argumentsJSON: "{}", context: ToolCallContext(caller: "cli"), permissionSet: "ghost")
        }
        #expect(tool.runs.count == 1)
    }
}
