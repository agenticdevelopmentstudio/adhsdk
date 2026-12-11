// Tests/AgenticDeveloperHubSDKCoreTests/Chat/ChatSessionBackendTests.swift
import Testing
import Foundation
import AgenticDeveloperHubSDK
@testable import AgenticDeveloperHubSDKCore

/// A `ChatSession` the test drives by hand: `emit` pushes an event the backend
/// will fold, and every call the backend makes is recorded. `close()` ends the
/// event stream, so a test can collect everything the backend produced by
/// reading `inboundEvents` to its end.
private final class ScriptedSession: ChatSession, @unchecked Sendable {
    private let lock = NSLock()
    private let stream: AsyncStream<ChatEvent>
    private let continuation: AsyncStream<ChatEvent>.Continuation
    private var _sent: [String] = []
    private var _interrupts = 0
    private var _clears = 0
    private var _closes = 0
    private var _emitted = 0
    private var _pulls = 0

    init() {
        (stream, continuation) = AsyncStream.makeStream(of: ChatEvent.self, bufferingPolicy: .unbounded)
    }

    var sent: [String] { lock.withLock { _sent } }
    var interrupts: Int { lock.withLock { _interrupts } }
    var clears: Int { lock.withLock { _clears } }
    var closes: Int { lock.withLock { _closes } }

    /// Whether the reader has folded every emitted event. It asks for event
    /// n + 1 only once it has applied event n, so a pull beyond the last
    /// emitted event means the fold of everything emitted is done.
    var hasFoldedEverything: Bool { lock.withLock { _pulls > _emitted } }

    func emit(_ events: ChatEvent...) {
        for event in events {
            lock.withLock { _emitted += 1 }
            continuation.yield(event)
        }
    }

    /// The buffered stream, read one pull at a time so each pull is counted.
    func events() -> AsyncStream<ChatEvent> {
        let reader = Reader(stream.makeAsyncIterator())
        return AsyncStream(unfolding: { [self] in
            lock.withLock { _pulls += 1 }
            return await reader.next()
        })
    }

    /// The one reader's iterator. Only the backend's pump pulls, one pull at
    /// a time, so the iterator is never used from two places at once.
    private final class Reader: @unchecked Sendable {
        private var iterator: AsyncStream<ChatEvent>.Iterator
        init(_ iterator: AsyncStream<ChatEvent>.Iterator) { self.iterator = iterator }
        func next() async -> ChatEvent? { await iterator.next() }
    }
    func send(_ text: String) { lock.withLock { _sent.append(text) } }
    func interrupt() { lock.withLock { _interrupts += 1 } }
    func clear() { lock.withLock { _clears += 1 } }
    func close() {
        lock.withLock { _closes += 1 }
        continuation.finish()
    }
}

/// A session that, like `LocalChatSession`, drops what it emits while nobody
/// is subscribed, and echoes a send from inside `send`.
private final class DroppingSession: ChatSession, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: AsyncStream<ChatEvent>.Continuation?

    func events() -> AsyncStream<ChatEvent> {
        AsyncStream { continuation in lock.withLock { self.continuation = continuation } }
    }
    func send(_ text: String) {
        let continuation = lock.withLock { self.continuation }
        continuation?.yield(.userMessage(ChatMessage(id: "srv-1", role: .user, text: text)))
    }
    func interrupt() {}
    func clear() {}
    func close() { lock.withLock { continuation }?.finish() }
}

/// Reads one backend's `inboundEvents` through a single iterator, so a test
/// can wait for a particular event and then read the rest.
///
/// A refused send yields its `messageFailed` from a task the backend starts
/// after `send` returns, so nothing the test awaits orders that yield before
/// the pump's `finish()`: closing the session straight away could end the
/// stream first. Reading up to the failure itself waits for exactly that yield.
private struct InboundReader {
    private var iterator: AsyncStream<InboundEvent>.Iterator

    init(_ backend: ChatSessionBackend) {
        iterator = backend.inboundEvents.makeAsyncIterator()
    }

    /// Every event up to and including the first that `match` accepts; all of
    /// them if the stream ends first.
    mutating func until(_ match: (InboundEvent) -> Bool) async -> [InboundEvent] {
        var out: [InboundEvent] = []
        while let event = await iterator.next() {
            out.append(event)
            if match(event) { break }
        }
        return out
    }

