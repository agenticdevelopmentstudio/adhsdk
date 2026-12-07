// Tests/AgenticDeveloperHubSDKMacOSTests/AgentActivity/AgentActivityViewControllerTests.swift
import AppKit
import Synchronization
import XCTest
@testable import AgenticDeveloperHubSDKAgents
@testable import AgenticDeveloperHubSDKMacOS

/// Conformance for `cookbook/ai/agents/agent-activity-view`: the controller
/// over a scripted transport (vectors 001, 015, 016, 018, 019, 021 and 022).
@MainActor
final class AgentActivityViewControllerTests: XCTestCase {

    private typealias Fixture = AgentActivityRowModelTests

    private let transport = ActivityScriptedTransport()
    private let labels = AgentActivityLabels(
        caller: { $0 == "rooster-cli" ? "rooster CLI" : $0 }, undoCaller: "Rooster app",
        unavailableText: "Rooster's agent isn't running.")

    private func controller() -> AgentActivityViewController {
        let controller = AgentActivityViewController(client: AgentClient(transport: transport), labels: labels)
        controller.loadViewIfNeeded()
        return controller
    }

    private func encoded(_ value: some Encodable) -> Data {
        (try? AgentsJSON.encode(value)) ?? Data()
    }

    private func undoKey(_ id: UUID) -> String { "POST agent/activity/\(id.uuidString)/undo" }

    func test000Title() {
        XCTAssertEqual(controller().title, "Agent Activity")
        XCTAssertEqual(controller().filterControl.segmentCount, 4)
        XCTAssertEqual(controller().searchField.placeholderString, "Search")
    }

    func test001LoadsEverythingNewestFirst() async {
        let entries = [Fixture.today(10, 41), Fixture.today(10, 43), Fixture.today(10, 40)].map {
            Fixture.entry(at: $0)
        }
        transport.answer("GET agent/activity", status: 200, body: encoded(entries))
        let view = controller()
        await view.load()
        XCTAssertEqual(view.rows.map(\.entry.occurredAt),
                       [Fixture.today(10, 43), Fixture.today(10, 41), Fixture.today(10, 40)])
        XCTAssertEqual(transport.requests.first?.query, ["limit": "-1"])
        XCTAssertNil(view.placeholderText)
    }

