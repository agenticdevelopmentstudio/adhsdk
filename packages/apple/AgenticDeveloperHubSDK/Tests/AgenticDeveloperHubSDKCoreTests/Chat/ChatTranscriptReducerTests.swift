// Tests/AgenticDeveloperHubSDKCoreTests/Chat/ChatTranscriptReducerTests.swift
import Testing
import Foundation
@testable import AgenticDeveloperHubSDKCore

@Suite("ChatTranscriptReducer")
struct ChatTranscriptReducerTests {

    private func fold(_ events: [ChatEvent]) -> (messages: [ChatMessage], state: ChatSessionState) {
        var messages: [ChatMessage] = []
        var state: ChatSessionState = .connecting
        for event in events { ChatTranscriptReducer.apply(event, to: &messages, state: &state) }
        return (messages, state)
    }

    @Test("deltas grow the bubble named by responseStarted")
    func deltasGrowNamedBubble() {
        let (messages, _) = fold([
            .userMessage(ChatMessage(role: .user, text: "hi")),
            .responseStarted(messageID: "a"),
            .responseDelta(messageID: "a", text: "Hel"),
            .responseDelta(messageID: "a", text: "lo"),
            .responseFinished(messageID: "a", stopReason: nil)
        ])
        #expect(messages.count == 2)
        #expect(messages[1].id == "a")
        #expect(messages[1].text == "Hello")
        #expect(messages[1].isStreaming == false)
        #expect(messages[1].role == .assistant)
    }

    @Test("delta for an unknown id is ignored, not crashing")
    func unknownIdIgnored() {
        let (messages, _) = fold([.responseDelta(messageID: "ghost", text: "x")])
        #expect(messages.isEmpty)
    }

    @Test("turnFailed appends an error message and leaves transcript intact")
    func turnFailedAppendsError() {
        let (messages, _) = fold([
            .userMessage(ChatMessage(role: .user, text: "hi")),
            .turnFailed(ChatError(message: "boom", isRetryable: true))
        ])
        #expect(messages.count == 2)
        #expect(messages[1].role == .error)
        #expect(messages[1].text == "boom")
    }

    @Test("transcriptLoaded replaces the whole transcript")
    func transcriptLoadedReplaces() {
        let (messages, _) = fold([
            .userMessage(ChatMessage(role: .user, text: "stale")),
            .transcriptLoaded([ChatMessage(role: .assistant, text: "restored")])
        ])
        #expect(messages.count == 1)
        #expect(messages[0].text == "restored")
    }

    @Test("stateChanged updates state")
    func stateChangedUpdates() {
        let (_, state) = fold([.stateChanged(.ready)])
        #expect(state == .ready)
    }

    // MARK: - Transcript shapes (chat-stream-types 1.2.0)

    private func fold(_ events: [ChatEvent], onto start: [ChatMessage]) -> [ChatMessage] {
        var messages = start
        var state: ChatSessionState = .ready
        for event in events { ChatTranscriptReducer.apply(event, to: &messages, state: &state) }
        return messages
    }

    @Test("chat-tool-types-018: the five new transcript events exist")
    func newEventCasesExist() {
        let events: [ChatEvent] = [
            .thinkingDelta(messageID: "t", text: "a"),
            .thinkingFinished(messageID: "t", durationSeconds: 1),
            .rowUpserted(ChatMessage(role: .activity, text: "")),
            .usage(ChatUsage()),
            .sessionStatus(ChatSessionStatus())
        ]
        #expect(events.count == 5)
        #expect(Set(events.map { "\($0)".prefix(while: { $0 != "(" }) }).count == 5)
    }

    @Test("chat-tool-types-019: a thinking delta for an unknown id creates a thinking row")
    func thinkingDeltaCreatesRow() {
        let (messages, _) = fold([.thinkingDelta(messageID: "t", text: "ab")])
        #expect(messages.count == 1)
        #expect(messages[0].id == "t")
        #expect(messages[0].role == .thinking)
        #expect(messages[0].text == "ab")
        #expect(messages[0].detail == .thinking(durationSeconds: nil))
        #expect(messages[0].isStreaming)
    }

