import Foundation
import AIPluginKit

/// When an agent looks at something new arriving at its host: never, after the
/// host has handled it, or before (so it can act on it first).
public enum ArrivalMode: String, Codable, Sendable {
    case off, after, before
}

/// An agent: a prompt, a model and how it uses its host's tools.
public struct AgentDefinition: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var prompt: String
    public var model: ModelSelector
    /// Per-tool overrides of `AgentTool.permissionDefault`: the agent's
    /// permission set, read by the host's gate on every call.
    public var toolPermissions: [String: ToolPermission]
    public var arrival: ArrivalMode
    /// How long a `before` arrival turn may take before the host interrupts it.
    public var deadlineSeconds: Double
    /// The thinking budget a turn asks for: nil inherits the resolved model
    /// entry's `thinkingBudgetTokens`, 0 (or less) turns thinking off, N asks
    /// for N tokens.
    public var thinkingBudgetTokens: Int?
    public var enabled: Bool
    /// The model a turn started by `AgentHost.trigger` uses instead of `model`;
    /// nil uses `model`. Encoded as `arrival_model`, omitted when nil. An
    /// arrival selector that does not resolve fails the turn; there is no
    /// fallback to `model`.
    public var arrivalModel: ModelSelector?

    /// The deadline of a new definition, and of a decoded one that has none. A
    /// stored definition that has a deadline keeps it.
    public static let defaultDeadlineSeconds: Double = 2

    /// The longest a `before` run waits, whatever the stored deadline says:
    /// one hour, the most a client (`rooster agent set --deadline`) may set.
    public static let maxDeadlineSeconds: Double = 3600

    public init(
        id: String,
        name: String,
        prompt: String,
        model: ModelSelector,
        toolPermissions: [String: ToolPermission] = [:],
        arrival: ArrivalMode = .off,
        deadlineSeconds: Double = AgentDefinition.defaultDeadlineSeconds,
        thinkingBudgetTokens: Int? = nil,
        enabled: Bool = true,
        arrivalModel: ModelSelector? = nil
    ) {
        self.id = id
        self.name = name
        self.prompt = prompt
        self.model = model
        self.toolPermissions = toolPermissions
        self.arrival = arrival
        self.deadlineSeconds = deadlineSeconds
        self.thinkingBudgetTokens = thinkingBudgetTokens
        self.enabled = enabled
        self.arrivalModel = arrivalModel
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, prompt, model, toolPermissions, arrival, deadlineSeconds, thinkingBudgetTokens, enabled
        case arrivalModel = "arrival_model"
    }

    /// The camelCase spelling of `arrival_model`, accepted on decode.
    private enum AlternateKeys: String, CodingKey {
        case arrivalModel
    }

    /// `id`, `name`, `prompt` and `model` are required; the rest take the
    /// memberwise init's defaults, so a client can PUT a minimal definition.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        prompt = try container.decode(String.self, forKey: .prompt)
        model = try container.decode(ModelSelector.self, forKey: .model)
        toolPermissions = try container.decodeIfPresent([String: ToolPermission].self, forKey: .toolPermissions) ?? [:]
        arrival = try container.decodeIfPresent(ArrivalMode.self, forKey: .arrival) ?? .off
        deadlineSeconds = try container.decodeIfPresent(Double.self, forKey: .deadlineSeconds)
            ?? Self.defaultDeadlineSeconds
        thinkingBudgetTokens = try container.decodeIfPresent(Int.self, forKey: .thinkingBudgetTokens)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        arrivalModel = try container.decodeIfPresent(ModelSelector.self, forKey: .arrivalModel)
            ?? decoder.container(keyedBy: AlternateKeys.self)
                .decodeIfPresent(ModelSelector.self, forKey: .arrivalModel)
    }
}

/// Who made a change recorded in the activity log: an agent's turn, an
/// external caller through the gated tool path, or the host's own user path.
public enum ActivityActor: String, Codable, Sendable {
    case agent, external, user
}

