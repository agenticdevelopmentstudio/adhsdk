// Tests/AgenticDeveloperHubSDKMacOSTests/Chat/ChatThinkingRowViewTests.swift
import AppKit
import XCTest
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// Conformance for `cookbook/ai/chat/chat-window/chat-thinking-row-view`
/// (vectors chat-thinking-001 … 014 and 017).
@MainActor
final class ChatThinkingRowViewTests: XCTestCase {

    private func message(
        _ text: String = "weighing the options", duration: Double?, id: String = "t1"
    ) -> ChatMessage {
        ChatMessage(id: id, role: .thinking, text: text, detail: .thinking(durationSeconds: duration))
    }

    private func row(
        _ message: ChatMessage, initialExpanded: Bool? = nil,
        onToggle: ((String, Bool) -> Void)? = nil
    ) -> ChatThinkingRowView {
        ChatThinkingRowView(message: message, offeredWidth: 600,
                            initialExpanded: initialExpanded, onToggle: onToggle)
    }

    private func toggle(of view: NSView) throws -> NSButton {
        try XCTUnwrap(findButton(in: view) { $0.accessibilityIdentifier() == "chat-thinking.toggle" })
    }

    // MARK: - Labels

    func test001StreamingReadsThinking() {
        XCTAssertEqual(ChatThinkingRowView.label(durationSeconds: nil), "Thinking…")
        XCTAssertTrue(row(message(duration: nil)).disclosureTitle.hasSuffix("Thinking…"))
    }

    func test002WholeSeconds() {
        XCTAssertEqual(ChatThinkingRowView.label(durationSeconds: 3.0), "Thought for 3 s")
    }

    func test003RoundsDown() {
        XCTAssertEqual(ChatThinkingRowView.label(durationSeconds: 2.4), "Thought for 2 s")
    }

    func test004RoundsUp() {
        XCTAssertEqual(ChatThinkingRowView.label(durationSeconds: 2.6), "Thought for 3 s")
    }

    func test005NeverBelowOneSecond() {
        XCTAssertEqual(ChatThinkingRowView.label(durationSeconds: 0.2), "Thought for 1 s")
        XCTAssertEqual(ChatThinkingRowView.label(durationSeconds: -4), "Thought for 1 s")
        XCTAssertEqual(ChatThinkingRowView.label(durationSeconds: .nan), "Thought for 1 s")
    }

    // MARK: - Expansion

    func test006ExpandedWhileStreaming() {
        let view = row(message(duration: nil))
        XCTAssertTrue(view.isExpanded)
        XCTAssertTrue(view.isBodyShown)
        XCTAssertTrue(view.disclosureTitle.hasPrefix("▾"))
    }

    func test007CollapsesWhenFinished() {
        let view = row(message(duration: nil))
        view.update(message: message(duration: 2))
        XCTAssertFalse(view.isExpanded)
        XCTAssertFalse(view.isBodyShown)
        XCTAssertTrue(view.disclosureTitle.hasPrefix("▸"))
    }

    func test008DisclosureToggles() throws {
        let view = row(message(duration: 2))
        XCTAssertFalse(view.isBodyShown)
        try toggle(of: view).performClick(nil)
        XCTAssertTrue(view.isBodyShown)
        XCTAssertTrue(view.disclosureTitle.hasPrefix("▾"))
    }

    func test009ReaderCollapseSticksThroughFinish() throws {
        let view = row(message(duration: nil))
        try toggle(of: view).performClick(nil)
        XCTAssertFalse(view.isExpanded)
        view.update(message: message(duration: 2))
        XCTAssertFalse(view.isExpanded)
    }

    func test010ReaderOpenSticksThroughGrowth() throws {
        let view = row(message(duration: 2))
        try toggle(of: view).performClick(nil)
        view.update(message: message("weighing the options, then more", duration: 2))
        XCTAssertTrue(view.isExpanded)
        XCTAssertTrue(view.isBodyShown)
    }

    func test011ToggleReportedOnce() throws {
        var reports: [(String, Bool)] = []
        let view = row(message(duration: 2)) { reports.append(($0, $1)) }
        try toggle(of: view).performClick(nil)
        XCTAssertEqual(reports.count, 1)
        XCTAssertEqual(reports.first?.0, "t1")
        XCTAssertEqual(reports.first?.1, true)
    }

    func test012HostStateWins() {
        let view = row(message(duration: nil), initialExpanded: true)
        XCTAssertTrue(view.isBodyShown)
        view.update(message: message(duration: 3))
        XCTAssertTrue(view.isExpanded, "a host-supplied state was collapsed by the finish")

        let finished = row(message(duration: 2), initialExpanded: true)
        XCTAssertTrue(finished.isBodyShown)
    }

    func test013EmptyBodyShowsNoRule() {
        let view = row(message("", duration: nil))
        XCTAssertTrue(view.isExpanded)
        XCTAssertFalse(view.isBodyShown)
    }

    func test014TextUpdatesInPlace() {
        let view = row(message("first", duration: nil))
        view.update(message: message("first chunk, second chunk", duration: nil))
        XCTAssertEqual(view.bodyText, "first chunk, second chunk")
        XCTAssertTrue(view.isExpanded)
    }

    func test017ToggleIdentifier() throws {
        XCTAssertNoThrow(try toggle(of: row(message(duration: 1))))
    }
}

/// The first button under `view` that `matches`, depth first.
@MainActor
func findButton(in view: NSView, where matches: (NSButton) -> Bool) -> NSButton? {
    if let button = view as? NSButton, matches(button) { return button }
    for sub in view.subviews {
        if let found = findButton(in: sub, where: matches) { return found }
    }
    return nil
}
