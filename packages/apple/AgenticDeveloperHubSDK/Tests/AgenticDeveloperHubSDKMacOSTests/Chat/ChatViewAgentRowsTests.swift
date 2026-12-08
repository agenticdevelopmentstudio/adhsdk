// Tests/AgenticDeveloperHubSDKMacOSTests/Chat/ChatViewAgentRowsTests.swift
import AppKit
import XCTest
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// Conformance for `cookbook/ai/chat/chat-window/chat-view` 1.3.0: the agent
/// rows, Retry and the empty state (vectors chat-view-056 … 060, 062,
/// 065 … 078).
@MainActor
final class ChatViewAgentRowsTests: XCTestCase {
    private var window: NSWindow?
    private var viewModel: AIChatViewModel?

    override func tearDown() async throws {
        window?.orderOut(nil)
        window = nil
        viewModel = nil
        try await super.tearDown()
    }

    // MARK: - Dispatch

    func test056ThinkingRowIsItsOwnComponent() async throws {
        let (view, _) = try await chat([thinking("t1", duration: 2)])
        XCTAssertTrue(try row("t1", in: view) is ChatThinkingRowView)
    }

    func test057ActivityRowIsItsOwnComponent() async throws {
        let (view, _) = try await chat([activity("a1", .done)])
        XCTAssertTrue(try row("a1", in: view) is ChatActivityRowView)
    }

    func test058ApprovalCardIsItsOwnComponent() async throws {
        let (view, _) = try await chat([approval("ap1")])
        XCTAssertTrue(try row("ap1", in: view) is ChatApprovalCardView)
    }

    func test059AgentRowsIgnoreTheLineLimit() async throws {
        let text = (1...10).map { "line \($0)" }.joined(separator: "\n")
        let (view, _) = try await chat([thinking("t1", text: text, duration: nil)]) { $0.bubbleLineLimit = 2 }
        let thinkingRow = try XCTUnwrap(try row("t1", in: view) as? ChatThinkingRowView)
        XCTAssertEqual(thinkingRow.bodyText, text)
        let label = try XCTUnwrap(firstView(in: thinkingRow) { ($0 as? NSTextField)?.stringValue == text }
                                  as? NSTextField)
        XCTAssertEqual(label.maximumNumberOfLines, 0, "the reasoning was cut to the bubble line limit")
    }

    func test060AgentRowWithoutDetailIsANotice() async throws {
        let bare = ChatMessage(id: "a1", role: .activity, text: "set_urgency 6 notices")
        let (view, _) = try await chat([bare])
        let container = try row("a1", in: view)
        XCTAssertFalse(container is ChatActivityRowView)
        XCTAssertNotNil(firstView(in: container) { $0 is AIChatBubbleView })
    }

    // MARK: - Thinking expansion across rebuilds

    func test062ThinkingExpansionSurvivesARebuildButNotARemoval() async throws {
        let (view, session) = try await chat([thinking("t1", duration: 2)])
        let first = try XCTUnwrap(try row("t1", in: view) as? ChatThinkingRowView)
        XCTAssertFalse(first.isExpanded)
        try XCTUnwrap(findButton(in: first) { $0.accessibilityIdentifier() == "chat-thinking.toggle" })
            .performClick(nil)

        session.emit(.rowUpserted(ChatMessage(id: "m1", role: .assistant, text: "done")))
        await waitUntil { self.existingRow("m1", in: view) != nil }
        let rebuilt = try XCTUnwrap(try row("t1", in: view) as? ChatThinkingRowView)
        XCTAssertFalse(rebuilt === first, "the transcript was not rebuilt")
        XCTAssertTrue(rebuilt.isExpanded, "the reader's choice was lost in the rebuild")

        session.emit(.transcriptLoaded([ChatMessage(id: "m1", role: .assistant, text: "done")]))
        await waitUntil { self.existingRow("t1", in: view) == nil }
        session.emit(.transcriptLoaded([thinking("t1", duration: 2)]))
        await waitUntil { self.existingRow("t1", in: view) != nil }
        let readded = try XCTUnwrap(try row("t1", in: view) as? ChatThinkingRowView)
        XCTAssertFalse(readded.isExpanded, "a removed row's choice came back with it")
    }

    // MARK: - Retry

    func test065ErrorWithRetryDetailDrawsRetry() async throws {
        let (view, _) = try await chat([failure("e1", retry: "try this")])
        let retry = try XCTUnwrap(retryButton(in: try row("e1", in: view)))
        let drawn = try XCTUnwrap(retry.attributedTitle.attribute(.foregroundColor, at: 0, effectiveRange: nil)
                                  as? NSColor)
        let danger = view.resolvedThemeScope.palette.nsColor(.danger)
        XCTAssertEqual(drawn.usingColorSpace(.sRGB), danger.usingColorSpace(.sRGB), "Retry is not in the danger color")
    }

