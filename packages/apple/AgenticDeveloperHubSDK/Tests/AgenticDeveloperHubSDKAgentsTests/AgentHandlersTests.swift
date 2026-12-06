// Tests/AgenticDeveloperHubSDKAgentsTests/AgentHandlersTests.swift
import Testing
import Foundation
import AIPluginKit
@testable import AgenticDeveloperHubSDKAgents

/// The JSON body of a reply, or a recorded issue when the reply is a stream.
func body(_ response: HandlerResponse) -> Data {
    guard case .json(_, let data) = response else {
        Issue.record("Expected a JSON reply, got an event stream")
        return Data()
    }
    return data
}

func errorCode(_ response: HandlerResponse) -> String? {
    (try? AgentsJSON.decode(HandlerError.self, from: body(response)))?.error
}

func jsonBody(_ object: [String: Any]) throws -> Data {
    try JSONSerialization.data(withJSONObject: object)
}

@Suite("HandlerRequest")
struct HandlerRequestTests {

    @Test("a string path splits into percent-decoded segments")
    func segments() {
        let request = HandlerRequest(method: "get", path: "/tools//my%20tool/")
        #expect(request.method == "GET")
        #expect(request.path == ["tools", "my tool"])
    }

    @Test("an error reply carries the code and the message")
    func errorBody() throws {
        let response = HandlerResponse.error(409, HandlerError.conflictCode, "Busy")
        #expect(response.status == 409)
        let decoded = try AgentsJSON.decode(HandlerError.self, from: body(response))
        #expect(decoded == HandlerError(error: "conflict", message: "Busy"))
    }
}

@Suite("AgentHandlers")
struct AgentHandlersTests {

    private func makeHandlers(script: ScriptedRuntime = ScriptedRuntime()) throws -> (AgentHandlers, AgentHost) {
        let host = try makeHost(script: script)
        return (AgentHandlers(host: host), host)
    }

    @Test("lists and fetches agents")
    func agents() async throws {
        let (handlers, _) = try makeHandlers()
        let list = await handlers.handle(HandlerRequest(method: "GET", path: "agents"))
        #expect(list.status == 200)
        #expect(try AgentsJSON.decode([AgentDefinition].self, from: body(list)).map(\.id) == ["helper"])
        #expect(await handlers.handle(HandlerRequest(method: "GET", path: "agents/helper")).status == 200)
        let missing = await handlers.handle(HandlerRequest(method: "GET", path: "agents/ghost"))
        #expect(missing.status == 404)
        #expect(errorCode(missing) == "not_found")
    }

    @Test("PUT takes the id from the path and refuses a different one in the body")
    func putAgent() async throws {
        let (handlers, host) = try makeHandlers()
        let saved = await handlers.handle(HandlerRequest(
            method: "PUT", path: "agents/writer",
            body: try jsonBody(["name": "Writer", "prompt": "Write.", "model": ["type": "role", "role": "smart"]])))
        #expect(saved.status == 200)
        #expect(try await host.agent("writer")?.name == "Writer")

        let mismatch = await handlers.handle(HandlerRequest(
            method: "PUT", path: "agents/writer",
            body: try jsonBody(["id": "other", "name": "W", "prompt": "", "model": ["type": "role", "role": "x"]])))
        #expect(mismatch.status == 400)

        let malformed = await handlers.handle(HandlerRequest(
            method: "PUT", path: "agents/writer", body: try jsonBody(["name": "W"])))
        #expect(malformed.status == 400)
    }

    @Test("creates, reads and deletes a session")
    func sessionLifecycle() async throws {
        let (handlers, _) = try makeHandlers()
        let created = await handlers.handle(HandlerRequest(
            method: "POST", path: "sessions", body: try jsonBody(["agent": "helper", "title": "T"])))
        #expect(created.status == 201)
        let info = try AgentsJSON.decode(AgentSessionInfo.self, from: body(created))
        #expect(info.title == "T")

        let listed = await handlers.handle(HandlerRequest(method: "GET", path: "sessions", query: ["agent": "helper"]))
        #expect(try AgentsJSON.decode([AgentSessionInfo].self, from: body(listed)).map(\.id) == [info.id])

        let detail = await handlers.handle(HandlerRequest(method: "GET", path: "sessions/\(info.id.uuidString)"))
        #expect(try AgentsJSON.decode(AgentSessionDetail.self, from: body(detail)).info.id == info.id)

        let deleted = await handlers.handle(HandlerRequest(method: "DELETE", path: "sessions/\(info.id.uuidString)"))
        #expect(deleted.status == 204)
        let again = await handlers.handle(HandlerRequest(method: "DELETE", path: "sessions/\(info.id.uuidString)"))
        #expect(again.status == 404)
    }

