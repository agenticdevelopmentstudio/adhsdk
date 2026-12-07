// Tests/AgenticDeveloperHubSDKAgentsTests/AgentTriggerTests.swift
import Testing
import Foundation
import AIPluginKit
@testable import AgenticDeveloperHubSDKAgents

@Suite("AgentHost triggers")
struct AgentTriggerTests {

    private let input = TriggerInput(kind: "notice", title: "Build failed", payloadJSON: #"{"id":"n1"}"#)

    private func toolUse(_ id: String, _ name: String, _ arguments: String = "{}") -> AIStreamEvent {
        .toolUse(id: id, name: name, argumentsJSON: Data(arguments.utf8))
    }

    /// `makeAgent()` acting on arrivals as `arrival`, with a `before` deadline.
    private func arrivalAgent(
        id: String = "helper", arrival: ArrivalMode, deadline: Double = 5, model: ModelSelector = .role("smart"),
        enabled: Bool = true
    ) -> AgentDefinition {
        var agent = makeAgent(id: id, model: model, enabled: enabled)
        agent.arrival = arrival
        agent.deadlineSeconds = deadline
        return agent
    }

    private func sessionCount(_ host: AgentHost) async throws -> Int {
        try await host.sessions(agentId: nil).count
    }

    // MARK: - Skipping

    @Test("an unknown agent, a disabled one and the mode off are skipped with no session")
    func skips() async throws {
        let host = try makeHost(
            script: ScriptedRuntime(),
            agents: [
                arrivalAgent(id: "helper", arrival: .off),
                arrivalAgent(id: "sleepy", arrival: .after, enabled: false),
                arrivalAgent(id: "eager", arrival: .after)
            ])

        #expect(await host.trigger(agentId: "ghost", input: input) == .skipped("No agent with id 'ghost'"))
        #expect(await host.trigger(agentId: "sleepy", input: input) == .skipped("The agent 'sleepy' is disabled"))
        #expect(await host.trigger(agentId: "helper", input: input)
            == .skipped("The agent 'helper' does not act on arrivals"))
        #expect(await host.trigger(agentId: "eager", input: input, mode: .off)
            == .skipped("The agent 'eager' does not act on arrivals"))
        #expect(await host.trigger(agentId: AgentHost.externalPermissionSet, input: input)
            == .skipped("No agent with id 'external'"))
        #expect(try await sessionCount(host) == 0)
    }

    @Test("a mode passed to trigger overrides the agent's stored arrival")
    func modeOverride() async throws {
        let host = try makeHost(script: ScriptedRuntime(), agents: [arrivalAgent(arrival: .off)])
        let outcome = await host.trigger(agentId: "helper", input: input, mode: .before)
        guard case .decided(let decision) = outcome else {
            Issue.record("Expected a decision, got \(outcome)")
            return
        }
        #expect(decision.text == "done")
    }

    // MARK: - after

    @Test("after starts a turn in a new Arrival session and returns at once")
    func afterStarts() async throws {
        let host = try makeHost(script: ScriptedRuntime(), agents: [arrivalAgent(arrival: .after)])
        let outcome = await host.trigger(agentId: "helper", input: input)
        guard case .started(let session) = outcome else {
            Issue.record("Expected started, got \(outcome)")
            return
        }

        let detail = try await eventually { () -> AgentSessionDetail? in
            let detail = try await host.session(session)
            return detail?.messages.last?.role == "assistant" ? detail : nil
        }
        #expect(detail.info.title == "Arrival: Build failed")
        #expect(detail.info.agentId == "helper")
        #expect(detail.messages.first?.role == "user")
        #expect(detail.messages.first?.content == AgentHost.arrivalMessage(input))
        let message = AgentHost.arrivalMessage(input)
        #expect(message.contains("kind: notice"))
        #expect(message.contains(#"{"id":"n1"}"#))
        #expect(message.contains("Give a reason on every change you make."))
    }

    // MARK: - before

    @Test("before waits for the turn and returns its decision with the text joined")
    func beforeDecides() async throws {
        let script = ScriptedRuntime(rounds: [
            [.textDelta("Archive "), .textDelta("it."), .end(stopReason: "end_turn")]
        ])
        let host = try makeHost(script: script, agents: [arrivalAgent(arrival: .before)])
        let outcome = await host.trigger(agentId: "helper", input: input)
        guard case .decided(let decision) = outcome else {
            Issue.record("Expected a decision, got \(outcome)")
            return
        }
        #expect(decision.text == "Archive it.")
        #expect(decision.stopReason == "end_turn")
        #expect(try await host.session(decision.sessionId)?.info.title == "Arrival: Build failed")
    }

    @Test("before past its deadline interrupts the turn and returns timedOut")
    func testBeforeTimesOutAndInterrupts() async throws {
        let script = ScriptedRuntime(hang: true)
        let host = try makeHost(script: script, agents: [arrivalAgent(arrival: .before, deadline: 0.2)])
        let started = ContinuousClock.now
        let outcome = await host.trigger(agentId: "helper", input: input)
        guard case .timedOut(let session) = outcome else {
            Issue.record("Expected timedOut, got \(outcome)")
            return
        }
        #expect(ContinuousClock.now - started < .seconds(4))
        // The interrupted turn ends; a new one can start on the session.
        _ = try await eventually { () -> Bool? in
            do {
                _ = try await host.send("Again", to: session)
                await host.interrupt(session)
                return true
            } catch AgentHostError.turnInProgress(_) {
                return nil
            }
        }
    }

    @Test("a deadline of zero or less interrupts at once")
    func zeroDeadline() async throws {
        let host = try makeHost(
            script: ScriptedRuntime(hang: true), agents: [arrivalAgent(arrival: .before, deadline: 0)])
        let outcome = await host.trigger(agentId: "helper", input: input)
        guard case .timedOut = outcome else {
            Issue.record("Expected timedOut, got \(outcome)")
            return
        }
    }

    @Test("a before turn that fails returns failed with the turn's message")
    func testBeforeTurnFailureReturnsFailed() async throws {
        let script = ScriptedRuntime(rounds: [[toolUse("c1", "echo"), .end(stopReason: "tool_use")]])
        let host = try makeHost(script: script, agents: [arrivalAgent(arrival: .before)], maxToolRounds: 1)
        let outcome = await host.trigger(agentId: "helper", input: input)
        #expect(outcome == .failed("The agent used tools for 1 rounds without answering"))
    }

    @Test("an agent with no model to run returns failed")
    func testNoModelReturnsFailed() async throws {
        // A config selector naming no entry: a role nobody holds would fall
        // back to the enabled entry makeHost adds (model-role-fallback), and a
        // config selector never falls back (model-config-no-fallback).
        let host = try makeHost(
            script: ScriptedRuntime(),
            agents: [arrivalAgent(arrival: .before, model: .config(id: UUID(), model: nil))])
        let outcome = await host.trigger(agentId: "helper", input: input)
        #expect(outcome == .failed("No model is available: add and enable one in the model registry"))
    }

    @Test("an approval a before turn waits on expires at the deadline")
    func testAskInsideBeforeExpiresAtDeadline() async throws {
        let tool = RecordingTool(name: "t", permission: .ask)
        let script = ScriptedRuntime(rounds: [[toolUse("c1", "t"), .end(stopReason: "tool_use")]])
        let host = try makeHost(
            script: script, tools: [tool], agents: [arrivalAgent(arrival: .before, deadline: 0.5)],
            agentPermissions: [:])
        let run = Task { await host.trigger(agentId: "helper", input: input) }

        let pending = try await firstPendingApproval(host)
        guard case .timedOut = await run.value else {
            Issue.record("Expected timedOut")
            return
        }
        let closed = try await eventually {
            await host.approval(pending.id).flatMap { $0.status == .expired ? $0 : nil }
        }
        #expect(closed.resolvedBy == nil)
        #expect(tool.runs.count == 0)
        #expect(await host.pendingApprovals().isEmpty)
    }

    @Test("a change an arrival turn makes is logged with actor agent in the arrival session")
    func testTriggerMutationLoggedAsAgent() async throws {
        let change = RecordingTool(name: "change")
        let script = ScriptedRuntime(rounds: [
            [toolUse("c1", "change", #"{"reason":"it is noise"}"#), .end(stopReason: "tool_use")],
            [.textDelta("Archived."), .end(stopReason: "end_turn")]
        ])
        let host = try makeHost(script: script, tools: [change], agents: [arrivalAgent(arrival: .before)])
        let outcome = await host.trigger(agentId: "helper", input: input)
        guard case .decided(let decision) = outcome else {
            Issue.record("Expected a decision, got \(outcome)")
            return
        }
        let entry = try #require(try host.activityLog.entries(limit: 10).first)
        #expect(entry.actor == .agent)
        #expect(entry.agentId == "helper")
        #expect(entry.sessionId == decision.sessionId)
        #expect(entry.reason == "it is noise")
        #expect(decision.text == "Archived.")
    }

    // MARK: - arrivalAgents

    @Test("arrivalAgents lists the enabled agents that act on arrivals")
    func arrivalAgentsFilter() async throws {
        let host = try makeHost(
            script: ScriptedRuntime(),
            agents: [
                arrivalAgent(id: "helper", arrival: .off),
                arrivalAgent(id: "sleepy", arrival: .after, enabled: false),
                arrivalAgent(id: "eager", arrival: .after),
                arrivalAgent(id: "careful", arrival: .before)
            ])
        #expect(try host.arrivalAgents().map(\.id).sorted() == ["careful", "eager"])
    }
}