    /// The button existing is not the same as it being seen: Retry has to be
    /// laid out with a real size, inside the error bubble, under its text, and
    /// the bubble has to have grown to hold it.
    func test065bRetryIsDrawnInsideTheBubbleBelowTheText() async throws {
        let (view, _) = try await chat([failure("e1", retry: "try this")]) { view in
            view.rowActions = ChatTranscriptRowView.Actions(onRetry: { _ in })
        }
        let container = try row("e1", in: view)
        let bubble = try XCTUnwrap(firstView(in: container) { $0 is AIChatBubbleView })
        let retry = try XCTUnwrap(retryButton(in: bubble))
        let text = try XCTUnwrap(firstView(in: bubble) { $0 is NSTextView })

        XCTAssertGreaterThan(retry.frame.width, 0, "Retry has no width")
        XCTAssertGreaterThanOrEqual(retry.frame.height, ceil(retry.intrinsicContentSize.height) - 0.5,
                                    "Retry was squeezed below its own height: \(retry.frame)")
        XCTAssertTrue(bubble.bounds.contains(retry.frame),
                      "Retry \(retry.frame) lies outside the bubble \(bubble.bounds)")
        let textBottom = bubble.isFlipped ? text.frame.maxY : text.frame.minY
        let retryTop = bubble.isFlipped ? retry.frame.minY : retry.frame.maxY
        XCTAssertTrue(bubble.isFlipped ? retryTop >= textBottom : retryTop <= textBottom,
                      "Retry \(retry.frame) overlaps the text \(text.frame)")
        XCTAssertGreaterThanOrEqual(bubble.bounds.height, text.frame.height + retry.frame.height,
                                    "the bubble is too short to hold the text and Retry")
    }

    func test066ErrorWithoutRetryDetailDrawsNone() async throws {
        let (view, _) = try await chat([failure("e1", retry: nil)])
        XCTAssertNil(retryButton(in: try row("e1", in: view)))
    }

    func test067RetryInvokesTheHostOnceAndNeedsIt() async throws {
        var retried: [ChatMessage] = []
        let source = failure("e1", retry: "try this")
        let (view, _) = try await chat([source]) { view in
            view.rowActions = ChatTranscriptRowView.Actions(onRetry: { retried.append($0) })
        }
        let retry = try XCTUnwrap(retryButton(in: try row("e1", in: view)))
        XCTAssertTrue(retry.isEnabled)
        retry.performClick(nil)
        retry.performClick(nil)
        XCTAssertEqual(retried, [source])

        view.rowActions = ChatTranscriptRowView.Actions()
        await settle()
        let unwired = try XCTUnwrap(retryButton(in: try row("e1", in: view)))
        XCTAssertFalse(unwired.isEnabled)
    }

    // MARK: - Routing

    func test068UndoIsRoutedToTheHost() async throws {
        var undone: [ChatMessage] = []
        let source = activity("a1", .undoable)
        let (view, _) = try await chat([source]) { view in
            view.rowActions = ChatTranscriptRowView.Actions(onUndo: { undone.append($0) })
        }
        let activityRow = try XCTUnwrap(try row("a1", in: view) as? ChatActivityRowView)
        try XCTUnwrap(activityRow.visibleUndoButton).performClick(nil)
        XCTAssertEqual(undone, [source])
    }

    func test069ApproveAndDenyAreRoutedToTheHost() async throws {
        var approved: [ChatMessage] = []
        var denied: [ChatMessage] = []
        let first = approval("ap1")
        let second = approval("ap2")
        let (view, _) = try await chat([first, second]) { view in
            view.rowActions = ChatTranscriptRowView.Actions(
                onApprove: { approved.append($0) }, onDeny: { denied.append($0) })
        }
        try XCTUnwrap(try row("ap1", in: view) as? ChatApprovalCardView).approveControl.performClick(nil)
        try XCTUnwrap(try row("ap2", in: view) as? ChatApprovalCardView).denyControl.performClick(nil)
        XCTAssertEqual(approved, [first])
        XCTAssertEqual(denied, [second])
    }

    // MARK: - Empty state

    private let sample = ChatEmptyState(
        message: "Ask about your notifications.",
        suggestions: ["What is urgent?", "Quiet dependabot", "Summarise today"])

    func test070NoEmptyStateByDefault() async throws {
        let (view, _) = try await chat([])
        XCTAssertNil(emptyStateView(in: view))
    }