    /// Closes `session`, then reads what is left until the stream ends.
    mutating func rest(closing session: ScriptedSession) async -> [InboundEvent] {
        session.close()
        var out: [InboundEvent] = []
        while let event = await iterator.next() { out.append(event) }
        return out
    }
}

private func isFailure(of localID: String) -> (InboundEvent) -> Bool {
    { event in
        if case .messageFailed(let failed, _) = event { return failed == localID }
        return false
    }
}

private struct StubWidgetResponse: WidgetResponse {
    let widgetID = "w"
    let respondingParticipantID = "me"
    let payloadJSON = "{}"
}

@Suite("ChatSessionBackend")
struct ChatSessionBackendTests {

    private let persona = "persona"
    private let localUser = "me"

    private func makeBackend(_ session: ScriptedSession) -> ChatSessionBackend {
        ChatSessionBackend(session: session, participantID: persona, localParticipantID: localUser)
    }

    /// Everything the backend yields until the session closes.
    private func drain(_ backend: ChatSessionBackend, session: ScriptedSession) async -> [InboundEvent] {
        session.close()
        var out: [InboundEvent] = []
        for await event in backend.inboundEvents { out.append(event) }
        return out
    }

    /// One short line per event, so a test compares a whole sequence at once.
    private func summarize(_ event: InboundEvent) -> String {
        switch event {
        case .messageAccepted(let localID, let serverID, _): return "accepted \(localID)->\(serverID)"
        case .messageDelivered(let id, _): return "delivered \(id)"
        case .messageFailed(let localID, let reason): return "failed \(localID): \(reason)"
        case .messageReceived(let msg): return "message \(msg.senderID): \(msg.text)"
        case .draftUpdated(_, let text, _): return "draft \(text)"
        case .draftCleared: return "draftCleared"
        case .statusChanged(_, let status): return status == nil ? "status nil" : "status set"
        case .commandInvoked(_, let call): return "invoked \(call.commandName)"
        case .commandCompleted(_, let result): return "completed ok=\(result.ok)"
        case .transportError(let message): return "transportError \(message)"
        default: return "other"
        }
    }

    @Test("a reply accumulates deltas into whole drafts, then commits one message")
    func replyAccumulates() async throws {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        session.emit(
            .responseStarted(messageID: "a1"),
            .responseDelta(messageID: "a1", text: "Hel"),
            .responseDelta(messageID: "a1", text: "lo"),
            .responseFinished(messageID: "a1", stopReason: nil))
        let lines = await drain(backend, session: session).map(summarize)
        #expect(lines.contains("draft Hel"))
        #expect(lines.contains("draft Hello"))
        let message = try #require(lines.firstIndex(of: "message persona: Hello"))
        let cleared = try #require(lines.lastIndex(of: "draftCleared"))
        #expect(message < cleared)
    }

    @Test("send forwards the text and returns a local id; the session echo resolves it")
    func sendAndEcho() async throws {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        let localID = try await backend.send(text: "hi", attachments: [])
        #expect(session.sent == ["hi"])
        session.emit(.userMessage(ChatMessage(id: "srv-1", role: .user, text: "hi")))
        let lines = await drain(backend, session: session).map(summarize)
        #expect(lines == ["accepted \(localID)->srv-1", "delivered srv-1"])
    }

    @Test("a loaded transcript is replayed with the right sender per role")
    func transcriptLoaded() async {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        session.emit(.transcriptLoaded([
            ChatMessage(id: "1", role: .user, text: "q"),
            ChatMessage(id: "2", role: .assistant, text: "a")
        ]))
        let lines = await drain(backend, session: session).map(summarize)
        #expect(lines == ["message me: q", "message persona: a"])
    }

    @Test("tool phases surface as an invocation then its completion")
    func toolPhases() async {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        session.emit(
            .toolCall(messageID: "a", name: "search", phase: .started),
            .toolCall(messageID: "a", name: "search", phase: .completed),
            // A completion with no open call of that name is ignored.
            .toolCall(messageID: "a", name: "other", phase: .completed))
        let lines = await drain(backend, session: session).map(summarize)
        #expect(lines == ["invoked search", "completed ok=true"])
    }

    @Test("a failed turn marks the sending message and reports a transport error")
    func failedTurn() async throws {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        let localID = try await backend.send(text: "hi", attachments: [])
        session.emit(.turnFailed(ChatError(message: "boom", isRetryable: false)))
        let lines = await drain(backend, session: session).map(summarize)
        #expect(lines == ["draftCleared", "failed \(localID): boom", "transportError boom"])
    }

