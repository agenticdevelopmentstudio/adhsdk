import Foundation
import AIPluginKit
import GRDB

/// Status and usage (`models-v2`): each entry's last test result, the apps
/// that resolved it, and a token-free reachability probe. None of these
/// writes posts the change signal, and none touches `model_entries`.
extension ModelRegistry {

    /// The least time between two `model_usage` writes of one entry and consumer.
    static let usageInterval: TimeInterval = 3600

    // MARK: - Status

    /// The entry's last test result, or nil when it was never tested.
    public func status(for id: UUID) throws -> ModelStatus? {
        try database.read { conn in
            try Row.fetchOne(
                conn, sql: "SELECT * FROM model_status WHERE entry_id = ?", arguments: [id.uuidString]
            ).map(Self.status(from:))
        }
    }

    /// Every stored test result, by entry id.
    public func statuses() throws -> [UUID: ModelStatus] {
        let rows = try database.read { conn in
            try Row.fetchAll(conn, sql: "SELECT * FROM model_status")
        }
        var statuses: [UUID: ModelStatus] = [:]
        for row in rows {
            let key: String = row["entry_id"]
            guard let id = UUID(uuidString: key) else { continue }
            statuses[id] = Self.status(from: row)
        }
        return statuses
    }

    /// Replaces the entry's `model_status` row with `result`, only while the
    /// entry is still in `model_entries`: a test outlives its probe, and an
    /// entry removed meanwhile must not leave a status row behind. A failure
    /// is logged and never changes the result a caller sees.
    func writeStatus(_ result: ModelTestResult, for id: UUID) {
        let testedAt = now()
        do {
            try database.write { conn in
                try conn.execute(
                    sql: """
                        INSERT INTO model_status (entry_id, ok, latency_ms, message, tools, thinking, tested_at)
                        SELECT ?, ?, ?, ?, ?, ?, ? WHERE EXISTS (SELECT 1 FROM model_entries WHERE id = ?)
                        ON CONFLICT(entry_id) DO UPDATE SET
                            ok = excluded.ok, latency_ms = excluded.latency_ms, message = excluded.message,
                            tools = excluded.tools, thinking = excluded.thinking, tested_at = excluded.tested_at
                        """,
                    arguments: [id.uuidString, result.isOK, result.latencyMs, result.message,
                                result.tools, result.thinking, testedAt.timeIntervalSince1970, id.uuidString])
            }
        } catch {
            logger.error("""
                Could not store the test result of model entry \(id.uuidString, privacy: .public): \
                \(error.localizedDescription, privacy: .public)
                """)
        }
    }

    private static func status(from row: Row) -> ModelStatus {
        let testedAt: Double = row["tested_at"]
        return ModelStatus(
            isOK: row["ok"], latencyMs: row["latency_ms"], message: row["message"],
            tools: row["tools"], thinking: row["thinking"],
            testedAt: Date(timeIntervalSince1970: testedAt))
    }

    /// What the plugin reports for `model` of `template`: `tools` from the
    /// reported capabilities or the template's curated flag, `thinking` from
    /// the reported `reasoning` capability; nil where it reports nothing.
    func capabilityFlags(
        model: String, template: AIPluginDescriptor.ProviderTemplate?
    ) -> (tools: Bool?, thinking: Bool?) {
        guard let template else { return (nil, nil) }
        let info = catalog.resolve(model: model, template: template)
        let reported = !info.capabilities.isEmpty
        let tools = reported || info.tools != nil ? ModelCapability.has(.tools, info) : nil
        let thinking = reported ? ModelCapability.has(.reasoning, info) : nil
        return (tools, thinking)
    }

    // MARK: - Usage

    /// The consumers that resolved the entry, most recent first (ties by name).
    public func consumers(of id: UUID) throws -> [String] {
        try database.read { conn in
            try String.fetchAll(
                conn,
                sql: """
                    SELECT consumer FROM model_usage WHERE entry_id = ?
                    ORDER BY last_used_at DESC, consumer ASC
                    """,
                arguments: [id.uuidString])
        }
    }

    /// Stamps the entry as used by this registry's consumer, at most once an
    /// hour per entry and consumer across every process. No consumer records
    /// nothing; a failure is logged and never fails the resolve.
    func recordUsage(of id: UUID) {
        guard let consumer else { return }
        let stamp = now().timeIntervalSince1970
        let key = id.uuidString
        do {
            let last = try database.read { conn in
                try Double.fetchOne(
                    conn, sql: "SELECT last_used_at FROM model_usage WHERE entry_id = ? AND consumer = ?",
                    arguments: [key, consumer])
            }
            if let last, stamp < last + Self.usageInterval { return }
            // The WHERE re-checks the throttle inside the write, so two
            // processes racing past the read still write once.
            try database.write { conn in
                try conn.execute(
                    sql: """
                        INSERT INTO model_usage (entry_id, consumer, last_used_at) VALUES (?, ?, ?)
                        ON CONFLICT(entry_id, consumer) DO UPDATE SET last_used_at = excluded.last_used_at
                        WHERE excluded.last_used_at >= model_usage.last_used_at + ?
                        """,
                    arguments: [key, consumer, stamp, Self.usageInterval])
            }
        } catch {
            logger.error("""
                Could not record the use of model entry \(key, privacy: .public): \
                \(error.localizedDescription, privacy: .public)
                """)
        }
    }

    // MARK: - Reachability

    /// Whether the entry's provider answers a model listing (`listModels`):
    /// no tokens, no writes, no signal. Skipping a disabled entry is the
    /// caller's job.
    public func reachability(_ id: UUID) async -> ModelReachability {
        do {
            _ = try await listModels(id)
            return .reachable
        } catch {
            return .unreachable(error.localizedDescription)
        }
    }
}