    func test071EmptyStateShownWhenReadyAndEmpty() async throws {
        let (view, _) = try await chat([]) { $0.emptyState = self.sample }
        let empty = try XCTUnwrap(emptyStateView(in: view))
        XCTAssertEqual(empty.messageText, sample.message)
        XCTAssertEqual(empty.chips.map(\.text), sample.suggestions)
        XCTAssertNil(stackRow(in: view) { $0 is TypingIndicatorView })
        XCTAssertNil(stackRow(in: view) { $0 is ChatDayBannerView })
    }

    func test072EmptyStateHiddenWhileResponding() async throws {
        let sample = self.sample
        let (view, _) = try await chat([], state: .responding) { $0.emptyState = sample }
        XCTAssertNil(emptyStateView(in: view))
        XCTAssertNotNil(stackRow(in: view) { $0 is TypingIndicatorView })
    }

    func test073EmptyStateLeavesWithTheFirstMessage() async throws {
        let sample = self.sample
        let (view, session) = try await chat([]) { $0.emptyState = sample }
        XCTAssertNotNil(emptyStateView(in: view))
        session.emit(.rowUpserted(ChatMessage(id: "m1", role: .assistant, text: "hello")))
        await waitUntil { self.existingRow("m1", in: view) != nil }
        XCTAssertNil(emptyStateView(in: view))
    }

    func test074ChipsAreStackedPills() async throws {
        let (view, _) = try await chat([]) { $0.emptyState = self.sample }
        let empty = try XCTUnwrap(emptyStateView(in: view))
        XCTAssertEqual(empty.chips.count, 3)
        let stack = try XCTUnwrap(empty.chips.first?.superview as? NSStackView)
        XCTAssertEqual(stack.orientation, .vertical)
        XCTAssertEqual(stack.spacing, 6)
        for chip in empty.chips {
            XCTAssertEqual(chip.layer?.cornerRadius, 14)
        }
        let frames = empty.chips.map { $0.convert($0.bounds, to: empty) }
        for (upper, lower) in zip(frames, frames.dropFirst()) {
            XCTAssertNotEqual(upper.minY, lower.minY, "chips share a line")
        }
    }

    func test075ChipSendsItsTextAndLeavesTheComposer() async throws {
        let sample = self.sample
        let (view, session) = try await chat([]) { view in
            view.emptyState = sample
            view.isComposerEnabled = true
        }
        let field = try XCTUnwrap(composer(in: view))
        field.stringValue = "half a thought"
        let empty = try XCTUnwrap(emptyStateView(in: view))
        empty.chips[0].performClick(nil)
        XCTAssertEqual(session.sent, ["What is urgent?"])
        XCTAssertEqual(field.stringValue, "half a thought")
    }

    func test076ChipSendsNothingWhileTheComposerIsDisabled() async throws {
        let sample = self.sample
        let (view, session) = try await chat([]) { $0.emptyState = sample }
        let empty = try XCTUnwrap(emptyStateView(in: view))
        XCTAssertFalse(empty.chips[0].isEnabled)
        empty.chips[0].performClick(nil)
        XCTAssertEqual(session.sent, [])
    }

    func test077Identifiers() async throws {
        let twoChips = ChatEmptyState(message: "Hello", suggestions: ["one", "two"])
        let (view, session) = try await chat([]) { $0.emptyState = twoChips }
        XCTAssertNotNil(firstView(in: view) { $0.accessibilityIdentifier() == "ai-chat.empty-state" })
        XCTAssertNotNil(firstView(in: view) { $0.accessibilityIdentifier() == "ai-chat.suggestion.0" })
        XCTAssertNotNil(firstView(in: view) { $0.accessibilityIdentifier() == "ai-chat.suggestion.1" })

        session.emit(.transcriptLoaded([failure("e1", retry: "again")]))
        await waitUntil { self.existingRow("e1", in: view) != nil }
        XCTAssertNotNil(firstView(in: view) { $0.accessibilityIdentifier() == "ai-chat.retry" })
    }

    func test078ADetailChangeAloneRebuilds() async throws {
        let (view, session) = try await chat([activity("a1", .running)])
        XCTAssertEqual(try XCTUnwrap(try row("a1", in: view) as? ChatActivityRowView).glyphText, "◌")
        session.emit(.rowUpserted(activity("a1", .done)))
        await waitUntil { (self.existingRow("a1", in: view) as? ChatActivityRowView)?.glyphText == "⚙" }
        XCTAssertEqual(try XCTUnwrap(try row("a1", in: view) as? ChatActivityRowView).glyphText, "⚙")
    }

    // MARK: - Messages

