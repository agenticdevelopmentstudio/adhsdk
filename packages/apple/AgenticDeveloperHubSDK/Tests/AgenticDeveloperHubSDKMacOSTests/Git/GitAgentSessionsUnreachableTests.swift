import AppKit
import Foundation
import Testing
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

private final class QuietWatcher: GitRepositoryWatching {
    func start(onChange: @escaping @Sendable (Set<GitRepositoryChange>) -> Void) {}
    func stop() {}
}

/// Criterion 6.5 (d), ADGit's sessions beside the commits: with Stenographer's
/// daemon absent the Git window shows "Daemon unreachable" in the commit
/// detail's Agent Sessions section and the branch menu's submenu, never no
/// sessions, keeps working, and shows the sessions once a later read answers.
/// The daemon is ``StubDaemonService`` with `sessionsReply` nil (absent);
/// nothing reaches a real one.
@Suite("Git agent sessions with the daemon unreachable", .serialized)
@MainActor
struct GitAgentSessionsUnreachableTests {
    private static let start = Date(timeIntervalSince1970: 1_800_000_000)
    private static let session = GitAgentSession(
        id: "s1", title: "Fix it", cwd: "/repo", branch: "main", startedAt: start, lastActivityAt: start)
    private static let dto = SessionDTO(
        sessionId: "s1", cwd: "/repo", model: "claude-opus-5", startedAt: "2026-11-10 09:00:00",
        lastActivityAt: "2026-11-10 10:00:00", lastTool: "", status: "ended", gitBranch: "main",
        summary: "", pid: 1, termProgram: "", transcriptTitle: "Fix it", eventCount: 0)

    @Test("an absent daemon throws the shared unreachable error, not no sessions")
    func test_6_5_d_gitDaemonSessionsThrowsUnreachable() async throws {
        let service = StubDaemonService()
        service.sessionsReply = nil
        let start = Self.start
        let provider = GitDaemonSessions(service: service, now: { start })
        await #expect(throws: StenographerDaemonUnreachable()) {
            try await provider.sessions(under: ["/repo"], since: Self.start.addingTimeInterval(-3600))
        }

        service.sessionsReply = [Self.dto]
        let found = try await provider.sessions(under: ["/repo"], since: Self.start.addingTimeInterval(-3600))
        #expect(found.map(\.id) == ["s1"])
    }

    @Test("the cache holds the error until a later read answers, then the sessions")
    func test_6_5_d_gitSessionCacheReportsUnreachableAndRecovers() async throws {
        let service = StubDaemonService()
        service.sessionsReply = nil
        var now = Self.start
        let cache = GitAgentSessionCache(
            provider: GitDaemonSessions(service: service), roots: { ["/repo"] }, now: { now })
        var changes = 0
        cache.onChange = { changes += 1 }

        cache.refreshIfStale()
        await cache.fetchTask?.value
        #expect(cache.loadError == "Daemon unreachable")
        #expect(cache.sessions.isEmpty)
        #expect(changes == 1)

        service.sessionsReply = [Self.dto]
        now = Self.start.addingTimeInterval(GitAgentSessionCache.refreshInterval)
        cache.refreshIfStale()
        await cache.fetchTask?.value
        #expect(cache.loadError == nil)
        #expect(cache.sessions.map(\.id) == ["s1"])
        #expect(changes == 2)
    }

    @Test("the commit detail's section shows the error under its caption, and the rows once read")
    func test_6_5_d_gitCommitDetailSectionShowsUnreachable() {
        let view = GitAgentSessionsView()
        view.show([], error: "Daemon unreachable")
        #expect(!view.isHidden)
        #expect(!view.errorLabel.isHidden)
        #expect(view.errorLabel.stringValue == "Daemon unreachable")
        #expect(view.rowButtons.isEmpty)

        view.show([Self.session], error: nil)
        #expect(!view.isHidden)
        #expect(view.errorLabel.isHidden)
        #expect(view.rowButtons.count == 1)

        view.show([], error: nil)
        #expect(view.isHidden, "a reachable daemon with no sessions still hides the section")
    }

    @Test("the Git window wires the error to the commit detail and the branch menu")
    func test_6_5_d_gitWindowShowsUnreachableBesideTheCommits() async throws {
        let repository = try await GitTestRepository.make(prefix: "git-window-sessions-unreachable")
        defer { repository.tearDown() }
        let service = StubDaemonService()
        service.sessionsReply = nil
        let client = GitClient(configuration: .tests)
        let model = GitRepositoryModel(root: repository.root, client: client, watcher: QuietWatcher())
        let window = GitWindowSession(
            model: model, client: client, coloring: nil, sessions: GitDaemonSessions(service: service))
        await window.start()
        await window.agentSessionCache?.fetchTask?.value

        #expect(window.detail.agentSessionsError?() == "Daemon unreachable")
        #expect(window.sidebar.agentSessionsError?() == "Daemon unreachable")

        let branch = GitRef(kind: .localBranch, fullName: "refs/heads/main", name: "main", target: "x",
                            upstream: nil, ahead: 0, behind: 0, isHead: true)
        let menu = NSMenu()
        window.sidebar.addAgentSessionsSubmenu(to: menu, for: branch)
        let submenu = try #require(menu.items.last?.submenu)
        #expect(submenu.items.map(\.title) == ["Daemon unreachable"])
        #expect(submenu.items.first?.isEnabled == false)
    }
}
