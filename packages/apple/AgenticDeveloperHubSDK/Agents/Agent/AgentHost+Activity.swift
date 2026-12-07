import Foundation
import os

// MARK: - Activity, defaults and the turn's model settings

extension AgentHost {

    /// The activity log's live feed (`ActivityLog.feed()`): a `recorded` item
    /// for every entry stored and an `undone` for every entry undone, from now
    /// on. Nonisolated, so a consumer subscribes without waiting for the actor.
    public nonisolated func activityFeed() -> AsyncStream<ActivityFeedItem> {
        activityLog.feed()
    }

    /// The definition with `id` among the defaults the host was built with,
    /// exactly as given, whether or not the stored one was edited since; nil
    /// when the host has no default with that id. Reads nothing from the
    /// database, so a settings window can reset an agent to it with `save`.
    public nonisolated func defaultAgent(_ id: String) -> AgentDefinition? {
        defaults.first { $0.id == id }
    }

    /// The thinking budget a turn asks for: the definition's when it is above
    /// 0, nil (thinking off) when it is 0 or less, and the resolved entry's
    /// when the definition has none.
    static func thinkingBudget(agent: Int?, entry: Int?) -> Int? {
        guard let agent else { return entry }
        return agent > 0 ? agent : nil
    }

    /// Room for the answer on top of any thinking budget, never above the
    /// model's output limit when the catalog knows it: a provider refuses a
    /// `max_tokens` past that limit, and a budget is set per entry without
    /// regard to the model (only the Claude API plugin thinks at all).
    static func maxTokens(thinking: Int?, outputLimit: Int? = nil) -> Int {
        let answer = 4096
        let wanted = answer + max(thinking ?? 0, 0)
        guard let outputLimit, outputLimit > 0 else { return wanted }
        return min(wanted, outputLimit)
    }

    /// A selector as a turn failure names it.
    static func describe(_ selector: ModelSelector) -> String {
        switch selector {
        case .role(let role): return "role '\(role)'"
        case .config(let id, _): return "entry \(id.uuidString)"
        }
    }

    // MARK: - Entries

    /// The activity entry for a tool run: who made it, the call, its reason,
    /// its summary and its inverse.
    static func activity(
        tool: String, argumentsJSON: String, outcome: ToolOutcome, context: ToolCallContext, actor: ActivityActor
    ) -> ActivityEntry {
        ActivityEntry(
            actor: actor,
            agentId: context.agentId ?? context.caller,
            sessionId: context.sessionId,
            tool: tool,
            argumentsJSON: argumentsJSON,
            reason: reason(in: argumentsJSON),
            summary: outcome.summary,
            inverse: outcome.inverse)
    }

    /// Records a run (or a refused ask) that already happened. The change
    /// stands either way, so a failed write is logged rather than turned into
    /// a failed call.
    func record(_ entry: ActivityEntry) {
        do {
            try activityLog.record(entry)
        } catch {
            let message = error.localizedDescription
            Self.logger.error(
                "activity for \(entry.tool, privacy: .public) not recorded: \(message, privacy: .public)")
        }
    }

    /// The `reason` string in a tool's JSON arguments, when there is one.
    static func reason(in argumentsJSON: String) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: Data(argumentsJSON.utf8)) as? [String: Any],
              let reason = object["reason"] as? String, !reason.isEmpty else { return nil }
        return reason
    }
}