    private let stamp = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func thinking(_ id: String, text: String = "weighing it", duration: Double?) -> ChatMessage {
        ChatMessage(id: id, role: .thinking, text: text, timestamp: stamp,
                    detail: .thinking(durationSeconds: duration))
    }

    private func activity(_ id: String, _ state: ChatActivityRow.State) -> ChatMessage {
        let row = ChatActivityRow(callId: id, tool: "set_urgency", summary: "6 notices → fyi",
                                  entryId: UUID(uuidString: "6E1B1C6A-0D7E-4F33-9C1E-3C4F5A6B7C8D"), state: state)
        return ChatMessage(id: id, role: .activity, text: "set_urgency", timestamp: stamp, detail: .activity(row))
    }

    private func approval(_ id: String) -> ChatMessage {
        let row = ChatApprovalRow(requestId: UUID(), tool: "update_overrides", summary: "Add override",
                                  expiresAt: Date().addingTimeInterval(600))
        return ChatMessage(id: id, role: .approval, text: "Add override", timestamp: stamp, detail: .approval(row))
    }

    private func failure(_ id: String, retry: String?) -> ChatMessage {
        ChatMessage(id: id, role: .error, text: "The model is unavailable.", timestamp: stamp,
                    detail: retry.map { .retry(text: $0) })
    }

    // MARK: - Harness

    /// A session the test speaks for: whatever it emits, the view model hears,
    /// and every send is recorded.
    private final class ScriptedChatSession: ChatSession, @unchecked Sendable {
        private let lock = NSLock()
        private let stream: AsyncStream<ChatEvent>
        private let continuation: AsyncStream<ChatEvent>.Continuation
        private var sentTexts: [String] = []

        init() {
            let made = AsyncStream.makeStream(of: ChatEvent.self)
            stream = made.stream
            continuation = made.continuation
        }

        var sent: [String] { lock.lock(); defer { lock.unlock() }; return sentTexts }

        func events() -> AsyncStream<ChatEvent> { stream }
        func emit(_ event: ChatEvent) { continuation.yield(event) }
        func send(_ text: String) { lock.lock(); sentTexts.append(text); lock.unlock() }
        func interrupt() {}
        func close() { continuation.finish() }
    }

    private func chat(
        _ messages: [ChatMessage],
        state: ChatSessionState = .ready,
        configure: (ChatView) -> Void = { _ in }
    ) async throws -> (ChatView, ScriptedChatSession) {
        let session = ScriptedChatSession()
        let viewModel = AIChatViewModel(session: session)
        self.viewModel = viewModel
        let view = ChatView(viewModel: viewModel)
        view.isComposerEnabled = false
        configure(view)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 600),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        window.contentView = view
        self.window = window

        session.emit(.transcriptLoaded(messages))
        session.emit(.stateChanged(state))
        await waitUntil { viewModel.state == state && viewModel.messages.count == messages.count }
        await settle()
        return (view, session)
    }

    private func settle() async {
        for _ in 0..<5 {
            window?.contentView?.layoutSubtreeIfNeeded()
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(20))
        }
        window?.contentView?.layoutSubtreeIfNeeded()
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<150 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
            window?.contentView?.layoutSubtreeIfNeeded()
        }
        await settle()
    }

    private func transcriptStack(of view: ChatView) -> NSStackView? {
        view.subviews.compactMap { $0 as? NSScrollView }.first?.documentView as? NSStackView
    }

    private func row(_ id: String, in view: ChatView) throws -> NSView {
        try XCTUnwrap(existingRow(id, in: view), "no row for \(id)")
    }

    private func existingRow(_ id: String, in view: ChatView) -> NSView? {
        transcriptStack(of: view)?.arrangedSubviews.first { $0.identifier?.rawValue == id }
    }

    private func stackRow(in view: ChatView, where matches: (NSView) -> Bool) -> NSView? {
        transcriptStack(of: view)?.arrangedSubviews.first(where: matches)
    }

    private func emptyStateView(in view: ChatView) -> ChatEmptyStateView? {
        stackRow(in: view) { $0 is ChatEmptyStateView } as? ChatEmptyStateView
    }

    private func retryButton(in view: NSView) -> NSButton? {
        findButton(in: view) { $0.accessibilityIdentifier() == "ai-chat.retry" }
    }

    /// The composer: the one editable text field in the chat view.
    private func composer(in view: ChatView) -> NSTextField? {
        firstView(in: view) { ($0 as? NSTextField)?.isEditable == true } as? NSTextField
    }

    private func firstView(in view: NSView, where matches: (NSView) -> Bool) -> NSView? {
        if matches(view) { return view }
        for sub in view.subviews {
            if let found = firstView(in: sub, where: matches) { return found }
        }
        return nil
    }
}
