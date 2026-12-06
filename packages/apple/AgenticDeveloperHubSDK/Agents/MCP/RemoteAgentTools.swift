import Foundation

/// The tools of an agent host in another process, reached through its
/// handlers: `GET tools` lists them, `POST tools/<name>` runs one with caller
/// `external`. The transport is the caller's — HTTP to a daemon, XPC, or an
/// `AgentHandlers` in the same process for a test.
///
/// The host gates every call with its `external` permission set, so a call may
/// wait for an approval (up to the host's 120 s approval timeout). Each request
/// therefore waits up to `requestTimeout` (180 s) for its reply, and a
/// transport with a timeout of its own must allow at least as long. A call the
/// gate stopped throws the host's `AgentToolError` (`refused`, `denied`,
/// `approvalTimedOut`), whose description says why.
///
/// The gate restrains a cooperating caller only: over a transport that also
/// reaches the host's governance routes, a caller can approve its own `ask`
/// request or undo any entry without the gate (see `AgentHandlers`). Keep
/// those routes off the transport handed here when that matters.
public struct RemoteAgentTools: Sendable {

    /// Sends a request to the host's agent mount (paths are relative to it,
    /// e.g. `["tools"]`) and returns its reply.
    public typealias Transport = @Sendable (HandlerRequest) async throws -> HandlerResponse

    /// How long a request waits for its reply by default: longer than the
    /// host's 120 s approval timeout, so a call nobody answers comes back as
    /// `approvalTimedOut` from the host rather than being cut off here first.
    public static let requestTimeout: Duration = .seconds(180)

    private let transport: Transport
    private let caller: String

    /// `timeout` bounds each request; the transport is cancelled when it
    /// passes, and the request throws `RemoteAgentToolError.timedOut`.
    public init(
        caller: String = AgentHandlers.defaultToolCaller,
        timeout: Duration = RemoteAgentTools.requestTimeout,
        transport: @escaping Transport
    ) {
        self.caller = caller
        let send = transport
        self.transport = { request in try await Self.send(request, through: send, timeout: timeout) }
    }

    /// The host's tools, each running remotely when run.
    public func load() async throws -> [any AgentTool] {
        let body = try Self.success(try await transport(HandlerRequest(method: "GET", path: ["tools"])))
        guard let list = try JSONSerialization.jsonObject(with: body) as? [[String: Any]] else {
            throw RemoteAgentToolError.malformedReply("Expected a JSON array of tools")
        }
        return try list.map { info in
            guard let name = info["name"] as? String, !name.isEmpty else {
                throw RemoteAgentToolError.malformedReply("A tool has no name")
            }
            let schema = info["input_schema"] ?? [String: Any]()
            let schemaData = try JSONSerialization.data(withJSONObject: schema, options: [.sortedKeys])
            let permission = (info["default"] as? String) ?? (info["permission"] as? String)
            return RemoteAgentTool(
                name: name,
                description: info["description"] as? String ?? "",
                inputSchemaJSON: String(bytes: schemaData, encoding: .utf8) ?? "{}",
                permissionDefault: permission.flatMap(ToolPermission.init) ?? .auto,
                isMutating: info["mutating"] as? Bool ?? false,
                caller: caller,
                transport: transport)
        }
    }

    /// The transport's reply to `request`, or `timedOut` once `timeout` passes
    /// first (the transport's task is cancelled then).
    static func send(
        _ request: HandlerRequest, through transport: @escaping Transport, timeout: Duration
    ) async throws -> HandlerResponse {
        try await withThrowingTaskGroup(of: HandlerResponse.self) { group in
            group.addTask { try await transport(request) }
            group.addTask {
                try await Task.sleep(for: timeout)
                throw RemoteAgentToolError.timedOut(timeout)
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw CancellationError() }
            return first
        }
    }

    /// The body of a 2xx JSON reply; anything else throws, with the host's
    /// message. For a call to `tool`, a gate outcome (`refused`, `denied`,
    /// `approval_timed_out`) throws the matching `AgentToolError`.
    static func success(_ response: HandlerResponse, tool: String? = nil) throws -> Data {
        guard case let .json(status, body) = response else {
            throw RemoteAgentToolError.malformedReply("Expected JSON, got an event stream")
        }
        guard (200..<300).contains(status) else {
            let error = try? AgentsJSON.decode(HandlerError.self, from: body)
            if let tool, let gate = error.flatMap({ gateError($0.error, tool: tool) }) { throw gate }
            let message = error?.message ?? String(bytes: body, encoding: .utf8) ?? ""
            throw RemoteAgentToolError.failed(status: status, message: message)
        }
        return body
    }

    /// The gate error a reply's code names, or nil for any other code.
    static func gateError(_ code: String, tool: String) -> AgentToolError? {
        switch code {
        case HandlerError.refusedCode: return .refused(tool: tool)
        case HandlerError.deniedCode: return .denied(tool: tool)
        case HandlerError.approvalTimedOutCode: return .approvalTimedOut(tool: tool)
        default: return nil
        }
    }
}

/// Why a remote tool call failed.
public enum RemoteAgentToolError: Error, LocalizedError, Equatable {
    /// The host answered with an error status (404 unknown tool, 422 the tool threw, …).
    case failed(status: Int, message: String)
    case malformedReply(String)
    /// No reply came within the timeout.
    case timedOut(Duration)

    public var errorDescription: String? {
        switch self {
        case .failed(_, let message): return message
        case .malformedReply(let message): return message
        case .timedOut(let timeout):
            return "No reply from the agent host within \(timeout.components.seconds) seconds"
        }
    }
}

/// One tool of a remote host.
struct RemoteAgentTool: AgentTool {
    let name: String
    let description: String
    let inputSchemaJSON: String
    let permissionDefault: ToolPermission
    let isMutating: Bool
    let caller: String
    let transport: RemoteAgentTools.Transport

    /// Posts `{arguments, caller}`; the context's caller is replaced by the
    /// remote set's, since the host sees this process as one caller. Empty
    /// arguments are sent as `{}`; anything else that is not a JSON object is
    /// refused with `invalidArguments` and never sent.
    func run(argumentsJSON: String, context _: ToolCallContext) async throws -> ToolOutcome {
        let arguments: [String: Any]
        if argumentsJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            arguments = [:]
        } else if let object = (try? JSONSerialization.jsonObject(with: Data(argumentsJSON.utf8))) as? [String: Any] {
            arguments = object
        } else {
            throw AgentToolError.invalidArguments(tool: name)
        }
        let body = try JSONSerialization.data(withJSONObject: ["arguments": arguments, "caller": caller])
        let reply = try await transport(HandlerRequest(method: "POST", path: ["tools", name], body: body))
        return try AgentsJSON.decode(ToolOutcome.self, from: RemoteAgentTools.success(reply, tool: name))
    }
}
