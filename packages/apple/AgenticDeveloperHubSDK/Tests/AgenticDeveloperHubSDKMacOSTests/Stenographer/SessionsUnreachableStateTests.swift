import XCTest
import AppKit
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// Criterion 6.5 (d): with Stenographer's daemon absent the Sessions pane
/// shows an unreachable error, as AI Oversight's Scripts tab does, and not
/// "No Active Sessions"; the window keeps working and recovers when the
/// daemon answers. The daemon is stood in for by the source's injectable
/// fetcher (nil is an unreachable daemon); nothing reaches a real one.
@MainActor
final class SessionsUnreachableStateTests: XCTestCase {

    private var viewModel: SessionWatcher.SessionListViewModel?

    override func tearDown() async throws {
        viewModel?.stopListening()
        viewModel = nil
        try await super.tearDown()
    }

    /// The fetcher's answer, switchable mid-test: nil while "absent".
    private final class Daemon: @unchecked Sendable {
        private let lock = NSLock()
        private var answer: [SessionWatcher.SessionWatcherSession]?
        func set(_ value: [SessionWatcher.SessionWatcherSession]?) { lock.withLock { answer = value } }
        func read() -> [SessionWatcher.SessionWatcherSession]? { lock.withLock { answer } }
    }

    private func session(_ id: String) -> SessionWatcher.SessionWatcherSession {
        SessionWatcher.SessionWatcherSession(
            sessionId: id, cwd: "/tmp/\(id)", startedAt: "2026-01-01T00:00:01Z",
            status: .active, termProgram: "iTerm.app", projectRoot: "/tmp/\(id)")
    }

    /// Waits (on the main run loop, so `receive(on: main)` sinks run) until
    /// `condition` holds.
    private func waitUntil(
        _ what: String, timeout: TimeInterval = 5, _ condition: @MainActor () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(condition(), "timed out waiting for \(what)")
    }

    /// 6.5.5 (d): an absent daemon is the source's unreachable error, never an
    /// empty list, and the source reports the change once.
    func test_6_5_5_anAbsentDaemonIsTheSourcesUnreachableErrorNotAnEmptyList() async throws {
        let source = StenographerSessionListSource(pollInterval: 60, fetcher: { _ in nil })
        let changed = expectation(description: "the change to unreachable was reported")
        source.startObserving { changed.fulfill() }
        await fulfillment(of: [changed], timeout: 5)
        source.stopObserving()
        do {
            _ = try await source.fetchSessions()
            XCTFail("an unreachable daemon must not read as no sessions")
        } catch {
            XCTAssertEqual(error as? StenographerSessionListSource.DaemonUnreachable, .init())
            XCTAssertEqual(error.localizedDescription, "Daemon unreachable")
        }
    }

    /// 6.5.5 (d): the Sessions pane shows "Daemon unreachable" (not "No Active
    /// Sessions") while the daemon is absent, and its sessions once it answers.
    func test_6_5_5_theSessionsPaneShowsTheUnreachableErrorAndRecovers() async throws {
        let daemon = Daemon()
        let source = StenographerSessionListSource(pollInterval: 0.05, fetcher: { _ in daemon.read() })
        let viewModel = SessionWatcher.SessionListViewModel(source: source, settingsStore: UserSettings.shared)
        self.viewModel = viewModel
        let view = SessionWatcher.SessionListView(viewModel: viewModel)
        view.frame = NSRect(x: 0, y: 0, width: 340, height: 600)
        viewModel.startListening()

        await waitUntil("the unreachable state") { view.emptyStateMessage == "Daemon unreachable" }
        XCTAssertEqual(viewModel.loadError, "Daemon unreachable")
        XCTAssertTrue(view.isShowingEmptyState)
        XCTAssertTrue(viewModel.sessions.isEmpty)

        daemon.set([session("a")])
        await waitUntil("the sessions after the daemon answers") { viewModel.sessions.map(\.sessionId) == ["a"] }
        XCTAssertNil(viewModel.loadError)
        await waitUntil("the empty state to give way to the list") { !view.isShowingEmptyState }
        XCTAssertEqual(view.emptyStateMessage, SessionWatcher.SessionWatcherEmptyStateView.noSessionsMessage)
    }

    /// 6.5.5 (d): a reachable daemon with no sessions is still "No Active Sessions".
    func test_6_5_5_aReachableDaemonWithNoSessionsIsStillNoActiveSessions() async throws {
        let source = StenographerSessionListSource(pollInterval: 0.05, fetcher: { _ in [] })
        let viewModel = SessionWatcher.SessionListViewModel(source: source, settingsStore: UserSettings.shared)
        self.viewModel = viewModel
        let view = SessionWatcher.SessionListView(viewModel: viewModel)
        viewModel.startListening()
        await viewModel.reloadSessions()
        await waitUntil("the empty state") { view.isShowingEmptyState }
        XCTAssertNil(viewModel.loadError)
        XCTAssertEqual(view.emptyStateMessage, "No Active Sessions")
    }
}