/// A record of a change a tool made, or of a gated call the user denied or let
/// expire, kept by the host's `ActivityLog` and emitted as an `AgentEvent`.
/// Every field added after phase 1 (`actor`, `inverse`, `undoneAt`,
/// `undoneBy`, `undoOf`, and from phase 4 `approval` and `trigger`) is
/// optional on decode, so an entry encoded before them still decodes.
///
/// It encodes with the `activity` event's keys (`at`, `agent_id`,
/// `session_id`, `arguments`) and snake_case for the rest (`undone_at`,
/// `undone_by`, `undo_of`, `approval`, `trigger`), so one parser reads both
/// the event and `GET activity`. Decoding also accepts the camelCase keys it
/// used to encode with.
public struct ActivityEntry: Codable, Sendable, Equatable {
    public var id: UUID
    /// When the tool ran (`at` on the event wire).
    public var occurredAt: Date
    public var actor: ActivityActor?
    /// The agent's id for an agent entry; the caller's name for an external
    /// or user entry.
    public var agentId: String
    public var sessionId: UUID?
    public var tool: String
    public var argumentsJSON: String
    /// The `reason` argument the tool was given; nil when there was none or it
    /// was empty. A consumer shows nil as "(no reason given)".
    public var reason: String?
    public var summary: String
    /// The tool call that undoes this change, from `ToolOutcome.inverse`.
    public var inverse: ToolInvocation?
    /// When this entry was undone.
    public var undoneAt: Date?
    /// The entry that undid this one.
    public var undoneBy: UUID?
    /// The entry this one undid; set on an undo entry.
    public var undoOf: UUID?
    /// How the call's `ask` approval was answered; nil when the gate was
    /// `auto` and on an undo entry.
    public var approval: ActivityApproval?
    /// What started the turn that made the call: `notice` for an arrival run,
    /// nil for a chat turn, an external call and a user change.
    public var trigger: String?
    /// The id of the tool call that made the change, carried on the
    /// `activity` event (`call_id`) so a chat session matches the entry to its
    /// tool row. Never stored: an entry read from the log has nil.
    public var callId: String?

    /// Whether the entry can be undone as far as its record goes: it has an
    /// inverse and its approval was not denied or expired. It says nothing
    /// about whether it was already undone; `undoneAt` says that.
    public var isUndoable: Bool {
        guard inverse != nil else { return false }
        switch approval?.outcome {
        case .denied, .expired: return false
        case .approved, nil: return true
        }
    }

    /// Now, to the whole second: the precision of the wire's ISO-8601 `at`.
    /// A whole number of seconds is also exact through the store's
    /// `timeIntervalSince1970`, so the entry the host emits, the row the log
    /// reads back and the entry a client decodes are equal.
    public static func now() -> Date {
        Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
    }

    /// An empty `reason` is kept as nil.
    public init(
        id: UUID = UUID(), occurredAt: Date = ActivityEntry.now(), actor: ActivityActor? = nil, agentId: String,
        sessionId: UUID?, tool: String, argumentsJSON: String, reason: String?, summary: String,
        inverse: ToolInvocation? = nil, undoneAt: Date? = nil, undoneBy: UUID? = nil, undoOf: UUID? = nil,
        approval: ActivityApproval? = nil, trigger: String? = nil, callId: String? = nil
    ) {
        self.id = id
        self.occurredAt = occurredAt
        self.actor = actor
        self.agentId = agentId
        self.sessionId = sessionId
        self.tool = tool
        self.argumentsJSON = argumentsJSON
        self.reason = reason?.isEmpty == true ? nil : reason
        self.summary = summary
        self.inverse = inverse
        self.undoneAt = undoneAt
        self.undoneBy = undoneBy
        self.undoOf = undoOf
        self.approval = approval
        self.trigger = trigger
        self.callId = callId
    }

    private enum CodingKeys: String, CodingKey {
        case id, actor, tool, reason, summary, inverse, approval, trigger
        case callId = "call_id"
        case occurredAt = "at"
        case agentId = "agent_id"
        case sessionId = "session_id"
        case argumentsJSON = "arguments"
        case undoneAt = "undone_at"
        case undoneBy = "undone_by"
        case undoOf = "undo_of"
    }

