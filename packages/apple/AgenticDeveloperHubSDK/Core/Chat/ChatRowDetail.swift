// Core/Chat/ChatRowDetail.swift
import Foundation

/// What a transcript row needs beyond its role and text: the duration of a
/// thinking row, the tool call behind an activity row, the request behind an
/// approval card, or the turn an error row offers to resend.
///
/// Recipe: `cookbook/ai/chat/chat-stream-types.md` (transcript shapes).
public enum ChatRowDetail: Sendable, Equatable {
    /// A thinking row. The duration is nil while the reasoning still streams.
    case thinking(durationSeconds: Double?)
    /// One change an agent's tool made, or is making.
    case activity(ChatActivityRow)
    /// A tool call waiting on, or resolved by, an approval.
    case approval(ChatApprovalRow)
    /// On an `.error` row: the text of the turn to resend.
    case retry(text: String)
}

/// One tool call shown inline in the transcript.
public struct ChatActivityRow: Sendable, Equatable {
    public enum State: Sendable, Equatable {
        case running
        case done
        /// Done, and the activity log holds an inverse for it.
        case undoable
        case undone
        /// The call was refused or failed; the message says why.
        case failed(String)
    }

    public var callId: String
    public var tool: String
    public var summary: String
    public var reason: String?
    /// The activity-log entry the call wrote, once known.
    public var entryId: UUID?
    public var state: State

    public init(
        callId: String,
        tool: String,
        summary: String,
        reason: String? = nil,
        entryId: UUID? = nil,
        state: State
    ) {
        self.callId = callId
        self.tool = tool
        self.summary = summary
        self.reason = reason
        self.entryId = entryId
        self.state = state
    }
}

/// A tool call held for approval, shown as a card in the transcript.
public struct ChatApprovalRow: Sendable, Equatable {
    public enum State: Sendable, Equatable {
        case pending
        // `by` is the design's label: `.approved(by: "user")` reads as the
        // sentence it stands for.
        // swiftlint:disable identifier_name

        /// Approved by the named caller; ``ChatApprovalRow/localApprover``
        /// is the person at the chat window.
        case approved(by: String)
        case denied(by: String)
        // swiftlint:enable identifier_name
        case expired
    }

    /// The approver name that denotes the person at the chat window.
    public static let localApprover = "user"

    public var requestId: UUID
    public var tool: String
    public var summary: String
    public var reason: String?
    public var expiresAt: Date
    public var state: State

    public init(
        requestId: UUID,
        tool: String,
        summary: String,
        reason: String? = nil,
        expiresAt: Date,
        state: State = .pending
    ) {
        self.requestId = requestId
        self.tool = tool
        self.summary = summary
        self.reason = reason
        self.expiresAt = expiresAt
        self.state = state
    }
}

/// Token counts for a session so far. Counts are never negative.
public struct ChatUsage: Sendable, Equatable {
    public var inputTokens: Int
    public var outputTokens: Int

    public init(inputTokens: Int = 0, outputTokens: Int = 0) {
        self.inputTokens = max(0, inputTokens)
        self.outputTokens = max(0, outputTokens)
    }

    public static let zero = ChatUsage()

    public var totalTokens: Int { inputTokens + outputTokens }

    public static func + (lhs: ChatUsage, rhs: ChatUsage) -> ChatUsage {
        ChatUsage(
            inputTokens: lhs.inputTokens + rhs.inputTokens,
            outputTokens: lhs.outputTokens + rhs.outputTokens
        )
    }

    public static func += (lhs: inout ChatUsage, rhs: ChatUsage) {
        lhs = lhs + rhs
    }
}

/// The inputs of a chat window's status line.
public struct ChatSessionStatus: Sendable, Equatable {
    /// When the session started; nil when unknown.
    public var startedAt: Date?
    /// How many changes the agent made in this session.
    public var changes: Int
    /// How many approvals are waiting.
    public var waitingForApproval: Int
    /// Whether the agent is working on a turn.
    public var isWorking: Bool
    public var usage: ChatUsage

    public init(
        startedAt: Date? = nil,
        changes: Int = 0,
        waitingForApproval: Int = 0,
        isWorking: Bool = false,
        usage: ChatUsage = ChatUsage()
    ) {
        self.startedAt = startedAt
        self.changes = changes
        self.waitingForApproval = waitingForApproval
        self.isWorking = isWorking
        self.usage = usage
    }
}