    @Test("a failed turn marks the in-flight send, not a message queued behind it")
    func failedTurnMarksTheInFlightSend() async throws {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        let inFlight = try await backend.send(text: "A", attachments: [])
        session.emit(.userMessage(ChatMessage(id: "srv-a", role: .user, text: "A")))
        let queued = try await backend.send(text: "B", attachments: [])
        session.emit(
            .turnFailed(ChatError(message: "boom", isRetryable: false)),
            .stateChanged(.ready))
        // Wait for `.ready` to release B before its echo, as LocalChatSession orders them.
        while session.sent.count < 2 { await Task.yield() }
        session.emit(.userMessage(ChatMessage(id: "srv-b", role: .user, text: "B")))
        let lines = await drain(backend, session: session).map(summarize)
        #expect(lines.contains("accepted \(inFlight)->srv-a"))
        #expect(lines.contains("failed \(inFlight): boom"))
        #expect(lines.contains("accepted \(queued)->srv-b"))
        #expect(!lines.contains("failed \(queued): boom"))
    }

    @Test("a fatal session failure clears status and reports a transport error")
    func sessionFailed() async {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        session.emit(.stateChanged(.failed(ChatError(message: "down", isRetryable: true))))
        let lines = await drain(backend, session: session).map(summarize)
        #expect(lines == ["status nil", "transportError down"])
    }

    @Test("sends made during a turn queue; one ready releases exactly one")
    func queuedSendsDrainOnePerReady() async throws {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        _ = try await backend.send(text: "one", attachments: [])
        _ = try await backend.send(text: "two", attachments: [])
        _ = try await backend.send(text: "three", attachments: [])
        #expect(session.sent == ["one"])
        session.emit(.stateChanged(.responding), .stateChanged(.ready))
        _ = await drain(backend, session: session)
        #expect(session.sent == ["one", "two"])
    }

    @Test("each ready releases the next queued send, in order")
    func eachReadyReleasesNext() async throws {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        _ = try await backend.send(text: "one", attachments: [])
        _ = try await backend.send(text: "two", attachments: [])
        _ = try await backend.send(text: "three", attachments: [])
        session.emit(
            .stateChanged(.responding), .stateChanged(.ready),
            .stateChanged(.responding), .stateChanged(.ready))
        _ = await drain(backend, session: session)
        #expect(session.sent == ["one", "two", "three"])
    }

    @Test("interrupt drops the queue and interrupts the session")
    func interruptDropsQueue() async throws {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        _ = try await backend.send(text: "one", attachments: [])
        _ = try await backend.send(text: "two", attachments: [])
        await backend.interrupt()
        session.emit(.stateChanged(.responding), .stateChanged(.ready))
        _ = await drain(backend, session: session)
        #expect(session.interrupts == 1)
        #expect(session.sent == ["one"])
    }

    @Test("an interrupt fails the dropped sends, and the next echo resolves the next real send")
    func interruptFailsDroppedSends() async throws {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        let first = try await backend.send(text: "A", attachments: [])
        let dropped = try await backend.send(text: "B", attachments: [])
        session.emit(.userMessage(ChatMessage(id: "srv-a", role: .user, text: "A")))
        // A's turn has started before the stop; one that had not would be abandoned too.
        await settle(session)
        await backend.interrupt()
        session.emit(.stateChanged(.ready))
        let next = try await backend.send(text: "C", attachments: [])
        session.emit(.userMessage(ChatMessage(id: "srv-c", role: .user, text: "C")))
        let lines = await drain(backend, session: session).map(summarize)
        #expect(session.sent == ["A", "C"])
        #expect(lines.contains("accepted \(first)->srv-a"))
        #expect(lines.contains("failed \(dropped): \(ChatSessionBackend.interruptedReason)"))
        #expect(lines.contains("accepted \(next)->srv-c"))
        #expect(!lines.contains { $0.hasPrefix("accepted \(dropped)") })
    }