    func test015UndoSendsCallerAndMarksUndone() async {
        let entry = Fixture.entry()
        transport.answer("GET agent/activity", status: 200, body: encoded([entry]))
        var undone = entry
        let undo = Fixture.entry(at: Fixture.today(10, 50), actor: .user, agentId: "Rooster app", undoOf: entry.id)
        undone.undoneAt = undo.occurredAt
        undone.undoneBy = undo.id
        transport.answer(undoKey(entry.id), status: 200, body: encoded(UndoResult(undone: undone, undo: undo)))
        let view = controller()
        await view.load()
        XCTAssertEqual(view.trailingText(at: 0), "Undo")
        await view.undo(entry: entry.id)
        let request = transport.requests.last
        XCTAssertEqual(request?.path, ["agent", "activity", entry.id.uuidString, "undo"])
        let body = request?.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: String] }
        XCTAssertEqual(body?["caller"], "Rooster app")
        XCTAssertTrue(view.undoing.isEmpty)
        XCTAssertEqual(view.rows.count, 1, "the undo entry is not listed")
        XCTAssertEqual(view.trailingText(at: 0), "Undone")
    }

    func test016RefusalsShowThenClearAndReloadWhenChanged() async throws {
        let cases: [(Int, String, String, Bool)] = [
            (409, "already_undone", "Already undone", true),
            (409, "conflict", "Changed since — not undone", true),
            (409, "not_invertible", "Can't be undone", false),
            (404, "target_not_found", "The notice is gone", false),
            (404, "not_found", "The notice is gone", false),
            (500, "http_500", "Server exploded", false)
        ]
        for (status, code, text, reloads) in cases {
            let entry = Fixture.entry()
            transport.reset()
            transport.answer("GET agent/activity", status: 200, body: encoded([entry]))
            transport.answer(undoKey(entry.id), status: status,
                             body: Data(#"{"error":"\#(code)","message":"Server exploded"}"#.utf8))
            let view = controller()
            view.refusalDuration = .milliseconds(50)
            await view.load()
            await view.undo(entry: entry.id)
            XCTAssertEqual(view.trailingText(at: 0), text, code)
            let loads = transport.requests.filter { $0.path == ["agent", "activity"] }.count
            XCTAssertEqual(loads, reloads ? 2 : 1, code)
            try await Task.sleep(for: .milliseconds(200))
            XCTAssertEqual(view.trailingText(at: 0), "Undo", "\(code) did not clear")
        }
    }

    func test018EmptyThenNoMatch() async {
        transport.answer("GET agent/activity", status: 200, body: encoded([ActivityEntry]()))
        let view = controller()
        await view.load()
        XCTAssertEqual(view.placeholderText, AgentActivityText.empty)
        transport.answer("GET agent/activity", status: 200, body: encoded([Fixture.entry(actor: .agent)]))
        await view.load()
        view.select(.you)
        XCTAssertEqual(view.placeholderText, "No matching changes.")
    }

    func test019UnavailableThenLoaded() async {
        transport.fail("GET agent/activity")
        let view = controller()
        await view.load()
        XCTAssertEqual(view.placeholderText, "Rooster's agent isn't running.")
        transport.answer("GET agent/activity", status: 200, body: encoded([Fixture.entry()]))
        await view.load()
        XCTAssertNil(view.placeholderText)
        XCTAssertEqual(view.rows.count, 1)
    }

    func test021FilterAndSearchNeverLoad() async {
        transport.answer("GET agent/activity", status: 200, body: encoded([Fixture.entry()]))
        let view = controller()
        await view.load()
        let before = transport.requests.count
        view.select(.external)
        view.search("slack")
        view.select(.all)
        XCTAssertEqual(transport.requests.count, before)
    }

    /// A host's reload after its transport reconnected loads again, replacing
    /// what the table held with what the daemon has now.
    func test022HostReloadLoadsAgain() async {
        let first = Fixture.entry(at: Fixture.today(10, 40))
        transport.answer("GET agent/activity", status: 200, body: encoded([first]))
        let view = controller()
        await view.load()
        let missed = Fixture.entry(at: Fixture.today(10, 45))
        transport.answer("GET agent/activity", status: 200, body: encoded([missed, first]))

        view.reload()

        let deadline = Date().addingTimeInterval(5)
        while view.rows.count < 2, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(view.rows.map(\.id), [missed.id, first.id])
    }

    func test017FeedItemUpdatesTheTable() async {
        let entry = Fixture.entry(at: Fixture.today(10, 40))
        transport.answer("GET agent/activity", status: 200, body: encoded([entry]))
        let view = controller()
        await view.load()
        let newer = Fixture.entry(at: Fixture.today(10, 45))
        view.apply(ActivityFeedItem(kind: .recorded, entry: newer))
        XCTAssertEqual(view.rows.map(\.id), [newer.id, entry.id])
    }
}

/// Answers per route (`<METHOD> <path>`), fails a route on request, records
/// every request; the feed never yields unless pushed.
final class ActivityScriptedTransport: AgentTransport {

    struct Request: Sendable {
        var method: String
        var path: [String]
        var query: [String: String]
        var body: Data?
    }

    private struct State {
        var requests: [Request] = []
        var answers: [String: AgentTransportReply] = [:]
        var failing: Set<String> = []
    }

    private struct Down: Error {}

    private let state = Mutex(State())
    private let feed: AsyncStream<ActivityFeedItem>
    private let sink: AsyncStream<ActivityFeedItem>.Continuation

    init() {
        (feed, sink) = AsyncStream<ActivityFeedItem>.makeStream()
    }

    var requests: [Request] { state.withLock { $0.requests } }

    func answer(_ key: String, status: Int, body: Data) {
        state.withLock {
            $0.failing.remove(key)
            $0.answers[key] = AgentTransportReply(status: status, body: body)
        }
    }

    func fail(_ key: String) {
        _ = state.withLock { $0.failing.insert(key) }
    }

    func reset() {
        state.withLock { $0 = State() }
    }

    func push(_ item: ActivityFeedItem) { sink.yield(item) }

    func request(method: String, path: [String], query: [String: String], body: Data?) async throws
        -> AgentTransportReply {
        let key = "\(method) \(path.joined(separator: "/"))"
        let answer = state.withLock { state -> AgentTransportReply? in
            state.requests.append(Request(method: method, path: path, query: query, body: body))
            if state.failing.contains(key) { return nil }
            return state.answers[key] ?? AgentTransportReply(status: 404, body: Data(#"{"error":"not_found"}"#.utf8))
        }
        guard let answer else { throw Down() }
        return answer
    }

    func events(session: UUID) -> AsyncStream<AgentEnvelope> { AsyncStream { $0.finish() } }
    func activityFeed() -> AsyncStream<ActivityFeedItem> { feed }
}
