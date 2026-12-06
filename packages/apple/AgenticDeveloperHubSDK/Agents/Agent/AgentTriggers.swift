import Foundation

/// Something new arriving at the host that an agent may act on. The host knows
/// nothing about what it is: `kind` names it and `payloadJSON` carries it.
public struct TriggerInput: Codable, Sendable, Equatable {
    public var kind: String
    public var title: String
    public var payloadJSON: String

    public init(kind: String, title: String, payloadJSON: String) {
        self.kind = kind
        self.title = title
        self.payloadJSON = payloadJSON
    }
}

/// What a `before` run decided within its deadline: the run's session, how
/// its turn stopped, and the assistant text it produced (every text delta of
/// the turn joined in order; empty when there was none).
public struct TriggerDecision: Sendable, Equatable {
    public var sessionId: UUID
    public var stopReason: String?
    public var text: String

    public init(sessionId: UUID, stopReason: String?, text: String) {
        self.sessionId = sessionId
        self.stopReason = stopReason
        self.text = text
    }
}

/// How `AgentHost.trigger` ended.
public enum TriggerOutcome: Sendable, Equatable {
    /// The agent was not run: unknown, disabled or set to `off`. Says why.
    case skipped(String)
    /// An `after` run started in this session and was not waited for.
    case started(UUID)
    /// A `before` run finished within its deadline.
    case decided(TriggerDecision)
    /// A `before` run reached its deadline; its turn in this session was interrupted.
    case timedOut(UUID)
    /// The run could not start, or its turn failed within the deadline; the message.
    case failed(String)
}
