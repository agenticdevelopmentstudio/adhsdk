// Agents/Client/AgentClient.swift
import Foundation

/// A typed, headless client for the agent and model routes `AgentHandlers`
/// and `ModelHandlers` serve. A screen calls a method and gets a decoded value
/// or an `AgentClientError`; how the request travels is the transport's.
///
/// The client keeps no state and no cache: every call asks the transport
/// again, and both live streams are the transport's own, forwarded unchanged.
///
/// Recipe: `cookbook/ai/agents/agent-client.md`.
public final class AgentClient: Sendable {

    public let transport: any AgentTransport

    public init(transport: any AgentTransport) {
        self.transport = transport
    }

    // MARK: - Streams

    /// The envelopes of one session as they happen (the transport's stream).
    public func events(session: UUID) -> AsyncStream<AgentEnvelope> {
        transport.events(session: session)
    }

    /// Every activity entry recorded or undone (the transport's stream).
    public func activityFeed() -> AsyncStream<ActivityFeedItem> {
        transport.activityFeed()
    }

    // MARK: - Agents

    public func agents() async throws -> [AgentDefinition] {
        try await call("GET", ["agent", "agents"])
    }

    public func agent(_ id: String) async throws -> AgentDefinition {
        try await call("GET", ["agent", "agents", id])
    }

    /// Saves the whole definition and returns what the host saved.
    public func saveAgent(_ agent: AgentDefinition) async throws -> AgentDefinition {
        try await call("PUT", ["agent", "agents", agent.id], body: agent)
    }

    /// The host's shipped definition of `id`; throws code `no_default` (404)
    /// when it has none.
    public func defaultAgent(_ id: String) async throws -> AgentDefinition {
        try await call("GET", ["agent", "agents", id, "default"])
    }

    // MARK: - Sessions

    public func sessions(agent: String? = nil) async throws -> [AgentSessionInfo] {
        var query: [String: String] = [:]
        if let agent { query["agent"] = agent }
        return try await call("GET", ["agent", "sessions"], query: query)
    }

    public func session(_ id: UUID) async throws -> AgentSessionDetail {
        try await call("GET", ["agent", "sessions", id.uuidString])
    }

    public func createSession(agent: String, title: String) async throws -> AgentSessionInfo {
        try await call("POST", ["agent", "sessions"], body: NewSessionBody(agent: agent, title: title))
    }

    /// Starts a turn and returns once the host accepted it; the turn's output
    /// arrives through `events(session:)`.
    public func send(session: UUID, text: String) async throws {
        try await perform("POST", ["agent", "sessions", session.uuidString, "messages"],
                          body: TextBody(text: text))
    }

    public func interrupt(session: UUID) async throws {
        try await perform("POST", ["agent", "sessions", session.uuidString, "interrupt"])
    }

    // MARK: - Tools, permissions and approvals

    /// The host's tools in its order, with their permission in the `external` set.
    public func tools() async throws -> [AgentToolInfo] {
        let reply = try await exchange("GET", ["agent", "tools"], query: [:], body: nil)
        do {
            return try AgentToolInfo.decodeList(reply.body)
        } catch {
            throw AgentClientError(status: reply.status, code: AgentClientError.badReplyCode,
                                   message: String(describing: error))
        }
    }

    /// Every tool's permission in `set` (an agent id or `external`).
    public func permissions(set: String) async throws -> [ToolPermissionInfo] {
        try await call("GET", ["agent", "permissions", set])
    }

    /// Sets, or with nil clears, `tool`'s override in `set`.
    public func setPermission(set: String, tool: String, permission: ToolPermission?) async throws
        -> ToolPermissionInfo {
        try await call("PUT", ["agent", "permissions", set, tool], body: PermissionBody(permission: permission))
    }

    /// The pending approval requests.
    public func approvals() async throws -> [ApprovalRequest] {
        try await call("GET", ["agent", "approvals"])
    }

    public func approval(_ id: UUID) async throws -> ApprovalRequest {
        try await call("GET", ["agent", "approvals", id.uuidString])
    }

    public func approve(_ id: UUID, by approver: String) async throws -> ApprovalRequest {
        try await call("POST", ["agent", "approvals", id.uuidString, "approve"], body: ByBody(by: approver))
    }

    public func deny(_ id: UUID, by approver: String) async throws -> ApprovalRequest {
        try await call("POST", ["agent", "approvals", id.uuidString, "deny"], body: ByBody(by: approver))
    }

    // MARK: - Activity and models

