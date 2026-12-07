// Core/Chat/ChatEvent.swift
import Foundation

public enum ToolPhase: Sendable, Equatable { case started, completed }

/// Everything a `ChatSession` tells the UI. Non-throwing by design: a failed
/// turn is `turnFailed`, not stream termination, so the session survives it.
public enum ChatEvent: Sendable, Equatable {
    case stateChanged(ChatSessionState)
    case transcriptLoaded([ChatMessage])
    case userMessage(ChatMessage)
    case responseStarted(messageID: ChatMessage.ID)
    case responseDelta(messageID: ChatMessage.ID, text: String)
    case toolCall(messageID: ChatMessage.ID, name: String, phase: ToolPhase)
    case responseFinished(messageID: ChatMessage.ID, stopReason: String?)
    case turnFailed(ChatError)
    /// A chunk of reasoning for the thinking row with this id, created when
    /// it does not exist yet.
    case thinkingDelta(messageID: ChatMessage.ID, text: String)
    /// The reasoning for this thinking row ended after this many seconds.
    case thinkingFinished(messageID: ChatMessage.ID, durationSeconds: Double)
    /// A whole row: replaces the message with its id in place, or appends it.
    case rowUpserted(ChatMessage)
    /// The session's token usage so far. Published beside the transcript,
    /// never folded into it.
    case usage(ChatUsage)
    /// The status line's inputs. Published beside the transcript, never
    /// folded into it.
    case sessionStatus(ChatSessionStatus)
}
