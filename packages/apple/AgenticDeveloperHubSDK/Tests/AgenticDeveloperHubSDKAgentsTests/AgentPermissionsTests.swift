// Tests/AgenticDeveloperHubSDKAgentsTests/AgentPermissionsTests.swift
import Testing
import Foundation
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKAgents

@Suite("AgentHost permissions")
struct AgentPermissionsTests {

    private func twoAgentHost(database: BoundedDatabase? = nil) throws -> AgentHost {
        try makeHost(
            script: ScriptedRuntime(), agents: [makeAgent(id: "helper"), makeAgent(id: "other")],
            agentPermissions: [:], database: database)
    }

    private func permission(_ tool: String, in set: String, of host: AgentHost) async throws -> ToolPermissionInfo {
        try #require(try await host.permissions(in: set).first { $0.tool == tool })
    }

    @Test("permissions lists every tool with its default, override and whether it mutates")
    func listsEveryTool() async throws {
        let host = try twoAgentHost()
        let listed = try await host.permissions(in: "helper")
        #expect(listed == [
            ToolPermissionInfo(
                tool: "echo", permission: .auto, defaultPermission: .auto, overridden: false, mutating: false),
            ToolPermissionInfo(
                tool: "bump", permission: .ask, defaultPermission: .ask, overridden: false, mutating: true),
            ToolPermissionInfo(
                tool: "broken", permission: .never, defaultPermission: .never, overridden: false, mutating: false)
        ])
    }

    @Test("a permission set for one agent leaves every other agent alone")
    func testPermissionsArePerAgent() async throws {
        let host = try twoAgentHost()
        let changed = try await host.setPermission(.auto, tool: "bump", in: "helper")

        #expect(changed == ToolPermissionInfo(
            tool: "bump", permission: .auto, defaultPermission: .ask, overridden: true, mutating: true))
        #expect(try await permission("bump", in: "helper", of: host).permission == .auto)
        #expect(try await permission("bump", in: "other", of: host).permission == .ask)
        #expect(try await permission("bump", in: "other", of: host).overridden == false)
        #expect(try await host.agent("helper")?.toolPermissions == ["bump": .auto])
        #expect(try await host.agent("other")?.toolPermissions == [:])
    }

    @Test("a permission set for one tool leaves the agent's other tools alone")
    func testPermissionsArePerTool() async throws {
        let host = try twoAgentHost()
        try await host.setPermission(.never, tool: "echo", in: "helper")
        try await host.setPermission(.auto, tool: "broken", in: "helper")

        let listed = try await host.permissions(in: "helper")
        #expect(listed.map(\.permission) == [.never, .ask, .auto])
        #expect(listed.map(\.overridden) == [true, false, true])

        let cleared = try await host.setPermission(nil, tool: "echo", in: "helper")
        #expect(cleared.permission == .auto)
        #expect(cleared.overridden == false)
        #expect(try await host.agent("helper")?.toolPermissions == ["broken": .auto])
    }

    @Test("an unknown tool is rejected and nothing is stored")
    func testUnknownToolRejected() async throws {
        let revert = RecordingTool(name: "revert")
        let host = try makeHost(script: ScriptedRuntime(), agentPermissions: [:], undoTools: [revert])
        await #expect(throws: AgentToolError.unknownTool("nope")) {
            try await host.setPermission(.auto, tool: "nope", in: "helper")
        }
        await #expect(throws: AgentToolError.unknownTool("revert")) {
            try await host.setPermission(.auto, tool: "revert", in: AgentHost.externalPermissionSet)
        }
        #expect(try await host.agent("helper")?.toolPermissions == [:])
        #expect(try await host.permissions(in: AgentHost.externalPermissionSet).allSatisfy { !$0.overridden })
    }

    @Test("an unknown permission set is rejected, reading and writing")
    func testUnknownSetRejected() async throws {
        let host = try twoAgentHost()
        await #expect(throws: AgentHostError.agentNotFound("ghost")) {
            _ = try await host.permissions(in: "ghost")
        }
        await #expect(throws: AgentHostError.agentNotFound("ghost")) {
            try await host.setPermission(.auto, tool: "bump", in: "ghost")
        }
        #expect(try await host.agents().map(\.id).sorted() == ["helper", "other"])
    }

    @Test("permissions persist: a new host on the same database reads them back")
    func testPermissionsPersistAcrossHosts() async throws {
        let database = try BoundedDatabase(path: ":memory:")
        let first = try twoAgentHost(database: database)
        try await first.setPermission(.auto, tool: "bump", in: "helper")
        try await first.setPermission(.never, tool: "echo", in: AgentHost.externalPermissionSet)

        let second = try twoAgentHost(database: database)
        #expect(try await permission("bump", in: "helper", of: second).permission == .auto)
        #expect(try await permission("echo", in: AgentHost.externalPermissionSet, of: second).permission == .never)
        #expect(try await permission("bump", in: "other", of: second).permission == .ask)
    }

    @Test("the external set and an agent's set are independent")
    func testExternalSetIndependentOfAgentSet() async throws {
        let host = try twoAgentHost()
        try await host.setPermission(.auto, tool: "bump", in: AgentHost.externalPermissionSet)
        try await host.setPermission(.never, tool: "bump", in: "helper")

        #expect(try await permission("bump", in: AgentHost.externalPermissionSet, of: host).permission == .auto)
        #expect(try await permission("bump", in: "helper", of: host).permission == .never)
        #expect(try await host.agent("helper")?.toolPermissions == ["bump": .never])

        let outcome = try await host.runTool(
            "bump", argumentsJSON: "{}", context: ToolCallContext(caller: "cli"))
        #expect(outcome.summary == "Bumped the counter")
        await #expect(throws: AgentToolError.refused(tool: "bump")) {
            _ = try await host.runTool(
                "bump", argumentsJSON: "{}", context: ToolCallContext(caller: "cli"), permissionSet: "helper")
        }
    }

    @Test("ToolPermissionInfo encodes its default as `default`, as GET tools does")
    func infoEncoding() throws {
        let info = ToolPermissionInfo(
            tool: "bump", permission: .auto, defaultPermission: .ask, overridden: true, mutating: true)
        let json = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(info)) as? [String: Any])
        #expect(Set(json.keys) == ["tool", "permission", "default", "overridden", "mutating"])
        #expect(json["permission"] as? String == "auto")
        #expect(try JSONDecoder().decode(ToolPermissionInfo.self, from: JSONEncoder().encode(info)) == info)
    }
}
