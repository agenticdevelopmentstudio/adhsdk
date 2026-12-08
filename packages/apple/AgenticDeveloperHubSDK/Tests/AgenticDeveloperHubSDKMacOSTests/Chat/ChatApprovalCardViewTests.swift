// Tests/AgenticDeveloperHubSDKMacOSTests/Chat/ChatApprovalCardViewTests.swift
import AppKit
import XCTest
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// Conformance for `cookbook/ai/chat/chat-window/chat-approval-card-view`
/// (vectors chat-approval-001 … 019 and 021).
@MainActor
final class ChatApprovalCardViewTests: XCTestCase {

    /// A clock the test moves by hand.
    private final class Clock {
        var now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    }

    private let clock = Clock()
    private let requestId = UUID()

    private func message(
        _ state: ChatApprovalRow.State = .pending,
        tool: String = "update_overrides",
        summary: String = "Add override: source = ci, level = error → Full Screen",
        reason: String? = nil,
        expiresIn: TimeInterval = 120
    ) -> ChatMessage {
        let row = ChatApprovalRow(requestId: requestId, tool: tool, summary: summary, reason: reason,
                                  expiresAt: clock.now.addingTimeInterval(expiresIn), state: state)
        return ChatMessage(id: "ap1", role: .approval, text: summary, detail: .approval(row))
    }

    private func card(
        _ message: ChatMessage,
        onApprove: ((ChatMessage) -> Void)? = { _ in },
        onDeny: ((ChatMessage) -> Void)? = { _ in }
    ) -> ChatApprovalCardView {
        let clock = self.clock
        return ChatApprovalCardView(message: message, offeredWidth: 600,
                                    onApprove: onApprove, onDeny: onDeny, now: { clock.now })
    }

    // MARK: - Text

    func test001HeaderLine() {
        XCTAssertEqual(card(message()).headerText, "⚠ Approval needed · update_overrides")
    }

    func test002SummaryLine() {
        XCTAssertEqual(card(message()).summaryText, "Add override: source = ci, level = error → Full Screen")
    }

    func test003ReasonLine() {
        let view = card(message(reason: "you asked for CI failures to be full screen from now on"))
        XCTAssertEqual(view.reasonText, "“you asked for CI failures to be full screen from now on”")
    }

    func test004NoReasonWhenAbsentOrEmpty() {
        XCTAssertNil(card(message(reason: nil)).reasonText)
        XCTAssertNil(card(message(reason: "")).reasonText)
    }

    // MARK: - Buttons

    func test005DenyThenApproveWithApproveProminent() throws {
        let view = card(message())
        XCTAssertTrue(view.areButtonsShown)
        XCTAssertNil(view.resolvedText)
        let row = try XCTUnwrap(view.approveControl.superview as? NSStackView)
        XCTAssertEqual(row.arrangedSubviews, [view.denyControl, view.approveControl])
        XCTAssertEqual(view.approveControl.title, "Approve")
        XCTAssertEqual(view.denyControl.title, "Deny")
        XCTAssertNotNil(view.approveControl.bezelColor, "Approve is not drawn prominent")
        XCTAssertNil(view.denyControl.bezelColor)
    }

    func test006ApproveHasNoKeyEquivalent() {
        XCTAssertEqual(card(message()).approveControl.keyEquivalent, "")
    }

    func test007ApproveInvokesHostOnce() {
        var received: [ChatMessage] = []
        let source = message()
        let view = card(source, onApprove: { received.append($0) })
        view.approveControl.performClick(nil)
        XCTAssertEqual(received, [source])
        XCTAssertEqual(view.displayedState, .pending, "the card changed its own state")
    }

    func test008DenyInvokesHostOnce() {
        var received: [ChatMessage] = []
        let source = message()
        let view = card(source, onDeny: { received.append($0) })
        view.denyControl.performClick(nil)
        XCTAssertEqual(received, [source])
    }

    func test009ButtonsAreSingleShot() {
        var approvals = 0
        var denials = 0
        let view = card(message(), onApprove: { _ in approvals += 1 }, onDeny: { _ in denials += 1 })
        view.approveControl.performClick(nil)
        view.denyControl.performClick(nil)
        XCTAssertEqual(approvals, 1)
        XCTAssertEqual(denials, 0)
        XCTAssertFalse(view.approveControl.isEnabled)
        XCTAssertFalse(view.denyControl.isEnabled)
    }

    func test010DenyNeedsCallback() {
        let view = card(message(), onDeny: nil)
        XCTAssertFalse(view.denyControl.isEnabled)
        XCTAssertTrue(view.approveControl.isEnabled)
    }

    // MARK: - Resolved

    func test011ApprovedByYou() {
        let view = card(message(.approved(by: ChatApprovalRow.localApprover)))
        XCTAssertEqual(view.resolvedText, "Approved by you")
        XCTAssertFalse(view.areButtonsShown)
    }

    func test012ApprovedByCaller() {
        XCTAssertEqual(card(message(.approved(by: "rooster-cli"))).resolvedText, "Approved by rooster-cli")
    }

    func test013DeniedByYou() {
        XCTAssertEqual(card(message(.denied(by: "user"))).resolvedText, "Denied by you")
    }

    func test014DeniedByCaller() {
        XCTAssertEqual(card(message(.denied(by: "rooster-cli"))).resolvedText, "Denied by rooster-cli")
    }

    func test015Expired() {
        XCTAssertEqual(card(message(.expired)).resolvedText, "Expired")
    }

    // MARK: - Expiry

    func test016ExpiresItselfAtItsDeadline() {
        let view = card(message(expiresIn: 2))
        XCTAssertNil(view.resolvedText)
        clock.now = clock.now.addingTimeInterval(3)
        view.checkExpiry()
        XCTAssertEqual(view.resolvedText, "Expired")
        XCTAssertFalse(view.areButtonsShown)
    }

    func test016ACheckBeforeTheDeadlineKeepsItPending() {
        let view = card(message(expiresIn: 2))
        clock.now = clock.now.addingTimeInterval(1)
        view.checkExpiry()
        XCTAssertEqual(view.displayedState, .pending)
        XCTAssertTrue(view.areButtonsShown)
    }

    func test017PastDeadlineExpiresAtOnce() {
        let view = card(message(expiresIn: -5))
        XCTAssertEqual(view.resolvedText, "Expired")
        XCTAssertFalse(view.approveControl.isEnabled && view.areButtonsShown)
    }

    func test018HostStateIsAuthoritative() {
        let view = card(message(expiresIn: -5))
        XCTAssertEqual(view.resolvedText, "Expired")
        view.update(message: message(.approved(by: "user"), expiresIn: -5))
        XCTAssertEqual(view.resolvedText, "Approved by you")
    }

    func test019ResolvingKeepsTheText() {
        let reason = "you asked for CI failures to be full screen from now on"
        let view = card(message(reason: reason))
        let before = (view.headerText, view.summaryText, view.reasonText)
        view.update(message: message(.approved(by: "user"), reason: reason))
        XCTAssertEqual(view.headerText, before.0)
        XCTAssertEqual(view.summaryText, before.1)
        XCTAssertEqual(view.reasonText, before.2)
    }

    func test021ButtonIdentifiers() {
        let view = card(message())
        XCTAssertEqual(view.approveControl.accessibilityIdentifier(), "chat-approval.approve")
        XCTAssertEqual(view.denyControl.accessibilityIdentifier(), "chat-approval.deny")
    }
}
