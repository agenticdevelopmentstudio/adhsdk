// Tests/AgenticDeveloperHubSDKMacOSTests/Chat/ChatActivityRowViewTests.swift
import AppKit
import XCTest
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// Conformance for `cookbook/ai/chat/chat-window/chat-activity-row-view`
/// (vectors chat-activity-001 … 012 and 017).
@MainActor
final class ChatActivityRowViewTests: XCTestCase {

    private func message(
        _ state: ChatActivityRow.State,
        tool: String = "set_urgency",
        summary: String = "6 notices → fyi",
        reason: String? = nil,
        entryId: UUID? = UUID()
    ) -> ChatMessage {
        let row = ChatActivityRow(callId: "c1", tool: tool, summary: summary,
                                  reason: reason, entryId: entryId, state: state)
        return ChatMessage(id: "a1", role: .activity, text: "\(tool) \(summary)", detail: .activity(row))
    }

    private func row(_ message: ChatMessage, onUndo: ((ChatMessage) -> Void)? = nil) -> ChatActivityRowView {
        ChatActivityRowView(message: message, offeredWidth: 600, onUndo: onUndo)
    }

    func test001RunningSpinsWithNoAction() {
        let view = row(message(.running), onUndo: { _ in })
        XCTAssertEqual(view.glyphText, "◌")
        XCTAssertTrue(view.isGlyphSpinning)
        XCTAssertNil(view.visibleUndoButton)
        XCTAssertNil(view.actionText)
    }

    func test002DoneShowsGear() {
        let view = row(message(.done), onUndo: { _ in })
        XCTAssertEqual(view.glyphText, "⚙")
        XCTAssertFalse(view.isGlyphSpinning)
        XCTAssertNil(view.visibleUndoButton)
        XCTAssertNil(view.actionText)
    }

    func test003UndoableShowsEnabledUndo() throws {
        let view = row(message(.undoable), onUndo: { _ in })
        XCTAssertTrue(try XCTUnwrap(view.visibleUndoButton).isEnabled)
    }

    func test004UndoInvokesHostOnce() throws {
        var received: [ChatMessage] = []
        let source = message(.undoable)
        let view = row(source) { received.append($0) }
        try XCTUnwrap(view.visibleUndoButton).performClick(nil)
        XCTAssertEqual(received, [source])
        XCTAssertEqual(view.state, .undoable, "the row changed its own state")
    }

    func test005UndoIsSingleShot() throws {
        var count = 0
        let view = row(message(.undoable)) { _ in count += 1 }
        let undo = try XCTUnwrap(view.visibleUndoButton)
        undo.performClick(nil)
        undo.performClick(nil)
        XCTAssertEqual(count, 1)
        XCTAssertFalse(undo.isEnabled)
    }

    func test006UndoNeedsCallback() throws {
        let view = row(message(.undoable))
        XCTAssertFalse(try XCTUnwrap(view.visibleUndoButton).isEnabled)
    }

    func test007UndoableNeedsEntry() {
        let view = row(message(.undoable, entryId: nil), onUndo: { _ in })
        XCTAssertEqual(view.state, .done)
        XCTAssertEqual(view.glyphText, "⚙")
        XCTAssertNil(view.visibleUndoButton)
    }

    func test008TitleLine() throws {
        let title = row(message(.done)).titleText
        XCTAssertEqual(title.string, "set_urgency 6 notices → fyi")
        let toolFont = title.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        let summaryFont = title.attribute(.font, at: title.length - 1, effectiveRange: nil) as? NSFont
        XCTAssertTrue(NSFontManager.shared.traits(of: try XCTUnwrap(toolFont)).contains(.boldFontMask))
        XCTAssertFalse(NSFontManager.shared.traits(of: try XCTUnwrap(summaryFont)).contains(.boldFontMask))
    }

    func test009ReasonLine() {
        let view = row(message(.done, reason: "dependabot bumps are routine; you asked to quiet them"))
        XCTAssertEqual(view.reasonText, "“dependabot bumps are routine; you asked to quiet them”")
    }

    func test010NoReasonWhenAbsentOrEmpty() {
        XCTAssertNil(row(message(.done, reason: nil)).reasonText)
        XCTAssertNil(row(message(.done, reason: "")).reasonText)
    }

    func test011UndonePresentation() {
        let view = row(message(.undone), onUndo: { _ in })
        let title = view.titleText
        let strike = title.attribute(.strikethroughStyle, at: title.length - 1, effectiveRange: nil) as? Int
        XCTAssertEqual(strike, NSUnderlineStyle.single.rawValue)
        XCTAssertEqual(view.actionText, "Undone")
        XCTAssertNil(view.visibleUndoButton)
    }

    func test012FailedPresentation() {
        let view = row(message(.failed("refused: tool is set to never")), onUndo: { _ in })
        XCTAssertEqual(view.actionText, "refused: tool is set to never")
        XCTAssertNil(view.visibleUndoButton)
    }

    func test017UndoIdentifier() throws {
        let undo = try XCTUnwrap(row(message(.undoable)).visibleUndoButton)
        XCTAssertEqual(undo.accessibilityIdentifier(), "chat-activity.undo")
    }
}