    @Test("session errors: unknown agent, unknown or malformed id, empty message")
    func sessionErrors() async throws {
        let (handlers, host) = try makeHandlers()
        let ghost = await handlers.handle(HandlerRequest(
            method: "POST", path: "sessions", body: try jsonBody(["agent": "ghost"])))
        #expect(ghost.status == 404)
        #expect(await handlers.handle(HandlerRequest(method: "GET", path: "sessions/not-a-uuid")).status == 404)
        #expect(await handlers.handle(HandlerRequest(method: "GET", path: "sessions/\(UUID().uuidString)")).status
            == 404)

        let session = try await host.createSession(agentId: "helper", title: nil)
        let empty = await handlers.handle(HandlerRequest(
            method: "POST", path: "sessions/\(session.id.uuidString)/messages", body: try jsonBody(["text": "  "])))
        #expect(empty.status == 400)
        let noText = await handlers.handle(HandlerRequest(
            method: "POST", path: "sessions/\(session.id.uuidString)/messages", body: try jsonBody([:])))
        #expect(noText.status == 400)
    }

    @Test("a message answers with the turn's event stream")
    func messageStreams() async throws {
        let script = ScriptedRuntime(rounds: [[.textDelta("Hi"), .end(stopReason: "end_turn")]])
        let (handlers, host) = try makeHandlers(script: script)
        let session = try await host.createSession(agentId: "helper", title: nil)
        let response = await handlers.handle(HandlerRequest(
            method: "POST", path: "sessions/\(session.id.uuidString)/messages", body: try jsonBody(["text": "Hello"])))
        guard case .events(let stream) = response else {
            Issue.record("Expected an event stream")
            return
        }
        #expect(await collect(stream).map(\.event) == [.textDelta("Hi"), .turnFinished(stopReason: "end_turn")])
    }

    @Test("interrupt answers 202; a busy session answers 409")
    func interruptAndConflict() async throws {
        let script = ScriptedRuntime(hang: true)
        let (handlers, host) = try makeHandlers(script: script)
        let session = try await host.createSession(agentId: "helper", title: nil)
        let path = "sessions/\(session.id.uuidString)"
        let first = await handlers.handle(HandlerRequest(
            method: "POST", path: "\(path)/messages", body: try jsonBody(["text": "Hello"])))
        let busy = await handlers.handle(HandlerRequest(
            method: "POST", path: "\(path)/messages", body: try jsonBody(["text": "Again"])))
        #expect(busy.status == 409)
        #expect(await handlers.handle(HandlerRequest(method: "POST", path: "\(path)/interrupt")).status == 202)
        if case .events(let stream) = first {
            #expect(await collect(stream).last?.event == .turnFinished(stopReason: "interrupted"))
        }
    }

    @Test("lists tools with their schema as an object, their external permission and their default")
    func listsTools() async throws {
        let (handlers, host) = try makeHandlers()
        let response = await handlers.handle(HandlerRequest(method: "GET", path: "tools"))
        let list = try #require(try JSONSerialization.jsonObject(with: body(response)) as? [[String: Any]])
        #expect(list.compactMap { $0["name"] as? String } == ["echo", "bump", "broken"])
        #expect(list[0]["input_schema"] is [String: Any])
        #expect(list[1]["mutating"] as? Bool == true)
        #expect(list[1]["permission"] as? String == "ask")
        #expect(list[1]["default"] as? String == "ask")

        try await host.setPermission(.auto, tool: "bump", in: AgentHost.externalPermissionSet)
        let after = await handlers.handle(HandlerRequest(method: "GET", path: "tools"))
        let changed = try #require(try JSONSerialization.jsonObject(with: body(after)) as? [[String: Any]])
        #expect(changed[1]["permission"] as? String == "auto")
        #expect(changed[1]["default"] as? String == "ask")
    }

    @Test("runs a tool: object or string arguments, the caller passed on")
    func runsTool() async throws {
        let (handlers, _) = try makeHandlers()
        let byObject = await handlers.handle(HandlerRequest(
            method: "POST", path: "tools/echo", body: try jsonBody(["arguments": ["text": "x"], "caller": "cli"])))
        let outcome = try AgentsJSON.decode(ToolOutcome.self, from: body(byObject))
        #expect(outcome.resultJSON.contains(#""caller":"cli""#))
        #expect(outcome.resultJSON.contains(#""text":"x""#))

        let byString = await handlers.handle(HandlerRequest(
            method: "POST", path: "tools/echo", body: try jsonBody(["arguments": #"{"text":"y"}"#])))
        let fromString = try AgentsJSON.decode(ToolOutcome.self, from: body(byString))
        #expect(fromString.resultJSON.contains(#""caller":"external""#))

        let bad = await handlers.handle(HandlerRequest(
            method: "POST", path: "tools/echo", body: try jsonBody(["arguments": "not json"])))
        #expect(bad.status == 400)
    }

    @Test("an unknown tool is 404; a thrown tool error is 422")
    func toolErrors() async throws {
        let (handlers, _) = try makeHandlers()
        #expect(await handlers.handle(HandlerRequest(method: "POST", path: "tools/nope")).status == 404)

        let failing = RecordingTool(name: "fails", permission: .auto, mutating: false, failure: FakeToolFailure())
        let thrower = AgentHandlers(host: try makeHost(script: ScriptedRuntime(), tools: [failing]))
        let broken = await thrower.handle(HandlerRequest(method: "POST", path: "tools/fails"))
        #expect(broken.status == 422)
        #expect(errorCode(broken) == "unprocessable")
        #expect(failing.runs.count == 1)
    }

    @Test("an unknown route is 404")
    func noRoute() async throws {
        let (handlers, _) = try makeHandlers()
        #expect(await handlers.handle(HandlerRequest(method: "GET", path: "nowhere")).status == 404)
        #expect(await handlers.handle(HandlerRequest(method: "PATCH", path: "agents")).status == 404)
    }
}

// MARK: - The gated external path

extension AgentHandlersTests {

    private func post(_ handlers: AgentHandlers, _ path: String, _ object: [String: Any] = [:]) async throws
        -> HandlerResponse {
        await handlers.handle(HandlerRequest(method: "POST", path: path, body: try jsonBody(object)))
    }

    private func errorMessage(_ response: HandlerResponse) -> String? {
        (try? AgentsJSON.decode(HandlerError.self, from: body(response)))?.message
    }

    @Test("an external call is gated by the external set, whatever agent its caller names")
    func testExternalToolCallUsesExternalSet() async throws {
        let tool = RecordingTool(name: "t", permission: .ask, mutating: false)
        let host = try makeHost(script: ScriptedRuntime(), tools: [tool], agentPermissions: ["t": .never])
        try await host.setPermission(.auto, tool: "t", in: AgentHost.externalPermissionSet)
        let handlers = AgentHandlers(host: host)

        let response = try await post(handlers, "tools/t", ["caller": "helper"])

        #expect(response.status == 200)
        #expect(tool.runs.contexts == [ToolCallContext(caller: "helper")])
        #expect(await host.pendingApprovals().isEmpty)
    }

    @Test("an external call to a never tool answers 403 refused and does not run it")
    func testExternalNeverAnswers403() async throws {
        let tool = RecordingTool(name: "t", permission: .never)
        let handlers = AgentHandlers(host: try makeHost(script: ScriptedRuntime(), tools: [tool]))

        let response = try await post(handlers, "tools/t", ["arguments": ["reason": "x"]])

        #expect(response.status == 403)
        #expect(errorCode(response) == "refused")
        #expect(errorMessage(response) == "refused: t is set to never")
        #expect(tool.runs.count == 0)
    }

    @Test("an external call to an ask tool waits for an approval, then runs")
    func testExternalAskWaitsForApproval() async throws {
        let tool = RecordingTool(name: "t", permission: .ask, mutating: false)
        let host = try makeHost(script: ScriptedRuntime(), tools: [tool])
        let handlers = AgentHandlers(host: host)
        let call = Task { try await post(handlers, "tools/t", ["caller": "cli"]) }

        let pending = try await firstPendingApproval(host)
        #expect(pending.tool == "t")
        #expect(pending.caller == "cli")
        #expect(tool.runs.count == 0)

        let approved = try await post(handlers, "approvals/\(pending.id.uuidString)/approve", ["by": "mike"])
        #expect(approved.status == 200)
        let resolved = try AgentsJSON.decode(ApprovalRequest.self, from: body(approved))
        #expect(resolved.status == .approved)
        #expect(resolved.resolvedBy == "mike")

        #expect(try await call.value.status == 200)
        #expect(tool.runs.count == 1)
    }

    @Test("an external call to an auto tool runs at once, with no approval")
    func testExternalAutoRunsAtOnce() async throws {
        let tool = RecordingTool(name: "t", permission: .auto, mutating: false)
        let host = try makeHost(script: ScriptedRuntime(), tools: [tool])

        let response = try await post(AgentHandlers(host: host), "tools/t")

        #expect(response.status == 200)
        #expect(tool.runs.count == 1)
        #expect(await host.pendingApprovals().isEmpty)
    }

    @Test("an external mutation is logged with actor external, labelled with its caller")
    func testExternalMutationLoggedAsExternal() async throws {
        let tool = RecordingTool(name: "change", permission: .auto)
        let host = try makeHost(script: ScriptedRuntime(), tools: [tool])
        let handlers = AgentHandlers(host: host)

        _ = try await post(handlers, "tools/change", ["arguments": ["reason": "tidy"], "caller": "cli"])
        _ = try await post(handlers, "tools/change", ["arguments": ["reason": "again"]])

        let entries = try host.activityLog.entries(limit: -1)
        #expect(entries.map(\.actor) == [.external, .external])
        #expect(entries.map(\.agentId) == ["external", "cli"])
        #expect(entries.map(\.reason) == ["again", "tidy"])
    }

    @Test("a denied external call answers 403 denied; an unanswered one 408 approval_timed_out")
    func externalDeniedAndTimedOut() async throws {
        let clock = ManualApprovalClock()
        let tool = RecordingTool(name: "t", permission: .ask, mutating: false)
        let host = try makeHost(
            script: ScriptedRuntime(), tools: [tool],
            approvals: ApprovalBroker(clock: clock.approvalClock), approvalTimeout: .seconds(30))
        let handlers = AgentHandlers(host: host)

        let denied = Task { try await post(handlers, "tools/t") }
        let first = try await firstPendingApproval(host)
        let deny = await handlers.handle(HandlerRequest(method: "POST", path: "approvals/\(first.id.uuidString)/deny"))
        #expect(deny.status == 200)
        #expect(try AgentsJSON.decode(ApprovalRequest.self, from: body(deny)).resolvedBy == "external")
        let deniedReply = try await denied.value
        #expect(deniedReply.status == 403)
        #expect(errorCode(deniedReply) == "denied")

        let unanswered = Task { try await post(handlers, "tools/t") }
        let second = try await firstPendingApproval(host)
        clock.advance(by: 31)
        let timedOut = try await unanswered.value
        #expect(timedOut.status == 408)
        #expect(errorCode(timedOut) == "approval_timed_out")
        #expect(tool.runs.count == 0)

        let late = try await post(handlers, "approvals/\(second.id.uuidString)/approve")
        #expect(late.status == 409)
        #expect(errorCode(late) == "expired")
        #expect(await host.approval(second.id)?.status == .expired)
    }

    // MARK: permissions

    @Test("GET lists a set's permissions; PUT stores an override and null clears it")
    func permissionRoutes() async throws {
        let (handlers, host) = try makeHandlers()
        let list = await handlers.handle(HandlerRequest(method: "GET", path: "permissions/external"))
        #expect(list.status == 200)
        let infos = try AgentsJSON.decode([ToolPermissionInfo].self, from: body(list))
        #expect(infos.map(\.tool) == ["echo", "bump", "broken"])

        let put = await handlers.handle(HandlerRequest(
            method: "PUT", path: "permissions/external/bump", body: try jsonBody(["permission": "auto"])))
        #expect(put.status == 200)
        let stored = try AgentsJSON.decode(ToolPermissionInfo.self, from: body(put))
        #expect(stored.permission == .auto)
        #expect(stored.overridden)

        let cleared = await handlers.handle(HandlerRequest(
            method: "PUT", path: "permissions/external/bump", body: try jsonBody(["permission": NSNull()])))
        #expect(cleared.status == 200)
        let back = try AgentsJSON.decode(ToolPermissionInfo.self, from: body(cleared))
        #expect(back.permission == .ask)
        #expect(!back.overridden)

        let agentSet = await handlers.handle(HandlerRequest(
            method: "PUT", path: "permissions/helper/echo", body: try jsonBody(["permission": "never"])))
        #expect(agentSet.status == 200)
        #expect(try await host.permissions(in: "helper").first { $0.tool == "echo" }?.permission == .never)
        #expect(try await host.permissions(in: "external").first { $0.tool == "echo" }?.permission == .auto)
    }

    @Test("PUT refuses an unknown permission value, a missing one and a body that is not an object")
    func testPutPermissionRejectsUnknownValue() async throws {
        let (handlers, host) = try makeHandlers()
        let bodies: [Data] = [
            try jsonBody(["permission": "maybe"]), try jsonBody(["permission": 1]), try jsonBody([:]),
            Data("[1]".utf8)
        ]
        for data in bodies {
            let response = await handlers.handle(HandlerRequest(
                method: "PUT", path: "permissions/external/bump", body: data))
            #expect(response.status == 400)
            #expect(errorCode(response) == "bad_request")
        }
        let bump = try #require(try await host.permissions(in: "external").first { $0.tool == "bump" })
        #expect(!bump.overridden)
    }

    @Test("an unknown set or tool is 404, an undo-only tool included")
    func permissionUnknowns() async throws {
        let revert = RecordingTool(name: "revert")
        let handlers = AgentHandlers(host: try makeHost(script: ScriptedRuntime(), undoTools: [revert]))
        let auto = try jsonBody(["permission": "auto"])
        for path in ["permissions/ghost/bump", "permissions/external/nope", "permissions/external/revert"] {
            let response = await handlers.handle(HandlerRequest(method: "PUT", path: path, body: auto))
            #expect(response.status == 404)
            #expect(errorCode(response) == "not_found")
        }
        let ghost = await handlers.handle(HandlerRequest(method: "GET", path: "permissions/ghost"))
        #expect(ghost.status == 404)
        #expect(errorCode(ghost) == "not_found")
    }

    // MARK: approvals

    @Test("GET approvals lists the pending ones; GET approvals/<id> one, 404 unknown or not a UUID")
    func approvalsListAndGet() async throws {
        let (handlers, host) = try makeHandlers()
        let call = Task { try await post(handlers, "tools/bump", ["arguments": ["reason": "x"]]) }
        let pending = try await firstPendingApproval(host)

        let list = await handlers.handle(HandlerRequest(method: "GET", path: "approvals"))
        #expect(list.status == 200)
        #expect(try AgentsJSON.decode([ApprovalRequest].self, from: body(list)).map(\.id) == [pending.id])
        let one = await handlers.handle(HandlerRequest(method: "GET", path: "approvals/\(pending.id.uuidString)"))
        #expect(try AgentsJSON.decode(ApprovalRequest.self, from: body(one)).status == .pending)
        for path in ["approvals/\(UUID().uuidString)", "approvals/not-a-uuid"] {
            let missing = await handlers.handle(HandlerRequest(method: "GET", path: path))
            #expect(missing.status == 404)
            #expect(errorCode(missing) == "not_found")
        }

        _ = try await post(handlers, "approvals/\(pending.id.uuidString)/deny")
        #expect(try await call.value.status == 403)
    }

    @Test("approve or deny of an unknown id is 404")
    func approvalsNotFound() async throws {
        let (handlers, _) = try makeHandlers()
        let unknown = try await post(handlers, "approvals/\(UUID().uuidString)/approve")
        #expect(unknown.status == 404)
        #expect(errorCode(unknown) == "not_found")
        let malformed = try await post(handlers, "approvals/not-a-uuid/deny")
        #expect(malformed.status == 404)
        #expect(errorCode(malformed) == "not_found")
    }

    @Test("repeating an answer is 200 and unchanged; the other answer is 409 conflict")
    func approvalsIdempotentAndConflict() async throws {
        let (handlers, host) = try makeHandlers()
        let call = Task { try await post(handlers, "tools/bump", ["arguments": ["reason": "x"]]) }
        let pending = try await firstPendingApproval(host)
        let path = "approvals/\(pending.id.uuidString)"

        let first = try await post(handlers, "\(path)/approve", ["by": "mike"])
        let again = try await post(handlers, "\(path)/approve", ["by": "someone"])
        #expect(again.status == 200)
        #expect(try AgentsJSON.decode(ApprovalRequest.self, from: body(again))
            == AgentsJSON.decode(ApprovalRequest.self, from: body(first)))

        let conflict = try await post(handlers, "\(path)/deny")
        #expect(conflict.status == 409)
        #expect(errorCode(conflict) == "conflict")
        #expect(await host.approval(pending.id)?.status == .approved)
        #expect(try await call.value.status == 200)
    }

    // MARK: activity

    @Test("GET activity lists newest first, narrowed by limit, agent and session; GET activity/<id> one")
    func activityList() async throws {
        let change = RecordingTool(name: "change")
        let host = try makeHost(script: ScriptedRuntime(), tools: [change])
        let handlers = AgentHandlers(host: host)
        let session = try await host.createSession(agentId: "helper", title: nil)
        let contexts = [
            ToolCallContext(caller: "cli", agentId: "helper"),
            ToolCallContext(caller: "cli", agentId: "other"),
            ToolCallContext(caller: "cli", agentId: "helper", sessionId: session.id)
        ]
        for context in contexts {
            _ = try await host.runTool("change", argumentsJSON: "{}", context: context)
        }
        let stored = try host.activityLog.entries(limit: -1)

        func list(_ query: [String: String]) async throws -> [UUID] {
            let response = await handlers.handle(HandlerRequest(method: "GET", path: "activity", query: query))
            #expect(response.status == 200)
            return try AgentsJSON.decode([ActivityEntry].self, from: body(response)).map(\.id)
        }
        #expect(try await list([:]) == stored.map(\.id))
        #expect(try await list(["limit": "2"]) == Array(stored.prefix(2)).map(\.id))
        #expect(try await list(["limit": "-1"]).count == 3)
        #expect(try await list(["limit": "0"]).isEmpty)
        #expect(try await list(["agent": "helper"]) == [stored[0].id, stored[2].id])
        #expect(try await list(["session": session.id.uuidString]) == [stored[0].id])

        let one = await handlers.handle(HandlerRequest(method: "GET", path: "activity/\(stored[1].id.uuidString)"))
        let fetched = try AgentsJSON.decode(ActivityEntry.self, from: body(one))
        #expect(fetched.id == stored[1].id)
        #expect(fetched.agentId == "other")
        for path in ["activity/\(UUID().uuidString)", "activity/not-a-uuid"] {
            #expect(await handlers.handle(HandlerRequest(method: "GET", path: path)).status == 404)
        }
    }

    @Test("GET activity refuses a limit below -1 or not an integer, and a session that is not a UUID")
    func activityBadQuery() async throws {
        let (handlers, _) = try makeHandlers()
        for query in [["limit": "-2"], ["limit": "ten"], ["limit": "1.5"], ["session": "nope"]] {
            let response = await handlers.handle(HandlerRequest(method: "GET", path: "activity", query: query))
            #expect(response.status == 400)
            #expect(errorCode(response) == "bad_request")
        }
    }

    /// Handlers on a host whose mutating `change` tool's inverse is the
    /// undo-only `revert`, with `count` external runs of `change` logged.
    private func undoHandlers(
        revert: RecordingTool = RecordingTool(name: "revert"), count: Int = 1
    ) async throws -> (handlers: AgentHandlers, entries: [ActivityEntry], revert: RecordingTool) {
        let change = RecordingTool(name: "change", inverse: ToolInvocation(tool: "revert", argumentsJSON: "{}"))
        let host = try makeHost(script: ScriptedRuntime(), tools: [change], undoTools: [revert])
        for _ in 0..<count {
            _ = try await host.runTool("change", argumentsJSON: "{}", context: ToolCallContext(caller: "cli"))
        }
        return (AgentHandlers(host: host), try host.activityLog.entries(limit: -1), revert)
    }

    @Test("undo runs the inverse and labels it with the body's caller, else external")
    func activityUndo() async throws {
        let (handlers, entries, revert) = try await undoHandlers(count: 2)

        let labelled = try await post(handlers, "activity/\(entries[0].id.uuidString)/undo", ["caller": "cli"])
        #expect(labelled.status == 200)
        let result = try AgentsJSON.decode(UndoResult.self, from: body(labelled))
        #expect(result.undone.id == entries[0].id)
        #expect(result.undo.agentId == "cli")
        #expect(result.undo.undoOf == entries[0].id)

        let unlabelled = await handlers.handle(HandlerRequest(
            method: "POST", path: "activity/\(entries[1].id.uuidString)/undo"))
        #expect(unlabelled.status == 200)
        #expect(try AgentsJSON.decode(UndoResult.self, from: body(unlabelled)).undo.agentId == "external")
        #expect(revert.runs.count == 2)
    }

    @Test("undo answers not_found, already_undone and not_invertible")
    func activityUndoRefusals() async throws {
        let (handlers, entries, revert) = try await undoHandlers()
        for path in ["activity/\(UUID().uuidString)/undo", "activity/not-a-uuid/undo"] {
            let missing = try await post(handlers, path)
            #expect(missing.status == 404)
            #expect(errorCode(missing) == "not_found")
        }

        let path = "activity/\(entries[0].id.uuidString)/undo"
        #expect(try await post(handlers, path).status == 200)
        let twice = try await post(handlers, path)
        #expect(twice.status == 409)
        #expect(errorCode(twice) == "already_undone")
        #expect(revert.runs.count == 1)

        let plain = RecordingTool(name: "plain")
        let host = try makeHost(script: ScriptedRuntime(), tools: [plain])
        _ = try await host.runTool("plain", argumentsJSON: "{}", context: ToolCallContext(caller: "cli"))
        let entry = try #require(try host.activityLog.entries(limit: 1).first)
        let none = try await post(AgentHandlers(host: host), "activity/\(entry.id.uuidString)/undo")
        #expect(none.status == 409)
        #expect(errorCode(none) == "not_invertible")
    }

    @Test("undo of a changed target is 409 conflict, of a missing one 404 target_not_found; neither is marked")
    func activityUndoTargetFailures() async throws {
        let conflicting = RecordingTool(
            name: "revert", failure: ClassifiedFailure(toolFailureKind: .conflict, message: "It changed since"))
        let (handlers, entries, _) = try await undoHandlers(revert: conflicting)
        let conflict = try await post(handlers, "activity/\(entries[0].id.uuidString)/undo")
        #expect(conflict.status == 409)
        #expect(errorCode(conflict) == "conflict")
        #expect(errorMessage(conflict) == "It changed since")
        let after = await handlers.handle(HandlerRequest(method: "GET", path: "activity/\(entries[0].id.uuidString)"))
        #expect(try AgentsJSON.decode(ActivityEntry.self, from: body(after)).undoneAt == nil)

        let missing = RecordingTool(
            name: "revert", failure: ClassifiedFailure(toolFailureKind: .notFound, message: "It is gone"))
        let (other, otherEntries, _) = try await undoHandlers(revert: missing)
        let gone = try await post(other, "activity/\(otherEntries[0].id.uuidString)/undo")
        #expect(gone.status == 404)
        #expect(errorCode(gone) == "target_not_found")
    }

    @Test("the governance routes answer 404 No such route for a method or shape they do not serve")
    func governanceNoRoute() async throws {
        let (handlers, _) = try makeHandlers()
        let id = UUID().uuidString
        let requests = [
            HandlerRequest(method: "DELETE", path: "approvals/\(id)"),
            HandlerRequest(method: "GET", path: "approvals/\(id)/approve"),
            HandlerRequest(method: "PUT", path: "permissions/external"),
            HandlerRequest(method: "GET", path: "activity/\(id)/undo"),
            HandlerRequest(method: "POST", path: "approvals/\(id)/maybe"),
            HandlerRequest(method: "POST", path: "activity/\(id)/redo")
        ]
        for request in requests {
            let response = await handlers.handle(request)
            #expect(response.status == 404)
            #expect(errorMessage(response) == "No such route")
        }
    }
}

@Suite("ModelHandlers")
struct ModelHandlersTests {

    private func entryBody(_ entry: ModelEntry, secrets: [String: String]? = nil) throws -> Data {
        var object: [String: Any] = [
            "entry": try JSONSerialization.jsonObject(with: AgentsJSON.encode(entry))
        ]
        if let secrets { object["secrets"] = secrets }
        return try jsonBody(object)
    }

    @Test("POST creates an entry (201) and refuses an existing id (409)")
    func create() async throws {
        let secrets = FakeModelSecrets()
        let handlers = ModelHandlers(registry: try makeRegistry(secrets: secrets))
        let entry = makeEntry(roles: ["fast"])
        let created = await handlers.handle(HandlerRequest(
            method: "POST", path: "", body: try entryBody(entry, secrets: ["apiKey": "sk-secret"])))
        #expect(created.status == 201)
        let json = String(bytes: body(created), encoding: .utf8) ?? ""
        #expect(!json.contains("sk-secret"))
        #expect(json.contains("apiKey"))
        #expect(secrets.value(for: entry.id, field: "apiKey") == "sk-secret")

        let duplicate = await handlers.handle(HandlerRequest(method: "POST", path: "", body: try entryBody(entry)))
        #expect(duplicate.status == 409)

        let list = await handlers.handle(HandlerRequest(method: "GET", path: ""))
        #expect(try AgentsJSON.decode([ModelEntry].self, from: body(list)).map(\.id) == [entry.id])
    }

    @Test("concurrent POSTs of one id answer one 201 and the rest 409")
    func concurrentModelCreates() async throws {
        let handlers = ModelHandlers(registry: try makeRegistry())
        let payload = try entryBody(makeEntry())

        let statuses = await withTaskGroup(of: Int.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    await handlers.handle(HandlerRequest(method: "POST", path: "", body: payload)).status
                }
            }
            return await group.reduce(into: [Int]()) { $0.append($1) }
        }

        #expect(statuses.sorted() == [201] + Array(repeating: 409, count: 7))
    }

    @Test("a refused plugin is 422 with its load error")
    func refusedPluginIsUnprocessable() async throws {
        var runtime = ScriptedRuntime().runtime
        runtime.discover = { _ in [] }
        runtime.refused = { _ in
            [PluginLoadFailure(identifier: FakePluginConstants.identifier, displayName: "Fake", message: "rebuild it")]
        }
        let registry = try makeRegistry(runtime: runtime)
        let entry = makeEntry()
        try registry.upsert(entry, secrets: nil)
        let handlers = ModelHandlers(registry: registry)

        let response = await handlers.handle(HandlerRequest(method: "GET", path: "\(entry.id.uuidString)/models"))

        #expect(response.status == 422)
        let decoded = try AgentsJSON.decode(HandlerError.self, from: body(response))
        #expect(decoded.message == "rebuild it")
    }

    @Test("an invalid entry is 400")
    func invalid() async throws {
        let handlers = ModelHandlers(registry: try makeRegistry())
        let response = await handlers.handle(HandlerRequest(
            method: "POST", path: "", body: try entryBody(makeEntry(name: ""))))
        #expect(response.status == 400)
        let malformed = await handlers.handle(HandlerRequest(method: "POST", path: "", body: Data("{}".utf8)))
        #expect(malformed.status == 400)
    }

    @Test("GET, PUT and DELETE one entry")
    func entryRoutes() async throws {
        let registry = try makeRegistry()
        let handlers = ModelHandlers(registry: registry)
        var entry = makeEntry()
        try registry.upsert(entry, secrets: nil)
        let path = entry.id.uuidString

        #expect(await handlers.handle(HandlerRequest(method: "GET", path: path)).status == 200)
        entry.configuration.name = "Renamed"
        let put = await handlers.handle(HandlerRequest(method: "PUT", path: path, body: try entryBody(entry)))
        #expect(put.status == 200)
        #expect(try registry.get(entry.id)?.configuration.name == "Renamed")

        let wrongPath = await handlers.handle(HandlerRequest(
            method: "PUT", path: UUID().uuidString, body: try entryBody(entry)))
        #expect(wrongPath.status == 400)
        let absent = makeEntry()
        let putAbsent = await handlers.handle(HandlerRequest(
            method: "PUT", path: absent.id.uuidString, body: try entryBody(absent)))
        #expect(putAbsent.status == 404)

        #expect(await handlers.handle(HandlerRequest(method: "DELETE", path: path)).status == 204)
        #expect(await handlers.handle(HandlerRequest(method: "GET", path: path)).status == 404)
        #expect(await handlers.handle(HandlerRequest(method: "DELETE", path: path)).status == 404)
    }

    @Test("resolve needs a role and answers 404 when no entry holds it")
    func resolve() async throws {
        let registry = try makeRegistry()
        let handlers = ModelHandlers(registry: registry)
        let entry = makeEntry(roles: ["smart"])
        try registry.upsert(entry, secrets: nil)
        #expect(await handlers.handle(HandlerRequest(method: "GET", path: "resolve")).status == 400)
        #expect(await handlers.handle(HandlerRequest(method: "GET", path: "resolve", query: ["role": "fast"])).status
            == 404)
        let found = await handlers.handle(HandlerRequest(method: "GET", path: "resolve", query: ["role": "smart"]))
        #expect(try AgentsJSON.decode(ModelEntry.self, from: body(found)).id == entry.id)
    }

    @Test("plugins and test")
    func pluginsAndTest() async throws {
        let script = ScriptedRuntime(rounds: [[.textDelta("OK"), .end(stopReason: "end_turn")]])
        let registry = try makeRegistry(runtime: script.runtime)
        let handlers = ModelHandlers(registry: registry)
        let plugins = await handlers.handle(HandlerRequest(method: "GET", path: "plugins"))
        #expect(try AgentsJSON.decode([PluginSummary].self, from: body(plugins)).count == 1)

        let entry = makeEntry()
        try registry.upsert(entry, secrets: nil)
        let tested = await handlers.handle(HandlerRequest(method: "POST", path: "\(entry.id.uuidString)/test"))
        #expect(try AgentsJSON.decode(ModelTestResult.self, from: body(tested)).isOK)
        #expect(await handlers.handle(HandlerRequest(method: "POST", path: "\(UUID().uuidString)/test")).status
            == 404)
    }
}
