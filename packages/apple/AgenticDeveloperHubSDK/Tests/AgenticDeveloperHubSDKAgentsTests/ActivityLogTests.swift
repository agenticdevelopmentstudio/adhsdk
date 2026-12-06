// Tests/AgenticDeveloperHubSDKAgentsTests/ActivityLogTests.swift
import Testing
import Foundation
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKAgents

@Suite("ActivityLog")
struct ActivityLogTests {

    /// Whole seconds, so a time survives the store's REAL column exactly.
    private static func time(_ offset: Int) -> Date {
        Date(timeIntervalSince1970: 1_800_000_000 + TimeInterval(offset))
    }

    private func entry(
        at offset: Int, agentId: String = "a", sessionId: UUID? = nil, reason: String? = "tidy"
    ) -> ActivityEntry {
        ActivityEntry(
            occurredAt: Self.time(offset), actor: .agent, agentId: agentId, sessionId: sessionId,
            tool: "archive", argumentsJSON: #"{"reason":"tidy"}"#, reason: reason, summary: "Archived \(offset)",
            inverse: ToolInvocation(tool: "restore", argumentsJSON: #"{"id":"n1"}"#))
    }

    /// A log on a database the store migrated, as the host builds them.
    private func makeLog() throws -> ActivityLog {
        let database = try BoundedDatabase(path: ":memory:")
        _ = try AgentStore(database: database)
        return try ActivityLog(database: database)
    }

    @Test("an empty log lists nothing")
    func testEmptyLogListsNothing() throws {
        let log = try makeLog()
        #expect(try log.entries(limit: -1).isEmpty)
        #expect(try log.entry(UUID()) == nil)
    }

    @Test("a recorded entry round-trips every field")
    func recordRoundTrips() throws {
        let log = try makeLog()
        let session = UUID()
        let original = ActivityEntry(
            occurredAt: Self.time(0), actor: .external, agentId: "cli", sessionId: session,
            tool: "archive", argumentsJSON: "{}", reason: "why", summary: "Archived",
            inverse: ToolInvocation(tool: "restore", argumentsJSON: "{}"),
            undoneAt: Self.time(5), undoneBy: UUID(), undoOf: UUID())
        try log.record(original)
        #expect(try log.entry(original.id) == original)
        #expect(try log.entries(limit: -1) == [original])
    }

    @Test("an empty reason is stored as nil")
    func emptyReasonIsNil() throws {
        let log = try makeLog()
        var blank = entry(at: 0, reason: nil)
        blank.reason = ""
        try log.record(blank)
        #expect(try log.entry(blank.id)?.reason == nil)
        #expect(entry(at: 1, reason: "").reason == nil)
    }

    @Test("entries come newest first")
    func testEntriesNewestFirst() throws {
        let log = try makeLog()
        let first = entry(at: 1)
        let second = entry(at: 2)
        let third = entry(at: 3)
        for item in [second, third, first] { try log.record(item) }
        #expect(try log.entries(limit: -1).map(\.id) == [third.id, second.id, first.id])
    }

    @Test("a limit returns the newest; -1 returns all")
    func limit() throws {
        let log = try makeLog()
        let items = (1...5).map { entry(at: $0) }
        for item in items { try log.record(item) }
        #expect(try log.entries(limit: 2).map(\.id) == [items[4].id, items[3].id])
        #expect(try log.entries(limit: -1).count == 5)
    }

    @Test("entries narrow by agent and by session")
    func filters() throws {
        let log = try makeLog()
        let one = UUID()
        let two = UUID()
        let aOne = entry(at: 1, agentId: "a", sessionId: one)
        let aTwo = entry(at: 2, agentId: "a", sessionId: two)
        let bOne = entry(at: 3, agentId: "b", sessionId: one)
        for item in [aOne, aTwo, bOne] { try log.record(item) }
        #expect(try log.entries(limit: -1, agentId: "a").map(\.id) == [aTwo.id, aOne.id])
        #expect(try log.entries(limit: -1, sessionId: one).map(\.id) == [bOne.id, aOne.id])
        #expect(try log.entries(limit: -1, agentId: "a", sessionId: one).map(\.id) == [aOne.id])
        #expect(try log.entries(limit: -1, agentId: "c").isEmpty)
    }

    @Test("markUndone succeeds once and never changes an undone entry")
    func markUndoneOnce() throws {
        let log = try makeLog()
        let original = entry(at: 0)
        try log.record(original)
        let undo = UUID()
        #expect(try log.markUndone(original.id, by: undo, at: Self.time(10)))
        #expect(try !log.markUndone(original.id, by: UUID(), at: Self.time(20)))
        let marked = try #require(try log.entry(original.id))
        #expect(marked.undoneAt == Self.time(10))
        #expect(marked.undoneBy == undo)
        #expect(try !log.markUndone(UUID(), by: undo, at: Self.time(10)))
    }

    @Test("of two concurrent markUndone calls exactly one wins")
    func markUndoneAtomic() async throws {
        let log = try makeLog()
        let original = entry(at: 0)
        try log.record(original)
        async let first = Task.detached { try log.markUndone(original.id, by: UUID(), at: Self.time(1)) }.value
        async let second = Task.detached { try log.markUndone(original.id, by: UUID(), at: Self.time(2)) }.value
        let results = try await [first, second]
        #expect(results.filter { $0 }.count == 1)
    }

    @Test("prune deletes entries before the date, then beyond the newest N")
    func prune() throws {
        let log = try makeLog()
        let items = (1...6).map { entry(at: $0) }
        for item in items { try log.record(item) }

        #expect(try log.prune(before: Self.time(3), keepingAtMost: -1) == 2)
        #expect(try log.entries(limit: -1).map(\.id) == items[2...].reversed().map(\.id))

        #expect(try log.prune(before: Self.time(0), keepingAtMost: 2) == 2)
        #expect(try log.entries(limit: -1).map(\.id) == [items[5].id, items[4].id])

        #expect(try log.prune(before: Self.time(6), keepingAtMost: 0) == 2)
        #expect(try log.entries(limit: -1).isEmpty)
    }

    @Test("entries survive a new log on the same database file")
    func testLogPersistsAcrossInstances() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("activity-log-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("events.sqlite").path
        let original = entry(at: 0)
        do {
            let database = try BoundedDatabase(path: path)
            _ = try AgentStore(database: database)
            try ActivityLog(database: database).record(original)
        }
        let reopened = try ActivityLog(database: try BoundedDatabase(path: path))
        #expect(try reopened.entries(limit: -1) == [original])
    }

    @Test("an entry encoded before phase 2 still decodes, with the new fields nil")
    func oldEntryDecodes() throws {
        let json = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","occurredAt":"2026-01-01T00:00:00Z","#
            + #""agentId":"a","tool":"archive","argumentsJSON":"{}","summary":"Archived"}"#
        let decoded = try AgentsJSON.decode(ActivityEntry.self, from: json)
        #expect(decoded.agentId == "a")
        #expect(decoded.actor == nil)
        #expect(decoded.sessionId == nil)
        #expect(decoded.reason == nil)
        #expect(decoded.inverse == nil)
        #expect(decoded.undoneAt == nil)
        #expect(decoded.undoneBy == nil)
        #expect(decoded.undoOf == nil)
    }

    @Test("ToolOutcome.changed defaults to true, is true when missing and round-trips false")
    func outcomeChanged() throws {
        #expect(ToolOutcome(resultJSON: "{}", summary: "s").changed)
        let decoded = try AgentsJSON.decode(ToolOutcome.self, from: #"{"resultJSON":"{}","summary":"s"}"#)
        #expect(decoded.changed)
        #expect(decoded.inverse == nil)
        let unchanged = ToolOutcome(resultJSON: "{}", summary: "s", changed: false)
        let roundTripped = try AgentsJSON.decode(ToolOutcome.self, from: try AgentsJSON.encode(unchanged))
        #expect(roundTripped == unchanged)
        #expect(!roundTripped.changed)
    }

    @Test("the gate's tool errors describe themselves exactly")
    func gateErrorDescriptions() {
        #expect(AgentToolError.refused(tool: "set_state").errorDescription == "refused: set_state is set to never")
        #expect(AgentToolError.denied(tool: "set_state").errorDescription
            == "denied: the request to run set_state was denied")
        #expect(AgentToolError.approvalTimedOut(tool: "set_state").errorDescription
            == "approval timed out: no answer to the request to run set_state")
    }

    @Test("a classified tool error reports its kind; activity errors carry the tool's message")
    func classifiedErrors() {
        struct Gone: ClassifiedToolError { var toolFailureKind: ToolFailureKind { .notFound } }
        let error: any Error = Gone()
        #expect((error as? any ClassifiedToolError)?.toolFailureKind == .notFound)
        #expect(ActivityError.conflict("changed since").errorDescription == "changed since")
        #expect(ActivityError.targetNotFound("gone").errorDescription == "gone")
        #expect(ActivityError.notFound != ActivityError.alreadyUndone)
    }
}