    @Test("chat-tool-types-020: thinking deltas grow the same row")
    func thinkingDeltasAppend() {
        let (messages, _) = fold([
            .thinkingDelta(messageID: "t", text: "ab"),
            .thinkingDelta(messageID: "t", text: "c")
        ])
        #expect(messages.count == 1)
        #expect(messages[0].text == "abc")
    }

    @Test("chat-tool-types-021: thinking finished sets the duration")
    func thinkingFinishedSetsDuration() {
        let (messages, _) = fold([
            .thinkingDelta(messageID: "t", text: "ab"),
            .thinkingFinished(messageID: "t", durationSeconds: 3.0)
        ])
        #expect(messages[0].detail == .thinking(durationSeconds: 3.0))
        #expect(messages[0].isStreaming == false)
    }

    @Test("chat-tool-types-022: thinking finished for an unknown id changes nothing")
    func thinkingFinishedUnknownIgnored() {
        let start = [ChatMessage(id: "u", role: .user, text: "hi")]
        let messages = fold([.thinkingFinished(messageID: "ghost", durationSeconds: 3.0)], onto: start)
        #expect(messages == start)
    }

    @Test("chat-tool-types-023: a row upserted for a new id is appended")
    func rowUpsertedAppends() {
        let start = [ChatMessage(id: "u", role: .user, text: "hi")]
        let row = ChatMessage(id: "r", role: .activity, text: "snoozed")
        let messages = fold([.rowUpserted(row)], onto: start)
        #expect(messages.map(\.id) == ["u", "r"])
        #expect(messages[1] == row)
    }

    @Test("chat-tool-types-024: a row upserted for an existing id is replaced in place")
    func rowUpsertedReplacesInPlace() {
        let start = [
            ChatMessage(id: "a", role: .user, text: "1"),
            ChatMessage(id: "b", role: .activity, text: "2"),
            ChatMessage(id: "c", role: .assistant, text: "3")
        ]
        let activity = ChatActivityRow(callId: "call", tool: "snooze", summary: "1 notice", state: .done)
        let replacement = ChatMessage(id: "b", role: .activity, text: "2'", detail: .activity(activity))
        let messages = fold([.rowUpserted(replacement)], onto: start)
        #expect(messages.map(\.id) == ["a", "b", "c"])
        #expect(messages[1] == replacement)
    }

    @Test("chat-tool-types-025: usage and session status leave the messages alone")
    func usageAndStatusDoNotChangeMessages() {
        let start = [ChatMessage(id: "u", role: .user, text: "hi")]
        let usage = ChatUsage(inputTokens: 10, outputTokens: 2)
        let messages = fold([
            .usage(usage),
            .sessionStatus(ChatSessionStatus(changes: 1, isWorking: true, usage: usage))
        ], onto: start)
        #expect(messages == start)
    }

    @Test("chat-tool-types-026: the old initializer leaves the detail absent; the new roles exist")
    func oldInitializerHasNoDetail() {
        let message = ChatMessage(role: .assistant, text: "hi")
        #expect(message.detail == nil)
        let roles: [ChatMessage.Role] = [.thinking, .activity, .approval]
        #expect(roles.map(\.scriptingLabel) == ["thinking", "activity", "approval"])
    }

    @Test("chat-tool-types-027: the row detail has thinking, activity, approval and retry")
    func rowDetailCases() {
        let activity = ChatActivityRow(callId: "c", tool: "t", summary: "s", state: .running)
        let approval = ChatApprovalRow(requestId: UUID(), tool: "t", summary: "s", expiresAt: Date())
        let details: [ChatRowDetail] = [
            .thinking(durationSeconds: nil), .activity(activity), .approval(approval), .retry(text: "again")
        ]
        for (index, detail) in details.enumerated() {
            #expect(details.filter { $0 == detail }.count == 1, "detail \(index) is distinct")
        }
    }

