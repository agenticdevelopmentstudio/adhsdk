import Foundation
import AgenticDeveloperHubSDKDatabase
import GRDB
import Synchronization

/// The host's persistent record of every change a tool made — by an agent, an
/// external model or the user — each with its reason, summary and inverse, so
/// it can be listed and undone. Entries live in `agent_activity` on the
/// database the host is handed, so they survive a restart; only `prune`
/// removes them, and the log never prunes itself.
///
/// The table belongs to the host's store migrator (`agents-v2`, with the
/// `approval` and `trigger` columns from `agents-v3`). The initializer
/// runs that migrator too, which does nothing on a database the `AgentStore`
/// already migrated, so a log works on the host's database and on one handed
/// to it alone.
///
/// `feed()` is the live view: every committed record and undo, as it happens,
/// to every open stream.
public final class ActivityLog: Sendable {
    private let database: BoundedDatabase
    private let subscribers = Mutex<[UUID: AsyncStream<ActivityFeedItem>.Continuation]>([:])

    public init(database: BoundedDatabase) throws {
        self.database = database
        try AgentStore.migrator().migrate(database.writer)
    }

    /// Stores `entry` and then yields it to every feed as `recorded`. An entry
    /// whose id is already stored is refused, and a refused or failed write
    /// yields nothing. `callId` is never stored.
    public func record(_ entry: ActivityEntry) throws {
        let stored = Self.storedForm(entry)
        try database.write { conn in try Self.insert(stored, into: conn) }
        publish(ActivityFeedItem(kind: .recorded, entry: stored))
    }

    /// Records `undo` and marks `originalId` undone by it at `date`, in one
    /// transaction: both happen or neither does. Returns false, writing
    /// nothing, when the original is already undone or unknown. After the
    /// commit it yields `recorded` (the undo entry), then `undone` (the
    /// original as it now reads).
    public func recordUndo(_ undo: ActivityEntry, of originalId: UUID, at date: Date) throws -> Bool {
        let stored = Self.storedForm(undo)
        let original: ActivityEntry?? = try database.write { conn in
            guard try Self.markUndone(originalId, by: stored.id, at: date, in: conn) else { return nil }
            try Self.insert(stored, into: conn)
            return try Self.fetchEntry(originalId, in: conn)
        }
        guard let original else { return false }
        publish(ActivityFeedItem(kind: .recorded, entry: stored))
        if let original { publish(ActivityFeedItem(kind: .undone, entry: original)) }
        return true
    }

    /// The entry as the table keeps it: without the transient `callId`.
    private static func storedForm(_ entry: ActivityEntry) -> ActivityEntry {
        var stored = entry
        stored.callId = nil
        return stored
    }

