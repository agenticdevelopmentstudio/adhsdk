// Core/Chat/ChatSessionBackend.swift
import Foundation
import AgenticDeveloperHubSDK

/// Runs a `ChatSession` behind ADT's `Backend` contract, so the AI-plugin
/// session drives the toolkit's chat window (`ChatWindowController` /
/// `InlineChatView`) instead of a hand-rolled view.
///
/// **Placement.** Moved here from Bitbag (adh-daemon, `Bitbag/Sources/`), where it
/// started life internal. It sits beside the `ChatSession` protocol it bridges:
/// this framework already links and imports AgenticDeveloperHubSDK, so it is the
/// lowest tier that can see both halves, and the web side keeps its twin,
/// `ChatBackendAdapter`, next to `Backend` for the same reason.
///
/// The two contracts describe the same conversation from opposite ends. A
/// `ChatSession` is a *transcript producer*: it says "a response started, here
/// are chunks, it finished". A `Backend` is a *bus*: it says "this participant's
/// draft is now exactly this text" and, at the end, hands over one immutable
/// `Message`. Folding one into the other is three small pieces of bookkeeping
/// that every host would otherwise get wrong the same way:
///
/// 1. **Deltas accumulate.** `ChatEvent.responseDelta` carries the newest chunk;
///    `InboundEvent.draftUpdated` carries the WHOLE draft and REPLACES what came
///    before. Forwarding chunks verbatim yields a transcript where every reply
///    keeps only its last token, with no error to catch it.
/// 2. **The local echo is not ours to emit.** `ObservableChatViewModel.submitMessage`
///    already appends the user's message optimistically, so relaying
///    `ChatEvent.userMessage` as a `Message` would print everything the user
///    types twice. It resolves the pending `localID` instead.
/// 3. **A dropped send is reported, not swallowed.** `LocalChatSession.send` is
///    a silent no-op while a turn is in flight. The composer is not disabled and
///    the error path in `InlineChatView.sendTapped` is a seam that does nothing,
///    so a message typed mid-turn would vanish with no trace. Sends made while
///    responding are queued and forwarded when the session reports `.ready`.
///
/// An `actor`, following the toolkit's other `Backend` conformers
/// (`PersonaChatCoordinator`, `ScriptedBackend`): `Backend` is `Sendable` and
/// not `@MainActor`, and the actor is what actually holds that isolation rather
/// than asserting it.
public actor ChatSessionBackend: Backend {

    /// Failures this bridge reports for calls the `ChatSession` contract has no
    /// channel for.
    public enum UnsupportedOperation: LocalizedError {
        case widgets

        public var errorDescription: String? {
            switch self {
            case .widgets:
                return "This chat has no interactive widgets to respond to."
            }
        }
    }

    public nonisolated let inboundEvents: AsyncStream<InboundEvent>

    private nonisolated let events: AsyncStream<InboundEvent>.Continuation
    private nonisolated let session: any ChatSession

    /// Who the replies are from, and who the local echoes are from. The bridge
    /// needs both: a `ChatEvent` says only `.user` or `.assistant`, while every
    /// `InboundEvent` names a participant, and the view model decides which side
    /// of the transcript a bubble lands on by comparing against its own
    /// `localParticipantID`.
    private nonisolated let participantID: String
    private nonisolated let localParticipantID: String

    /// The assistant text so far for the open response — the accumulation that
    /// `draftUpdated` needs and `responseDelta` does not carry.
    private var draft = ""

    /// `localID`s handed to the view model and not yet matched to the session's
    /// own echo, oldest first. A queue rather than a single value because a
    /// second send can arrive while the first turn is still running.
    private var unacknowledged: [String] = []

    /// The `localID` of the text last handed to `session.send`, kept past its
    /// echo so a turn that fails marks the message that caused it —
    /// `messageFailed` is the only failure channel `InlineChatView` actually
    /// draws. The session echoes a message before its turn runs, so by the
    /// time a turn fails the oldest unacknowledged id is a queued message the
    /// session has not even seen. Cleared by `.ready`, which ends the turn, or
    /// by `abandonInFlight` when the session never will.
    private var inFlightLocalID: String?

    /// Set when a text is handed to `session.send` and cleared by the first
    /// sign its turn began (`userMessage`, `.responding`, `responseStarted`,
    /// `turnFailed`). While it is set, a `.ready` belongs to an earlier moment
    /// and is ignored. A terminal state or an interrupt clears it too, since
    /// a turn the session never began would otherwise hold it set for good.
    private var awaitingTurnStart = false

    private var isResponding = false

    /// Sends held while a turn is in flight, oldest first. Each keeps its
    /// `localID` so an interrupt can fail exactly the messages it threw away
    /// and take them out of `unacknowledged`; otherwise the next echo would
    /// resolve a message that was never sent.
    private var queuedSends: [(text: String, localID: String)] = []

    /// What the failure line under a queued message says when an interrupt
    /// throws it away before it reached the session.
    static let interruptedReason = "Not sent: the reply was stopped first."

    /// What the failure line under the message in flight says when the
    /// session closes before answering it.
    static let closedReason = "Not answered: the chat was closed."

    /// What the failure line says under a message that never reached the
    /// session because the chat had closed, whether it was queued when the
    /// session closed or sent afterwards.
    static let closedSendReason = "Not sent: the chat was closed."

    /// The failure line for a message that never reached the session because
    /// the session had failed.
    static func failedSendReason(_ error: ChatError) -> String {
        "Not sent: \(error.message)"
    }

    /// Set by a `closed` or `failed` state to the reason a send is refused, and
    /// cleared by the next `.ready`: a host can reopen a session after either,
    /// and the bridge follows it. While set, a send is failed instead of being
    /// queued behind a turn that will never end or forwarded to a session that
    /// cannot answer.
    private var terminalReason: String?

    /// Tool invocation ids by command name, oldest first: `ChatEvent.toolCall`
    /// reports a name and a phase with nothing to correlate them, so the oldest
    /// open call of that name is the one a `.completed` closes — the same
    /// correlation `PersonaChatCoordinator` makes for adh's wire format.
    private var openInvocations: [String: [String]] = [:]

    public init(session: any ChatSession, participantID: String, localParticipantID: String) {
        self.session = session
        self.participantID = participantID
        self.localParticipantID = localParticipantID
        // Unbounded: dropping an event here would drop a token out of the middle
        // of a reply, and `draftUpdated` has no way to recover it.
        let (stream, continuation) = AsyncStream.makeStream(
            of: InboundEvent.self, bufferingPolicy: .unbounded)
        self.inboundEvents = stream
        self.events = continuation
        // Subscribed here, before `init` returns, not inside the task:
        // `LocalChatSession` drops events emitted with no subscriber, so a send
        // made straight after construction would otherwise race the pump and
        // could lose its echo and its first deltas.
        let sessionEvents = session.events()
        Task { await self.pumpEvents(sessionEvents) }
    }

    // MARK: Backend

    public func send(text: String, attachments: [any Attachment]) async throws -> String {
        // Attachments are dropped rather than refused: `ChatSession.send` takes
        // text only, and failing the send would lose the words as well as the
        // files. A session that grows an attachment channel is what fixes this.
        let localID = UUID().uuidString
        if let reason = terminalReason {
            // Yielded after `send` returns, not inside it: the view model
            // appends its optimistic echo only once `send` returns, and a
            // failure for a message it does not have yet is dropped. The task
            // runs on this actor, so the failure keeps its place among the
            // bridge's other events.
            Task { self.events.yield(.messageFailed(localID: localID, reason: reason)) }
            return localID
        }
        unacknowledged.append(localID)
        if isResponding {
            queuedSends.append((text: text, localID: localID))
        } else {
            forward(text, localID: localID)
        }
        return localID
    }

    /// A no-op: `ChatSession` has no typing channel, and nobody is watching for
    /// one — this is a local session, not a room with other people in it. It
    /// throws nothing because the composer calls it on the way in and out of
    /// every message, and an error there would be a failure the user caused by
    /// typing.
    public func setLocalTyping(_ isTyping: Bool) async throws {}

    /// Always throws: a widget response can only exist if something presented a
    /// widget, and nothing on this side of the bridge can. Saying so is better
    /// than accepting the response and discarding it.
    public func submitWidgetResponse(_ response: any WidgetResponse) async throws {
        throw UnsupportedOperation.widgets
    }

    // MARK: Session control

    /// Stops the in-flight response. The queue goes with it: the point of an
    /// interrupt is that what was about to happen no longer happens. Each
    /// dropped message is marked failed, so it does not sit at "sending"
    /// forever, and leaves `unacknowledged`, so the next echo resolves the
    /// message that was actually sent.
    ///
    /// A send whose turn never showed any sign of starting is abandoned too:
    /// the session will never end a turn it never began, so without this the
    /// bridge would wait for a `.ready` that cannot come and queue every later
    /// send behind it. A turn that has started is left to the session.
    public func interrupt() {
        if awaitingTurnStart {
            abandonInFlight(reason: Self.interruptedReason)
        }
        failQueued(reason: Self.interruptedReason)
        session.interrupt()
    }

    public func clear() {
        session.clear()
    }

    public func close() {
        session.close()
    }

    // MARK: Folding ChatEvent into InboundEvent

    private func pumpEvents(_ sessionEvents: AsyncStream<ChatEvent>) async {
        for await event in sessionEvents {
            apply(event)
        }
        // The session's stream ends only after `close()`, so this is the end of
        // the conversation, not a gap in it.
        events.finish()
    }

    private func apply(_ event: ChatEvent) {
        switch event {
        case .userMessage, .responseStarted, .turnFailed, .stateChanged(.responding):
            awaitingTurnStart = false
        default:
            break
        }
        switch event {
        case .stateChanged(let state):
            applyState(state)

        case .transcriptLoaded(let messages):
            for message in messages {
                events.yield(.messageReceived(BridgedMessage(
                    id: message.id,
                    localID: message.id,
                    senderID: message.role == .user ? localParticipantID : participantID,
                    text: message.text,
                    timestamp: message.timestamp,
                    attachments: [],
                    deliveryStatus: .delivered)))
            }

        case .userMessage(let message):
            // Not relayed as a `Message` — the view model already appended its
            // optimistic echo. This resolves that echo instead.
            guard !unacknowledged.isEmpty else { break }
            let localID = unacknowledged.removeFirst()
            events.yield(.messageAccepted(
                localID: localID, serverID: message.id, at: message.timestamp))
            events.yield(.messageDelivered(messageID: message.id, at: message.timestamp))

        case .responseStarted:
            draft = ""
            events.yield(.statusChanged(
                participantID: participantID, status: ChatStatus(kind: .respond)))

        case .responseDelta(_, let text):
            draft += text
            events.yield(.draftUpdated(
                participantID: participantID, text: draft, attachments: []))

        case .toolCall(_, let name, let phase):
            applyToolCall(name: name, phase: phase)

        case .responseFinished(let messageID, _):
            finishResponse(messageID: messageID)

        case .turnFailed(let error):
            failTurn(error)

        case .thinkingDelta, .thinkingFinished, .rowUpserted, .usage, .sessionStatus:
            // The bridged chat contract has no row for reasoning, tool
            // activity, approvals or usage; nothing to relay.
            break
        }
    }

    private func applyState(_ state: ChatSessionState) {
        switch state {
        case .connecting:
            events.yield(.statusChanged(
                participantID: participantID, status: ChatStatus(kind: .think)))

        case .responding:
            isResponding = true
            events.yield(.statusChanged(
                participantID: participantID, status: ChatStatus(kind: .think)))

        case .ready:
            // A `.ready` from before the turn just sent began — the one a
            // session yields on subscription, folded late — would mark the
            // session idle mid-turn, and the next send would reach a session
            // that drops it.
            guard !awaitingTurnStart else { return }
            terminalReason = nil
            isResponding = false
            inFlightLocalID = nil
            events.yield(.statusChanged(participantID: participantID, status: nil))
            drainQueue()

        case .closed:
            events.yield(.statusChanged(participantID: participantID, status: nil))
            abandonInFlight(reason: Self.closedReason)
            terminalReason = Self.closedSendReason
            failQueued(reason: Self.closedSendReason)

        case .failed(let error):
            events.yield(.statusChanged(participantID: participantID, status: nil))
            abandonInFlight(reason: error.message)
            terminalReason = Self.failedSendReason(error)
            failQueued(reason: Self.failedSendReason(error))
            events.yield(.transportError(message: error.message))
        }
    }

    /// Ends the turn in flight without the session's say-so, for the cases
    /// where the session will never end it: a terminal state, or an interrupt
    /// of a turn that never started. Clears the bookkeeping a `.ready` would
    /// have cleared, so neither a later `.ready` nor a later send is held up,
    /// and marks the message, which would otherwise sit at "sending" forever.
    /// Throws away every queued send, oldest first, marking each failed and
    /// taking it out of `unacknowledged`, so it neither sits at "sending"
    /// forever nor gets resolved by an echo meant for a message that was sent.
    private func failQueued(reason: String) {
        let dropped = queuedSends.map(\.localID)
        queuedSends.removeAll()
        unacknowledged.removeAll { dropped.contains($0) }
        for localID in dropped {
            events.yield(.messageFailed(localID: localID, reason: reason))
        }
    }

    private func abandonInFlight(reason: String) {
        isResponding = false
        awaitingTurnStart = false
        guard let localID = inFlightLocalID else { return }
        inFlightLocalID = nil
        unacknowledged.removeAll { $0 == localID }
        events.yield(.messageFailed(localID: localID, reason: reason))
    }

    private func applyToolCall(name: String, phase: ToolPhase) {
        switch phase {
        case .started:
            let id = UUID().uuidString
            openInvocations[name, default: []].append(id)
            events.yield(.commandInvoked(
                participantID: participantID,
                invocation: BridgedCommandInvocation(
                    id: id,
                    commandName: name,
                    invokerID: participantID,
                    // `.other` — the tool is the persona's to call, never the
                    // local user's.
                    invokerKind: .other,
                    argumentsJSON: "{}",
                    requestedAt: Date())))

        case .completed:
            guard var open = openInvocations[name], !open.isEmpty else { break }
            let id = open.removeFirst()
            if open.isEmpty {
                openInvocations.removeValue(forKey: name)
            } else {
                openInvocations[name] = open
            }
            events.yield(.commandCompleted(
                participantID: participantID,
                result: BridgedCommandResult(
                    invocationID: id,
                    ok: true,
                    resultJSON: nil,
                    errorMessage: nil,
                    completedAt: Date())))
        }
    }

    /// Commits the accumulated draft as the immutable message, in the order the
    /// contract requires: the `Message` first, then the draft cleared. Clearing
    /// first would blank the reply on screen for the moment between the two.
    private func finishResponse(messageID: String) {
        let text = draft
        draft = ""
        guard !text.isEmpty else {
            events.yield(.draftCleared(participantID: participantID))
            return
        }
        events.yield(.messageReceived(BridgedMessage(
            id: messageID,
            localID: messageID,
            senderID: participantID,
            text: text,
            timestamp: Date(),
            attachments: [],
            deliveryStatus: .delivered)))
        events.yield(.draftCleared(participantID: participantID))
    }

    /// A failed turn is reported on the one channel the chat view draws — the
    /// failure line under the message that caused it — as well as on
    /// `transportError`, which a host can observe and this view currently does
    /// not. Reporting it only as a transport error would leave the user looking
    /// at a chat that stopped answering with nothing to say why.
    private func failTurn(_ error: ChatError) {
        draft = ""
        events.yield(.draftCleared(participantID: participantID))
        // The send whose turn failed, never a queued one: a queued message has
        // not reached the session and is released by the next `.ready`.
        if let localID = inFlightLocalID {
            inFlightLocalID = nil
            unacknowledged.removeAll { $0 == localID }
            events.yield(.messageFailed(localID: localID, reason: error.message))
        }
        events.yield(.transportError(message: error.message))
    }

    private func drainQueue() {
        guard !queuedSends.isEmpty else { return }
        let next = queuedSends.removeFirst()
        forward(next.text, localID: next.localID)
    }

    /// Hands one message to the session and remembers it as the turn in flight.
    private func forward(_ text: String, localID: String) {
        isResponding = true
        inFlightLocalID = localID
        awaitingTurnStart = true
        session.send(text)
    }
}

/// The `Message` a folded reply arrives as. Every `Backend` declares its own —
/// ADT ships the protocol and no concrete conformer, deliberately, so a backend
/// carrying extra fields is not forced through a lowest common denominator.
private struct BridgedMessage: Message {
    let id: String?
    let localID: String
    let senderID: String
    let text: String
    let timestamp: Date?
    let attachments: [any Attachment]
    let deliveryStatus: MessageDeliveryStatus
}

private struct BridgedCommandInvocation: CommandInvocation {
    let id: String
    let commandName: String
    let invokerID: String
    let invokerKind: CommandInvoker
    let argumentsJSON: String
    let requestedAt: Date
}

private struct BridgedCommandResult: CommandResult {
    let invocationID: String
    // swiftlint:disable:next identifier_name
    let ok: Bool
    let resultJSON: String?
    let errorMessage: String?
    let completedAt: Date
}
