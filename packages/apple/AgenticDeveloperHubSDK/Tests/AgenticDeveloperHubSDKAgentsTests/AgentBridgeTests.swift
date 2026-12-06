// Tests/AgenticDeveloperHubSDKAgentsTests/AgentBridgeTests.swift
import Testing
import Foundation
@testable import AgenticDeveloperHubSDKAgents

@Suite("RemoteAgentTools")
struct RemoteAgentToolsTests {

    /// A client whose transport calls a host's handlers in-process.
    private func makeRemote(caller: String = "mcp", host: AgentHost? = nil) throws -> RemoteAgentTools {
        let handlers = AgentHandlers(host: try host ?? makeHost(script: ScriptedRuntime()))
        return RemoteAgentTools(caller: caller) { await handlers.handle($0) }
    }

    /// The remote copy of the host's tool `name`.
    private func remoteTool(_ name: String, host: AgentHost) async throws -> any AgentTool {
        let tools = try await makeRemote(host: host).load()
        return try #require(tools.first { $0.name == name })
    }

    @Test("loads every host tool with its schema, permission and mutating flag")
    func loads() async throws {
        let tools = try await makeRemote().load()
        #expect(tools.map(\.name) == ["echo", "bump", "broken"])
        let bump = try #require(tools.first { $0.name == "bump" })
        #expect(bump.isMutating)
        #expect(bump.permissionDefault == .ask)
        let schema = try JSONSerialization.jsonObject(with: Data(bump.inputSchemaJSON.utf8)) as? [String: Any]
        #expect(schema?["required"] as? [String] == ["reason"])
    }

    @Test("runs a tool on the host, as its caller")
    func runs() async throws {
        let tools = try await makeRemote(caller: "bridge").load()
        let echo = try #require(tools.first { $0.name == "echo" })
        let outcome = try await echo.run(argumentsJSON: #"{"text":"x"}"#, context: ToolCallContext(caller: "ignored"))
        #expect(outcome.resultJSON.contains(#""caller":"bridge""#))
        #expect(outcome.resultJSON.contains(#""text":"x""#))
        #expect(outcome.summary == "Echoed")
    }

    @Test("a failing tool throws the host's 422 and message")
    func failure() async throws {
        let failing = RecordingTool(name: "fails", mutating: false, failure: FakeToolFailure())
        let tool = try await remoteTool("fails", host: try makeHost(script: ScriptedRuntime(), tools: [failing]))
        await #expect(throws: RemoteAgentToolError.failed(status: 422, message: "The tool broke")) {
            try await tool.run(argumentsJSON: "{}", context: ToolCallContext(caller: "x"))
        }
    }

    @Test("a request waits 180 s, longer than the host's approval timeout")
    func requestTimeoutCoversApproval() {
        #expect(RemoteAgentTools.requestTimeout == .seconds(180))
        #expect(RemoteAgentTools.requestTimeout > AgentHost.defaultApprovalTimeout)
    }