    @Test("an interrupt abandons a send whose turn never started, so the next send goes through")
    func interruptRecoversATurnThatNeverStarted() async throws {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        // The session swallows "one": no echo, no state change, ever.
        let stuck = try await backend.send(text: "one", attachments: [])
        let queued = try await backend.send(text: "two", attachments: [])
        await backend.interrupt()
        _ = try await backend.send(text: "three", attachments: [])
        let lines = await drain(backend, session: session).map(summarize)
        #expect(session.sent == ["one", "three"])
        #expect(lines == [
            "failed \(stuck): \(ChatSessionBackend.interruptedReason)",
            "failed \(queued): \(ChatSessionBackend.interruptedReason)"
        ])
    }

    @Test("an interrupt leaves a turn that has started to the session")
    func interruptLeavesAStartedTurn() async throws {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        let sent = try await backend.send(text: "one", attachments: [])
        session.emit(.userMessage(ChatMessage(id: "srv-1", role: .user, text: "one")))
        await settle(session)
        await backend.interrupt()
        _ = try await backend.send(text: "two", attachments: [])
        let lines = await drain(backend, session: session).map(summarize)
        #expect(session.sent == ["one"])
        #expect(!lines.contains { $0.hasPrefix("failed \(sent)") })
    }

    @Test("a terminal state fails the send in flight and clears the wait for its turn")
    func terminalStateAbandonsTheInFlightSend() async throws {
        let failing = ScriptedSession()
        let failingBackend = makeBackend(failing)
        let first = try await failingBackend.send(text: "one", attachments: [])
        failing.emit(.stateChanged(.failed(ChatError(message: "down", isRetryable: true))))
        let failedLines = await drain(failingBackend, session: failing).map(summarize)
        #expect(failedLines == ["status nil", "failed \(first): down", "transportError down"])

        let closing = ScriptedSession()
        let closingBackend = makeBackend(closing)
        let second = try await closingBackend.send(text: "two", attachments: [])
        closing.emit(.stateChanged(.closed))
        let closedLines = await drain(closingBackend, session: closing).map(summarize)
        #expect(closedLines == ["status nil", "failed \(second): \(ChatSessionBackend.closedReason)"])
    }

    @Test("after a terminal state, a ready is honoured: the wait for the abandoned turn is gone")
    func readyAfterTerminalStateIsHonoured() async throws {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        _ = try await backend.send(text: "one", attachments: [])
        session.emit(.stateChanged(.failed(ChatError(message: "down", isRetryable: true))))
        session.emit(.stateChanged(.ready))
        let lines = await drain(backend, session: session).map(summarize)
        // Without the reset, the `.ready` is taken for a stale one and yields nothing.
        #expect(lines.last == "status nil")
        #expect(lines.filter { $0 == "status nil" }.count == 2)
    }

    @Test("a terminal state fails every queued send instead of dropping it")
    func terminalStateFailsQueuedSends() async throws {
        let failing = ScriptedSession()
        let failingBackend = makeBackend(failing)
        let first = try await failingBackend.send(text: "one", attachments: [])
        let queued = try await failingBackend.send(text: "two", attachments: [])
        failing.emit(.stateChanged(.failed(ChatError(message: "down", isRetryable: true))))
        let failedLines = await drain(failingBackend, session: failing).map(summarize)
        #expect(failing.sent == ["one"])
        #expect(failedLines == [
            "status nil",
            "failed \(first): down",
            "failed \(queued): Not sent: down",
            "transportError down"
        ])

        let closing = ScriptedSession()
        let closingBackend = makeBackend(closing)
        let second = try await closingBackend.send(text: "one", attachments: [])
        let queuedA = try await closingBackend.send(text: "two", attachments: [])
        let queuedB = try await closingBackend.send(text: "three", attachments: [])
        closing.emit(.stateChanged(.closed))
        let closedLines = await drain(closingBackend, session: closing).map(summarize)
        #expect(closing.sent == ["one"])
        #expect(closedLines == [
            "status nil",
            "failed \(second): \(ChatSessionBackend.closedReason)",
            "failed \(queuedA): \(ChatSessionBackend.closedSendReason)",
            "failed \(queuedB): \(ChatSessionBackend.closedSendReason)"
        ])
    }

    @Test("a send after a terminal state is refused with a failure, not dropped")
    func sendAfterTerminalStateIsRefused() async throws {
        // Each send waits for the terminal state to be folded (its lines read
        // off the stream) rather than yielding a fixed number of times, which
        // a loaded machine outran: the send arrived while the session was
        // still open and was sent.
        let failing = ScriptedSession()
        let failingBackend = makeBackend(failing)
        var failingReader = InboundReader(failingBackend)
        failing.emit(.stateChanged(.failed(ChatError(message: "down", isRetryable: true))))
        await settle(failing)
        let late = try await failingBackend.send(text: "late", attachments: [])
        let failedLines = (await failingReader.until(isFailure(of: late))
            + failingReader.rest(closing: failing)).map(summarize)
        #expect(failing.sent.isEmpty)
        #expect(failedLines == ["status nil", "transportError down", "failed \(late): Not sent: down"])

        let closing = ScriptedSession()
        let closingBackend = makeBackend(closing)
        var closingReader = InboundReader(closingBackend)
        closing.emit(.stateChanged(.closed))
        await settle(closing)
        let afterClose = try await closingBackend.send(text: "late", attachments: [])
        let closedLines = (await closingReader.until(isFailure(of: afterClose))
            + closingReader.rest(closing: closing)).map(summarize)
        #expect(closing.sent.isEmpty)
        #expect(closedLines == ["status nil", "failed \(afterClose): \(ChatSessionBackend.closedSendReason)"])
    }

    @Test("a ready after a terminal state reopens the bridge to sends")
    func readyAfterTerminalStateReopensSends() async throws {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        session.emit(
            .stateChanged(.failed(ChatError(message: "down", isRetryable: true))),
            .stateChanged(.ready))
        await settle(session)
        let again = try await backend.send(text: "again", attachments: [])
        session.emit(.userMessage(ChatMessage(id: "srv-again", role: .user, text: "again")))
        let lines = await drain(backend, session: session).map(summarize)
        #expect(session.sent == ["again"])
        #expect(lines.contains("accepted \(again)->srv-again"))
        #expect(!lines.contains { $0.hasPrefix("failed \(again)") })
    }

    @Test("a ready folded before the sent turn starts is ignored")
    func readyBeforeTurnStartIsIgnored() async throws {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        _ = try await backend.send(text: "one", attachments: [])
        // The initial `.ready` a session yields on subscription, folded late.
        session.emit(.stateChanged(.ready))
        await settle(session)
        _ = try await backend.send(text: "two", attachments: [])
        #expect(session.sent == ["one"])
        session.emit(.stateChanged(.responding), .stateChanged(.ready))
        _ = await drain(backend, session: session)
        #expect(session.sent == ["one", "two"])
    }

    @Test("the bridge is subscribed before init returns, so an immediate send keeps its echo")
    func subscribesBeforeInitReturns() async throws {
        let session = DroppingSession()
        let backend = ChatSessionBackend(
            session: session, participantID: persona, localParticipantID: localUser)
        let localID = try await backend.send(text: "hi", attachments: [])
        session.close()
        var lines: [String] = []
        for await event in backend.inboundEvents { lines.append(summarize(event)) }
        #expect(lines.contains("accepted \(localID)->srv-1"))
    }

    /// Waits until the pump has folded everything `session` emitted.
    ///
    /// A fixed number of actor round trips raced the pump: under load the
    /// pump had not yet picked up the events, and a send went out before the
    /// state it was meant to meet. The session counts the pump's pulls, so
    /// this waits for the fold itself rather than guessing how long it takes.
    /// The fold is synchronous on the backend and queues no work of its own,
    /// so once the pull count says it is done, it is done. (A refused send's
    /// failure is the one yield that comes later; `InboundReader` waits for it.)
    private func settle(_ session: ScriptedSession) async {
        let deadline = ContinuousClock.now + .seconds(10)
        while !session.hasFoldedEverything && ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(1))
        }
        #expect(session.hasFoldedEverything, "the pump never folded the emitted events")
    }

    @Test("clear reaches the session")
    func clearForwards() async {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        await backend.clear()
        #expect(session.clears == 1)
        _ = await drain(backend, session: session)
    }

    @Test("close closes the session and ends inboundEvents")
    func closeEndsStream() async {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        await backend.close()
        #expect(session.closes == 1)
        var count = 0
        for await _ in backend.inboundEvents { count += 1 }
        #expect(count == 0)
    }

    @Test("a widget response is refused, not swallowed")
    func widgetsUnsupported() async {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        await #expect(throws: ChatSessionBackend.UnsupportedOperation.self) {
            try await backend.submitWidgetResponse(StubWidgetResponse())
        }
        _ = await drain(backend, session: session)
    }

    @Test("setLocalTyping is a harmless no-op")
    func typingNoOp() async throws {
        let session = ScriptedSession()
        let backend = makeBackend(session)
        try await backend.setLocalTyping(true)
        try await backend.setLocalTyping(false)
        #expect(await drain(backend, session: session).isEmpty)
    }
}