    /// Activity entries, newest first; `limit` -1 returns every entry.
    public func activity(limit: Int, agent: String? = nil, session: UUID? = nil) async throws -> [ActivityEntry] {
        var query = ["limit": String(limit)]
        if let agent { query["agent"] = agent }
        if let session { query["session"] = session.uuidString }
        return try await call("GET", ["agent", "activity"], query: query)
    }

    public func undo(entry: UUID, caller: String) async throws -> UndoResult {
        try await call("POST", ["agent", "activity", entry.uuidString, "undo"], body: CallerBody(caller: caller))
    }

    /// The enabled entry that holds `role`; throws status 404 when none does.
    public func resolve(role: String) async throws -> ModelEntry {
        try await call("GET", ["models", "resolve"], query: ["role": role])
    }

    public func models() async throws -> [ModelEntry] {
        try await call("GET", ["models"])
    }

    // MARK: - Plumbing

    private static let successStatuses: Set<Int> = [200, 201, 202, 204]

    /// A request whose success reply decodes as `Value`.
    private func call<Value: Decodable>(
        _ method: String, _ path: [String], query: [String: String] = [:]
    ) async throws -> Value {
        try await call(method, path, query: query, bodyData: nil)
    }

    private func call<Value: Decodable, Body: Encodable>(
        _ method: String, _ path: [String], query: [String: String] = [:], body: Body
    ) async throws -> Value {
        try await call(method, path, query: query, bodyData: try AgentsJSON.encode(body))
    }

    private func call<Value: Decodable>(
        _ method: String, _ path: [String], query: [String: String], bodyData: Data?
    ) async throws -> Value {
        let reply = try await exchange(method, path, query: query, body: bodyData)
        do {
            return try AgentsJSON.decode(Value.self, from: reply.body)
        } catch {
            throw AgentClientError(status: reply.status, code: AgentClientError.badReplyCode,
                                   message: String(describing: error))
        }
    }

    /// A request with no result: any success status, whatever the body.
    private func perform(_ method: String, _ path: [String]) async throws {
        _ = try await exchange(method, path, query: [:], body: nil)
    }

    private func perform<Body: Encodable>(_ method: String, _ path: [String], body: Body) async throws {
        _ = try await exchange(method, path, query: [:], body: try AgentsJSON.encode(body))
    }

    /// Sends through the transport and turns a failure or a non-success
    /// status into an `AgentClientError`.
    private func exchange(
        _ method: String, _ path: [String], query: [String: String], body: Data?
    ) async throws -> AgentTransportReply {
        let reply: AgentTransportReply
        do {
            reply = try await transport.request(method: method, path: path, query: query, body: body)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw AgentClientError(status: 0, code: AgentClientError.unreachableCode,
                                   message: error.localizedDescription)
        }
        guard Self.successStatuses.contains(reply.status) else {
            throw AgentClientError(reply: reply)
        }
        return reply
    }

    // MARK: - Bodies

    private struct NewSessionBody: Encodable { let agent: String; let title: String }
    private struct TextBody: Encodable { let text: String }
    private struct ByBody: Encodable { let by: String } // swiftlint:disable:this identifier_name
    private struct CallerBody: Encodable { let caller: String }

    /// `{"permission":…}`, with the key present and null when clearing.
    private struct PermissionBody: Encodable {
        let permission: ToolPermission?

        private enum CodingKeys: String, CodingKey { case permission }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            if let permission {
                try container.encode(permission, forKey: .permission)
            } else {
                try container.encodeNil(forKey: .permission)
            }
        }
    }
}

// MARK: - Errors

/// A route's refusal, a reply that did not decode, or no answer at all.
///
/// `code` is the host's error code (`no_default`, `conflict`, …),
/// `http_<status>` when the body names none, `bad_reply` when a success body
/// did not decode, and `unreachable` (status 0) when the transport got no answer.
public struct AgentClientError: Error, Equatable, Sendable, LocalizedError {
    public static let unreachableCode = "unreachable"
    public static let badReplyCode = "bad_reply"

    public var status: Int
    public var code: String
    public var message: String

    public init(status: Int, code: String, message: String) {
        self.status = status
        self.code = code
        self.message = message
    }

    /// Whether the transport got no answer (the daemon is not running).
    public var isUnreachable: Bool {
        status == 0 && code == Self.unreachableCode
    }

    public var errorDescription: String? {
        message.isEmpty ? code : message
    }