    @Test("a transport that does not answer in time throws timedOut")
    func timesOut() async {
        let remote = RemoteAgentTools(timeout: .milliseconds(50)) { _ in
            try await Task.sleep(for: .seconds(60))
            return .json(status: 200, body: Data("[]".utf8))
        }
        await #expect(throws: RemoteAgentToolError.timedOut(.milliseconds(50))) {
            try await remote.load()
        }
        #expect(RemoteAgentToolError.timedOut(.seconds(180)).localizedDescription
            == "No reply from the agent host within 180 seconds")
    }

    @Test("a refused call throws the gate's refused error, with its readable description")
    func refusedByGate() async throws {
        let broken = try await remoteTool("broken", host: try makeHost(script: ScriptedRuntime()))
        await #expect(throws: AgentToolError.refused(tool: "broken")) {
            try await broken.run(argumentsJSON: "{}", context: ToolCallContext(caller: "x"))
        }
        #expect(AgentToolError.refused(tool: "broken").localizedDescription == "refused: broken is set to never")
    }

    @Test("a denied call throws denied; an unanswered one approvalTimedOut")
    func deniedAndTimedOutByGate() async throws {
        let clock = ManualApprovalClock()
        let ask = RecordingTool(name: "t", permission: .ask, mutating: false)
        let host = try makeHost(
            script: ScriptedRuntime(), tools: [ask],
            approvals: ApprovalBroker(clock: clock.approvalClock), approvalTimeout: .seconds(30))
        let tool = try await remoteTool("t", host: host)

        let denied = Task { try await tool.run(argumentsJSON: "{}", context: ToolCallContext(caller: "x")) }
        let first = try await firstPendingApproval(host)
        try await host.resolveApproval(first.id, approve: false, by: "mike")
        await #expect(throws: AgentToolError.denied(tool: "t")) { try await denied.value }

        let unanswered = Task { try await tool.run(argumentsJSON: "{}", context: ToolCallContext(caller: "x")) }
        _ = try await firstPendingApproval(host)
        clock.advance(by: 31)
        await #expect(throws: AgentToolError.approvalTimedOut(tool: "t")) { try await unanswered.value }
        #expect(ask.runs.count == 0)
    }

    @Test("arguments that are not a JSON object are refused; empty ones are sent as {}")
    func malformedArguments() async throws {
        let tools = try await makeRemote().load()
        let echo = try #require(tools.first { $0.name == "echo" })
        for bad in ["not json", "[1, 2]", "\"text\""] {
            await #expect(throws: AgentToolError.invalidArguments(tool: "echo")) {
                try await echo.run(argumentsJSON: bad, context: ToolCallContext(caller: "x"))
            }
        }
        let outcome = try await echo.run(argumentsJSON: "  ", context: ToolCallContext(caller: "x"))
        #expect(outcome.summary == "Echoed")
    }

    @Test("an error reply from the list throws")
    func listFails() async {
        let remote = RemoteAgentTools { _ in .error(500, HandlerError.internalCode, "Down") }
        await #expect(throws: RemoteAgentToolError.failed(status: 500, message: "Down")) {
            try await remote.load()
        }
    }

    @Test("a reply that is not a tool list throws malformedReply")
    func malformed() async {
        let remote = RemoteAgentTools { _ in .json(status: 200, body: Data("{}".utf8)) }
        await #expect(throws: RemoteAgentToolError.self) {
            try await remote.load()
        }
    }
}

@Suite("AgentToolSource")
struct AgentToolSourceTests {

    private let source = AgentToolSource(tools: [EchoTool(), FailingTool()], caller: "mcp")

    @Test("defines one MCP tool per agent tool")
    func definitions() async {
        let definitions = await source.toolDefinitions()
        #expect(definitions.map(\.name) == ["echo", "broken"])
        #expect(definitions[0].parametersJSONSchema == Data(EchoTool().inputSchemaJSON.utf8))
    }

