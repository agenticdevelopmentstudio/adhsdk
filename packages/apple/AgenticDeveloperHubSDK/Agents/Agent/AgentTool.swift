import Foundation

/// Whether a tool runs without asking (`auto`), only once approved (`ask`), or
/// not at all (`never`). The host's gate reads it on every call; a tool's `run`
/// never checks it. A value outside the three refuses to decode.
public enum ToolPermission: String, Codable, Sendable {
    case auto, ask, never
}

/// One capability a host offers its agents (and, through the MCP bridge, other
/// clients): a JSON-in, JSON-out function with a schema.
public protocol AgentTool: Sendable {
    var name: String { get }
    var description: String { get }
    /// The JSON Schema of the arguments. A mutating tool requires a `reason`
    /// string, which the host records in its activity entry.
    var inputSchemaJSON: String { get }
    var permissionDefault: ToolPermission { get }
    /// Whether running it changes state; a mutating tool's run is reported as
    /// an `ActivityEntry` and returns its undo as `ToolOutcome.inverse`.
    var isMutating: Bool { get }
    func run(argumentsJSON: String, context: ToolCallContext) async throws -> ToolOutcome
}

/// Who is running a tool: the caller (`agent`, `external`, a CLI, …) and, from
/// an agent's turn, which agent and session.
public struct ToolCallContext: Sendable, Equatable {
    public var caller: String
    public var agentId: String?
    public var sessionId: UUID?

    public init(caller: String, agentId: String? = nil, sessionId: UUID? = nil) {
        self.caller = caller
        self.agentId = agentId
        self.sessionId = sessionId
    }
}

/// A tool call as data: which tool, with which arguments.
public struct ToolInvocation: Codable, Sendable, Equatable {
    public var tool: String
    public var argumentsJSON: String

    public init(tool: String, argumentsJSON: String) {
        self.tool = tool
        self.argumentsJSON = argumentsJSON
    }
}

/// What a tool returns.
public struct ToolOutcome: Codable, Sendable, Equatable {
    /// What the model sees.
    public var resultJSON: String
    /// One human line, for narration.
    public var summary: String
    /// A mutating tool's undo, as data; the host keeps it in its activity log.
    public var inverse: ToolInvocation?
    /// Whether the run changed anything. A mutating run that reports false is
    /// not logged, so it leaves no activity entry and no undo. Missing on
    /// decode means true.
    public var changed: Bool

    public init(resultJSON: String, summary: String, inverse: ToolInvocation? = nil, changed: Bool = true) {
        self.resultJSON = resultJSON
        self.summary = summary
        self.inverse = inverse
        self.changed = changed
    }

    private enum CodingKeys: String, CodingKey {
        case resultJSON, summary, inverse, changed
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        resultJSON = try container.decode(String.self, forKey: .resultJSON)
        summary = try container.decode(String.self, forKey: .summary)
        inverse = try container.decodeIfPresent(ToolInvocation.self, forKey: .inverse)
        changed = try container.decodeIfPresent(Bool.self, forKey: .changed) ?? true
    }
}

/// Why a tool call could not be run at all, as distinct from a tool that ran
/// and threw.
public enum AgentToolError: Error, LocalizedError, Equatable {
    case unknownTool(String)
    /// The arguments were not a JSON object.
    case invalidArguments(tool: String)
    /// The gate refused the call: the tool's effective permission is `never`.
    case refused(tool: String)
    /// The approver declined the request to run the tool.
    case denied(tool: String)
    /// No answer to the request to run the tool came in time.
    case approvalTimedOut(tool: String)

    public var errorDescription: String? {
        switch self {
        case .unknownTool(let name): return "Unknown tool '\(name)'"
        case .invalidArguments(let tool): return "The arguments for '\(tool)' are not a JSON object"
        case .refused(let tool): return "refused: \(tool) is set to never"
        case .denied(let tool): return "denied: the request to run \(tool) was denied"
        case .approvalTimedOut(let tool): return "approval timed out: no answer to the request to run \(tool)"
        }
    }
}

/// How a tool failed when the failure is about its target, so the host's undo
/// can tell the two apart: the target is gone (`notFound`), or it has changed
/// since the run being undone (`conflict`).
public enum ToolFailureKind: Sendable, Equatable {
    case notFound, conflict
}

/// A tool error that says how it failed. The host's undo maps `notFound` to
/// `ActivityError.targetNotFound` and `conflict` to `ActivityError.conflict`;
/// an error that does not conform is unclassified.
public protocol ClassifiedToolError: Error {
    var toolFailureKind: ToolFailureKind { get }
}