    /// Decodes a non-success reply: `{"error":"<code>","message":"…"}`, or
    /// `{"code":"<code>","error":"…"}`; anything else is `http_<status>`.
    init(reply: AgentTransportReply) {
        let fallback = "http_\(reply.status)"
        guard let object = (try? JSONSerialization.jsonObject(with: reply.body)) as? [String: Any] else {
            self.init(status: reply.status, code: fallback, message: "")
            return
        }
        if let message = object["message"] as? String {
            self.init(status: reply.status, code: (object["error"] as? String) ?? fallback, message: message)
        } else if let code = object["code"] as? String {
            self.init(status: reply.status, code: code, message: (object["error"] as? String) ?? "")
        } else {
            self.init(status: reply.status, code: fallback, message: "")
        }
    }
}

// MARK: - Tool info

/// One tool as `GET agent/tools` lists it.
public struct AgentToolInfo: Sendable, Equatable {
    public var name: String
    public var description: String
    /// The input schema as a JSON object string.
    public var inputSchemaJSON: String
    /// What the gate applies to an external call.
    public var permission: ToolPermission
    /// The tool's own default.
    public var defaultPermission: ToolPermission
    public var mutating: Bool

    public init(
        name: String, description: String, inputSchemaJSON: String, permission: ToolPermission,
        defaultPermission: ToolPermission, mutating: Bool
    ) {
        self.name = name
        self.description = description
        self.inputSchemaJSON = inputSchemaJSON
        self.permission = permission
        self.defaultPermission = defaultPermission
        self.mutating = mutating
    }

    struct MalformedTool: Error, CustomStringConvertible {
        let index: Int
        var description: String { "Tool \(index) is malformed" }
    }

    /// `[{name, description, input_schema, permission, default, mutating}]`.
    /// The schema is any JSON value, so the list is read with
    /// `JSONSerialization` rather than `Decodable`.
    static func decodeList(_ data: Data) throws -> [AgentToolInfo] {
        guard let list = try JSONSerialization.jsonObject(with: data) as? [Any] else {
            throw MalformedTool(index: -1)
        }
        return try list.enumerated().map { index, item in
            guard let object = item as? [String: Any],
                  let name = object["name"] as? String,
                  let permission = (object["permission"] as? String).flatMap(ToolPermission.init(rawValue:)),
                  let defaultPermission = (object["default"] as? String).flatMap(ToolPermission.init(rawValue:))
            else { throw MalformedTool(index: index) }
            let schema = object["input_schema"] ?? [String: Any]()
            let schemaData = (try? JSONSerialization.data(withJSONObject: schema, options: [.sortedKeys])) ?? Data()
            return AgentToolInfo(
                name: name,
                description: (object["description"] as? String) ?? "",
                inputSchemaJSON: String(bytes: schemaData, encoding: .utf8) ?? "{}",
                permission: permission,
                defaultPermission: defaultPermission,
                mutating: (object["mutating"] as? Bool) ?? false)
        }
    }
}

// MARK: - Describing a tool call

extension AgentClient {

    static let describeValueLimit = 40
    static let describeSummaryLimit = 120

    /// The short argument summary a running tool row shows before the host's
    /// own: every key but `reason`, sorted, as `key=value`, joined with `, `.
    /// A value over 40 characters, and the whole summary over 120, is cut to
    /// that length, its last character `…`. Arguments that are not a JSON
    /// object, or hold nothing but `reason`, give "". The tool name is not
    /// part of it; `tool` is there for a later host to tailor it.
    public static func describe(tool: String, argumentsJSON: String) -> String {
        guard let object = (try? JSONSerialization.jsonObject(with: Data(argumentsJSON.utf8))) as? [String: Any]
        else { return "" }
        let parts = object.keys.filter { $0 != "reason" }.sorted().map { key in
            "\(key)=\(truncated(render(object[key] as Any), to: describeValueLimit))"
        }
        return truncated(parts.joined(separator: ", "), to: describeSummaryLimit)
    }

    private static func render(_ value: Any) -> String {
        switch value {
        case let string as String:
            return string
        case let array as [Any]:
            guard array.count <= 3, array.allSatisfy(isScalar) else { return "\(array.count) items" }
            return "[" + array.map(render).joined(separator: ", ") + "]"
        case is [String: Any]:
            return "{…}"
        default:
            // A number, a boolean or null: its JSON literal.
            let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])
            return data.flatMap { String(bytes: $0, encoding: .utf8) } ?? "null"
        }
    }

    private static func isScalar(_ value: Any) -> Bool {
        !(value is [Any]) && !(value is [String: Any])
    }

    private static func truncated(_ text: String, to limit: Int) -> String {
        guard text.count > limit else { return text }
        return String(text.prefix(limit - 1)) + "…"
    }
}