    @Test("a call returns the tool's result, run as the source's caller")
    func callSucceeds() async {
        let result = await source.callTool(name: "echo", argumentsJSON: Data(#"{"text":"x"}"#.utf8), caller: "other")
        #expect(!result.isError)
        #expect(result.content.contains(#""caller":"mcp""#))
        let empty = await source.callTool(name: "echo", argumentsJSON: Data(), caller: nil)
        #expect(empty.content.contains(#""echo":{}"#))
    }

    @Test("an unknown or failing tool answers isError")
    func callFails() async {
        let unknown = await source.callTool(name: "nope", argumentsJSON: Data(), caller: nil)
        #expect(unknown.isError)
        let broken = await source.callTool(name: "broken", argumentsJSON: Data(), caller: nil)
        #expect(broken.isError)
        #expect(broken.content == "The tool broke")
    }

    @Test("with no caller given, every tool runs as external")
    func defaultCaller() async {
        let source = AgentToolSource(tools: [EchoTool()])
        #expect(source.caller == "external")
        let result = await source.callTool(name: "echo", argumentsJSON: Data("{}".utf8), caller: "ignored")
        #expect(result.content.contains(#""caller":"external""#))
    }

    @Test("argument bytes that are not UTF-8 reach the tool as an empty string")
    func undecodableArguments() async {
        let result = await source.callTool(name: "echo", argumentsJSON: Data([0xFF, 0xFE, 0xFD]), caller: nil)
        #expect(!result.isError)
        #expect(result.content.hasPrefix(#"{"echo":,"#))
    }

    @Test("two tools with one name: the first runs")
    func firstNameMatch() async {
        let source = AgentToolSource(tools: [
            FixedTool(name: "echo", result: "first"), FixedTool(name: "echo", result: "second")
        ])
        let result = await source.callTool(name: "echo", argumentsJSON: Data(), caller: nil)
        #expect(result.content == "first")
    }

    @Test("a mutating tool runs with no policy check, and its resultJSON is the content")
    func mutatingToolRuns() async {
        let source = AgentToolSource(tools: [CounterTool()])
        let result = await source.callTool(name: "bump", argumentsJSON: Data(#"{"reason":"x"}"#.utf8), caller: nil)
        #expect(!result.isError)
        #expect(result.content == #"{"count":1}"#)
    }
}

@Suite("AgentToolSource on a host")
struct AgentToolSourceHostTests {

    @Test("serves the host's tools, undo-only tools excluded")
    func hostTools() async throws {
        let host = try makeHost(script: ScriptedRuntime(), undoTools: [RecordingTool(name: "revert")])
        let source = AgentToolSource(host: host)
        #expect(source.caller == "external")
        #expect(await source.toolDefinitions().map(\.name) == ["echo", "bump", "broken"])
    }

    @Test("a never tool is refused through the gate and does not run")
    func neverRefused() async throws {
        let tool = RecordingTool(name: "t", permission: .never)
        let source = AgentToolSource(host: try makeHost(script: ScriptedRuntime(), tools: [tool]))
        let result = await source.callTool(name: "t", argumentsJSON: Data(), caller: nil)
        #expect(result.isError)
        #expect(result.content == "refused: t is set to never")
        #expect(tool.runs.count == 0)
    }

    @Test("an auto tool runs at once as the source's caller, and its mutation is logged as external")
    func autoRuns() async throws {
        let tool = RecordingTool(name: "t", permission: .auto)
        let host = try makeHost(script: ScriptedRuntime(), tools: [tool])
        let source = AgentToolSource(host: host, caller: "mcp")
        let result = await source.callTool(name: "t", argumentsJSON: Data(#"{"reason":"x"}"#.utf8), caller: "other")
        #expect(!result.isError)
        #expect(tool.runs.contexts == [ToolCallContext(caller: "mcp")])
        let entry = try #require(try host.activityLog.entries(limit: 1).first)
        #expect(entry.actor == .external)
        #expect(entry.agentId == "mcp")
    }

    @Test("an ask tool waits for an approval in the external set")
    func askWaits() async throws {
        let tool = RecordingTool(name: "t", permission: .ask, mutating: false)
        let host = try makeHost(script: ScriptedRuntime(), tools: [tool], agentPermissions: ["t": .auto])
        let source = AgentToolSource(host: host)
        let call = Task { await source.callTool(name: "t", argumentsJSON: Data(), caller: nil) }

        let pending = try await firstPendingApproval(host)
        #expect(tool.runs.count == 0)
        try await host.resolveApproval(pending.id, approve: true, by: "mike")

        #expect(await !call.value.isError)
        #expect(tool.runs.count == 1)
    }
}

/// A tool that answers one fixed result, to tell same-named tools apart.
private struct FixedTool: AgentTool {
    let name: String
    let result: String
    let description = "Answers a fixed result."
    let inputSchemaJSON = #"{"type":"object"}"#
    let permissionDefault = ToolPermission.auto
    let isMutating = false

    func run(argumentsJSON: String, context: ToolCallContext) async throws -> ToolOutcome {
        ToolOutcome(resultJSON: result, summary: result)
    }
}