    @Test("chat-tool-types-028: an activity row builds in each of its five states")
    func activityStates() {
        let entry = UUID()
        let states: [ChatActivityRow.State] = [.running, .done, .undoable, .undone, .failed("refused")]
        let rows = states.map {
            ChatActivityRow(callId: "c", tool: "snooze", summary: "s", reason: "r", entryId: entry, state: $0)
        }
        #expect(rows.count == 5)
        #expect(rows[4].state == .failed("refused"))
        #expect(rows[1] != rows[2])
        #expect(rows[0].entryId == entry)
    }

    @Test("chat-tool-types-029: an approval row builds in each of its four states")
    func approvalStates() {
        let request = UUID()
        let expiry = Date(timeIntervalSince1970: 1_000)
        let states: [ChatApprovalRow.State] = [
            .pending, .approved(by: ChatApprovalRow.localApprover), .denied(by: "cli"), .expired
        ]
        let rows = states.map {
            ChatApprovalRow(requestId: request, tool: "archive", summary: "s", expiresAt: expiry, state: $0)
        }
        #expect(rows.count == 4)
        #expect(rows[1].state == .approved(by: "user"))
        #expect(rows[2].state == .denied(by: "cli"))
        var later = rows[0]
        later.expiresAt = expiry.addingTimeInterval(1)
        #expect(later != rows[0])
    }

    @Test("chat-tool-types-030: a usage count defaults to zero and sums")
    func usageDefaultsAndSums() {
        let usage = ChatUsage()
        #expect(usage.inputTokens == 0)
        #expect(usage.outputTokens == 0)
        var total = ChatUsage(inputTokens: 3, outputTokens: 4)
        total += ChatUsage(inputTokens: 1, outputTokens: 2)
        #expect(total == ChatUsage(inputTokens: 4, outputTokens: 6))
        #expect(total.totalTokens == 10)
        #expect(ChatUsage(inputTokens: -5, outputTokens: -1) == .zero)
    }

    @Test("chat-tool-types-031: a session status keeps its counts with no start date")
    func sessionStatusFields() {
        let status = ChatSessionStatus(changes: 3, waitingForApproval: 1, isWorking: true,
                                       usage: ChatUsage(inputTokens: 5))
        #expect(status.startedAt == nil)
        #expect(status.changes == 3)
        #expect(status.waitingForApproval == 1)
        #expect(status.isWorking)
        #expect(status.usage.inputTokens == 5)
    }

    @Test("chat-tool-types-032: shapes built from equal fields are equal")
    func equalFieldsAreEqual() {
        let request = UUID()
        let expiry = Date(timeIntervalSince1970: 2_000)
        let start = Date(timeIntervalSince1970: 10)
        #expect(ChatApprovalRow(requestId: request, tool: "t", summary: "s", expiresAt: expiry)
                == ChatApprovalRow(requestId: request, tool: "t", summary: "s", expiresAt: expiry))
        #expect(ChatActivityRow(callId: "c", tool: "t", summary: "s", state: .undoable)
                == ChatActivityRow(callId: "c", tool: "t", summary: "s", state: .undoable))
        #expect(ChatSessionStatus(startedAt: start, changes: 1) == ChatSessionStatus(startedAt: start, changes: 1))
        #expect(ChatEvent.usage(ChatUsage(outputTokens: 1)) == ChatEvent.usage(ChatUsage(outputTokens: 1)))
        #expect(ChatRowDetail.retry(text: "x") == ChatRowDetail.retry(text: "x"))
    }

    // chat-tool-types-033
    @Test("turnFailed adds no row when the session already posted that error row")
    func turnFailedAfterOwnErrorRowAddsNothing() {
        var messages: [ChatMessage] = []
        var state = ChatSessionState.responding
        let row = ChatMessage(id: "e1", role: .error, text: "boom", detail: .retry(text: "hi"))
        ChatTranscriptReducer.apply(.rowUpserted(row), to: &messages, state: &state)
        ChatTranscriptReducer.apply(.turnFailed(ChatError(message: "boom", isRetryable: true)),
                                    to: &messages, state: &state)
        #expect(messages == [row])
        ChatTranscriptReducer.apply(.turnFailed(ChatError(message: "other", isRetryable: false)),
                                    to: &messages, state: &state)
        #expect(messages.count == 2)
    }
}