    /// The keys the entry encoded with before it matched the event wire.
    private enum LegacyKeys: String, CodingKey {
        case occurredAt, agentId, sessionId, argumentsJSON, undoneAt, undoneBy, undoOf
    }

    public init(from decoder: any Decoder) throws {
        let keys = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        func required<T: Decodable>(_ key: CodingKeys, _ old: LegacyKeys) throws -> T {
            if let value = try keys.decodeIfPresent(T.self, forKey: key) { return value }
            return try legacy.decode(T.self, forKey: old)
        }
        func optional<T: Decodable>(_ key: CodingKeys, _ old: LegacyKeys) throws -> T? {
            try keys.decodeIfPresent(T.self, forKey: key) ?? legacy.decodeIfPresent(T.self, forKey: old)
        }
        self.init(
            id: try keys.decode(UUID.self, forKey: .id),
            occurredAt: try required(.occurredAt, .occurredAt),
            actor: try keys.decodeIfPresent(ActivityActor.self, forKey: .actor),
            agentId: try required(.agentId, .agentId),
            sessionId: try optional(.sessionId, .sessionId),
            tool: try keys.decode(String.self, forKey: .tool),
            argumentsJSON: try required(.argumentsJSON, .argumentsJSON),
            reason: try keys.decodeIfPresent(String.self, forKey: .reason),
            summary: try keys.decode(String.self, forKey: .summary),
            inverse: try keys.decodeIfPresent(ToolInvocation.self, forKey: .inverse),
            undoneAt: try optional(.undoneAt, .undoneAt),
            undoneBy: try optional(.undoneBy, .undoneBy),
            undoOf: try optional(.undoOf, .undoOf),
            approval: try keys.decodeIfPresent(ActivityApproval.self, forKey: .approval),
            trigger: try keys.decodeIfPresent(String.self, forKey: .trigger),
            callId: try keys.decodeIfPresent(String.self, forKey: .callId))
    }
}

/// A conversation with one agent.
public struct AgentSessionInfo: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var agentId: String
    public var title: String?
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID, agentId: String, title: String?, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.agentId = agentId
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// The title prefix of a session an arrival turn opened (`Arrival: <notice title>`).
    public static let arrivalTitlePrefix = "Arrival: "

    /// Whether an arrival turn opened the session, so a chat window or
    /// `rooster agent chat` never resumes it.
    public var isArrival: Bool {
        title?.hasPrefix(Self.arrivalTitlePrefix) ?? false
    }
}

/// A session and every message in it, oldest first.
public struct AgentSessionDetail: Codable, Sendable, Equatable {
    public var info: AgentSessionInfo
    public var messages: [AgentMessage]

    public init(info: AgentSessionInfo, messages: [AgentMessage]) {
        self.info = info
        self.messages = messages
    }
}

/// One stored message of a session: the Codable form of `AIChatMessage`
/// (which is not Codable, and carries tool arguments as `Data`).
public struct AgentMessage: Codable, Sendable, Equatable {
    /// Position in the session, from 0.
    public var seq: Int
    /// `system`, `user`, `assistant`, `tool_use` or `tool_result`.
    public var role: String
    public var content: String
    public var toolUseId: String?
    public var toolName: String?
    public var toolArgumentsJSON: String?
    public var toolIsError: Bool?
    public var createdAt: Date

    public init(seq: Int, message: AIChatMessage, createdAt: Date = Date()) {
        self.seq = seq
        self.role = message.role.rawValue
        self.content = message.content
        self.toolUseId = message.toolUseId
        self.toolName = message.toolName
        self.toolArgumentsJSON = message.toolArgumentsJSON.map { String(bytes: $0, encoding: .utf8) ?? "" }
        self.toolIsError = message.toolIsError
        self.createdAt = createdAt
    }

    /// The chat message, or nil for a role this build does not know.
    public var chatMessage: AIChatMessage? {
        guard let role = AIChatMessage.Role(rawValue: role) else { return nil }
        return AIChatMessage(
            role: role,
            content: content,
            toolUseId: toolUseId,
            toolName: toolName,
            toolArgumentsJSON: toolArgumentsJSON.map { Data($0.utf8) },
            toolIsError: toolIsError)
    }
}
