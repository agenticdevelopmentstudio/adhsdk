import AppKit
import XCTest
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// Criterion 6.5 (d): with Stenographer's daemon absent every session pane on
/// the shared client shows the unreachable error, not an empty list, and keeps
/// working; when the daemon answers again the pane recovers on its next
/// reload. The daemon is ``StubDaemonService`` with its replies set to nil
/// (an absent daemon); nothing reaches a real one. The Sessions pane's own
/// cases are `SessionsUnreachableStateTests`; the Git window's are
/// `GitAgentSessionsUnreachableTests`.
@MainActor
final class SessionPanesUnreachableTests: XCTestCase {
    private var windows: [NSWindow] = []

    override func tearDown() async throws {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        try await super.tearDown()
    }

    private func absentDaemon() -> StubDaemonService {
        let service = StubDaemonService()
        service.sessionsReply = nil
        service.interactionsReply = nil
        service.findingsReply = nil
        service.conversationsReply = nil
        return service
    }

    // MARK: - The one shared error

    func test_6_5_d_everyPaneSharesOneUnreachableError() {
        XCTAssertEqual(StenographerDaemonUnreachable().localizedDescription, "Daemon unreachable")
        XCTAssertEqual(StenographerDaemonUnreachable.message, "Daemon unreachable")
        // The Sessions source's name for it is the same type, not a second one.
        let sessions: StenographerSessionListSource.DaemonUnreachable = StenographerDaemonUnreachable()
        XCTAssertEqual(sessions, StenographerDaemonUnreachable())
    }

    // MARK: - AI Log

    func test_6_5_d_aiLogSourceReportsAnAbsentDaemonNotAnEmptyLog() async {
        let service = absentDaemon()
        let source = AILogListSource(service: service)
        await source.reload()
        XCTAssertEqual(source.loadError, StenographerDaemonUnreachable())
        XCTAssertTrue(source.rows.isEmpty)
        XCTAssertEqual(AILogListSource.countText(shown: 0, loadError: source.loadError), "Daemon unreachable")

        service.interactionsReply = [makeAIInteractionDTO()]
        await source.reload()
        XCTAssertNil(source.loadError)
        XCTAssertEqual(source.rows.count, 1)
    }

    func test_6_5_d_aiLogReachableAndEmptyIsStillNoAIInteractions() {
        XCTAssertEqual(AILogListSource.countText(shown: 0, loadError: nil), "No AI interactions")
        XCTAssertEqual(AILogListSource.countText(shown: 2, loadError: nil), "2 interaction(s)")
    }

    func test_6_5_d_aiLogWindowShowsUnreachableAndRecovers() async throws {
        let service = absentDaemon()
        let controller = AILogViewController(service: service)
        _ = controller.view
        await controller.reload()?.value
        XCTAssertEqual(controller.countLabel.stringValue, "Daemon unreachable")

        // Still working: the next reload reads the daemon again.
        service.sessionsReply = []
        service.interactionsReply = [makeAIInteractionDTO()]
        let again = try XCTUnwrap(controller.reload(), "the window refused a reload after the daemon failed")
        await again.value
        XCTAssertEqual(controller.countLabel.stringValue, "1 interaction(s)")
    }

    // MARK: - AI Oversight findings

    func test_6_5_d_oversightSourceReportsAnAbsentDaemonNotNoFindings() async {
        let service = absentDaemon()
        let source = OversightFindingsListSource(service: service)
        await source.reload()
        XCTAssertEqual(source.loadError, StenographerDaemonUnreachable())
        XCTAssertEqual(
            OversightFindingsListSource.countText(shown: 0, loadError: source.loadError), "Daemon unreachable")

        service.findingsReply = []
        await source.reload()
        XCTAssertNil(source.loadError)
        XCTAssertEqual(OversightFindingsListSource.countText(shown: 0, loadError: source.loadError), "No findings")
    }

    func test_6_5_d_oversightWindowShowsUnreachableAndRecovers() async throws {
        let service = absentDaemon()
        let controller = OversightFindingsViewController(service: service)
        _ = controller.view
        await controller.reload()?.value
        XCTAssertEqual(controller.countLabel.stringValue, "Daemon unreachable")

        service.findingsReply = []
        let again = try XCTUnwrap(controller.reload(), "the window refused a reload after the daemon failed")
        await again.value
        XCTAssertEqual(controller.countLabel.stringValue, "No findings")
    }

    // MARK: - Conversations

    /// The feed is the window's own ``ConversationsFeed`` over the stub, so the
    /// daemon's nil travels the path the app's does.
    func test_6_5_d_conversationsShowsUnreachableAndRecovers() async throws {
        let service = absentDaemon()
        let feed = ConversationsFeed(service: service)
        let controller = ConversationsViewController(refreshInterval: .milliseconds(50)) { work, id, limit in
            await feed.load(includeWorkOutput: work, sessionID: id, limit: limit)
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 640),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = controller.view
        windows.append(window)

        try await waitUntil("the status line said the daemon is unreachable") {
            controller.statusText == "Daemon unreachable"
        }

        service.conversationsReply = []
        try await waitUntil("the status line went once the daemon answered") { controller.statusText == nil }
    }

    func test_6_5_d_conversationsReachableAndEmptyHasNoUnreachableLine() async throws {
        let controller = ConversationsViewController(refreshInterval: .seconds(3600)) { _, _, _ in [] }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 640),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = controller.view
        windows.append(window)
        for _ in 0..<10 {
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertNil(controller.statusText)
    }

    private func waitUntil(
        _ what: String,
        file: StaticString = #filePath, line: UInt = #line,
        _ condition: () -> Bool
    ) async throws {
        for _ in 0..<300 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
            windows.last?.contentView?.layoutSubtreeIfNeeded()
        }
        XCTFail("timed out waiting until \(what)", file: file, line: line)
    }
}