    private static func insert(_ entry: ActivityEntry, into conn: Database) throws {
        let inverse = try entry.inverse.map { try AgentsJSON.encodeString($0) }
        let approval = try entry.approval.map { try AgentsJSON.encodeString($0) }
        let reason = entry.reason?.isEmpty == true ? nil : entry.reason
        try conn.execute(
            sql: """
                INSERT INTO agent_activity (
                    id, occurred_at, actor, agent_id, session_id, tool, arguments, reason, summary,
                    inverse, undone_at, undone_by, undo_of, approval, "trigger"
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
            arguments: [
                entry.id.uuidString, entry.occurredAt.timeIntervalSince1970, entry.actor?.rawValue,
                entry.agentId, entry.sessionId?.uuidString, entry.tool, entry.argumentsJSON, reason,
                entry.summary, inverse, entry.undoneAt?.timeIntervalSince1970,
                entry.undoneBy?.uuidString, entry.undoOf?.uuidString, approval, entry.trigger
            ])
    }

    // MARK: - Feed

    /// A new stream of every item from now on: a `recorded` for each entry
    /// stored, an `undone` for each entry marked undone. It never replays
    /// history (`entries` loads that), buffers without a limit so a slow
    /// consumer never holds up a write, and ends when its consumer is
    /// cancelled, leaving the other streams open.
    public func feed() -> AsyncStream<ActivityFeedItem> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: ActivityFeedItem.self, bufferingPolicy: .unbounded)
        let id = UUID()
        subscribers.withLock { $0[id] = continuation }
        continuation.onTermination = { [weak self] _ in
            self?.subscribers.withLock { _ = $0.removeValue(forKey: id) }
        }
        return stream
    }

    private func publish(_ item: ActivityFeedItem) {
        let continuations = subscribers.withLock { Array($0.values) }
        for continuation in continuations { continuation.yield(item) }
    }

    /// Entries newest first, narrowed to `agentId` and `sessionId` when given.
    /// A `limit` of `-1` returns every matching entry.
    public func entries(limit: Int, agentId: String? = nil, sessionId: UUID? = nil) throws -> [ActivityEntry] {
        var clauses: [String] = []
        var arguments: StatementArguments = []
        if let agentId {
            clauses.append("agent_id = ?")
            arguments += [agentId]
        }
        if let sessionId {
            clauses.append("session_id = ?")
            arguments += [sessionId.uuidString]
        }
        arguments += [limit]
        let filter = clauses.isEmpty ? "" : "WHERE " + clauses.joined(separator: " AND ")
        let sql = "SELECT * FROM agent_activity \(filter) ORDER BY occurred_at DESC, rowid DESC LIMIT ?"
        let rows = try database.read { conn in try Row.fetchAll(conn, sql: sql, arguments: arguments) }
        return try rows.compactMap(Self.decodeEntry)
    }

    /// The entry with `id`, or nil when none has it.
    public func entry(_ id: UUID) throws -> ActivityEntry? {
        try database.read { conn in try Self.fetchEntry(id, in: conn) }
    }

    private static func fetchEntry(_ id: UUID, in conn: Database) throws -> ActivityEntry? {
        let row = try Row.fetchOne(conn, sql: "SELECT * FROM agent_activity WHERE id = ?", arguments: [id.uuidString])
        return try row.flatMap(decodeEntry)
    }

    /// Marks the entry undone at `at` by the entry `by`, in one conditional
    /// write: it succeeds only while the entry's `undoneAt` is nil, so of two
    /// concurrent calls exactly one returns true. Returns false, changing
    /// nothing, for an entry already undone or an unknown id. A mark that
    /// worked yields `undone` with the entry as it now reads.
    public func markUndone(_ id: UUID, by undoEntryId: UUID, at date: Date) throws -> Bool {
        let marked: ActivityEntry?? = try database.write { conn in
            guard try Self.markUndone(id, by: undoEntryId, at: date, in: conn) else { return nil }
            return try Self.fetchEntry(id, in: conn)
        }
        guard let marked else { return false }
        if let marked { publish(ActivityFeedItem(kind: .undone, entry: marked)) }
        return true
    }

    private static func markUndone(_ id: UUID, by undoEntryId: UUID, at date: Date, in conn: Database) throws -> Bool {
        try conn.execute(
            sql: "UPDATE agent_activity SET undone_at = ?, undone_by = ? WHERE id = ? AND undone_at IS NULL",
            arguments: [date.timeIntervalSince1970, undoEntryId.uuidString, id.uuidString])
        return conn.changesCount > 0
    }

    /// Deletes every entry that occurred before `before`, then every entry
    /// beyond the `keepingAtMost` newest, and returns how many it deleted. A
    /// negative `keepingAtMost` keeps every entry the date left.
    @discardableResult
    public func prune(before: Date, keepingAtMost: Int) throws -> Int {
        try database.write { conn in
            try conn.execute(
                sql: "DELETE FROM agent_activity WHERE occurred_at < ?",
                arguments: [before.timeIntervalSince1970])
            var deleted = conn.changesCount
            try conn.execute(
                sql: """
                    DELETE FROM agent_activity WHERE id NOT IN (
                        SELECT id FROM agent_activity ORDER BY occurred_at DESC, rowid DESC LIMIT ?
                    )
                    """,
                arguments: [keepingAtMost])
            deleted += conn.changesCount
            return deleted
        }
    }

    /// The entry a row holds, or nil for a row whose id is not a UUID.
    private static func decodeEntry(_ row: Row) throws -> ActivityEntry? {
        guard let idString: String = row["id"], let id = UUID(uuidString: idString) else { return nil }
        let occurred: Double = row["occurred_at"]
        let actor: String? = row["actor"]
        let session: String? = row["session_id"]
        let inverse: String? = row["inverse"]
        let undoneAt: Double? = row["undone_at"]
        let undoneBy: String? = row["undone_by"]
        let undoOf: String? = row["undo_of"]
        let approval: String? = row["approval"]
        return ActivityEntry(
            id: id,
            occurredAt: Date(timeIntervalSince1970: occurred),
            actor: actor.flatMap(ActivityActor.init(rawValue:)),
            agentId: row["agent_id"],
            sessionId: session.flatMap(UUID.init(uuidString:)),
            tool: row["tool"],
            argumentsJSON: row["arguments"],
            reason: row["reason"],
            summary: row["summary"],
            inverse: try inverse.map { try AgentsJSON.decode(ToolInvocation.self, from: $0) },
            undoneAt: undoneAt.map(Date.init(timeIntervalSince1970:)),
            undoneBy: undoneBy.flatMap(UUID.init(uuidString:)),
            undoOf: undoOf.flatMap(UUID.init(uuidString:)),
            approval: try approval.map { try AgentsJSON.decode(ActivityApproval.self, from: $0) },
            trigger: row["trigger"])
    }
}

/// How an `ask` call's approval was answered, as the activity log records it.
public enum ActivityApprovalOutcome: String, Codable, Sendable {
    case approved, denied, expired
}

/// The approval behind an entry: the request's id, how it was answered and by
/// whom (`user` for the person, an XPC or CLI caller's name otherwise; nil
/// for `expired`). Encoded as `request_id`, `outcome` and `by`.
public struct ActivityApproval: Codable, Sendable, Equatable {
    public var requestId: String
    public var outcome: ActivityApprovalOutcome
    /// Who answered it; encoded as `by`.
    public var answeredBy: String?

    public init(requestId: String, outcome: ActivityApprovalOutcome, answeredBy: String?) {
        self.requestId = requestId
        self.outcome = outcome
        self.answeredBy = answeredBy
    }

    private enum CodingKeys: String, CodingKey {
        case outcome
        case requestId = "request_id"
        case answeredBy = "by"
    }
}

/// What a feed item reports: an entry stored, or an entry marked undone.
public enum ActivityFeedKind: String, Codable, Sendable {
    case recorded, undone
}

/// One item of `ActivityLog.feed()`, encoded as `{kind, entry}`.
public struct ActivityFeedItem: Codable, Sendable, Equatable {
    public var kind: ActivityFeedKind
    public var entry: ActivityEntry

    public init(kind: ActivityFeedKind, entry: ActivityEntry) {
        self.kind = kind
        self.entry = entry
    }
}

/// An undo that worked: the entry that was undone and the entry that records
/// the undo.
public struct UndoResult: Codable, Sendable, Equatable {
    public var undone: ActivityEntry
    public var undo: ActivityEntry

    public init(undone: ActivityEntry, undo: ActivityEntry) {
        self.undone = undone
        self.undo = undo
    }
}

/// Why an activity entry could not be undone.
public enum ActivityError: Error, LocalizedError, Equatable {
    /// No entry has the id (or it was pruned).
    case notFound
    /// The entry is already undone, or its undo is running.
    case alreadyUndone
    /// The entry has no inverse.
    case notInvertible
    /// The inverse's target has changed since the entry; the tool's message.
    case conflict(String)
    /// The inverse's target is gone; the tool's message.
    case targetNotFound(String)

    public var errorDescription: String? {
        switch self {
        case .notFound: return "No activity entry has that id"
        case .alreadyUndone: return "The activity entry is already undone"
        case .notInvertible: return "The activity entry has no undo"
        case .conflict(let message), .targetNotFound(let message): return message
        }
    }
}
