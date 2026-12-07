// macOS/Features/AgentActivity/AgentActivityLabels.swift
import Foundation

/// The host's wording for the Agent Activity view: how a caller name or a
/// trigger kind reads, which caller name Undo sends, and what the view says
/// when the agent cannot be reached.
///
/// The view is shared between apps, so it cannot know that `rooster-cli`
/// reads "rooster CLI"; each host replaces the members it words differently.
///
/// Recipe: `cookbook/ai/agents/agent-activity-view` (labels-type, labels-default).
public struct AgentActivityLabels: Sendable {

    /// Display text for a caller name (an entry's `agent_id`, an approver).
    public var caller: @Sendable (String) -> String
    /// Display text for a trigger kind; nil leaves the part out of the row.
    public var trigger: @Sendable (String) -> String?
    /// The caller name sent with Undo.
    public var undoCaller: String
    /// Shown in place of the table when the log cannot be loaded.
    public var unavailableText: String

    public init(
        caller: @escaping @Sendable (String) -> String = { $0 },
        trigger: @escaping @Sendable (String) -> String? = AgentActivityLabels.defaultTrigger,
        undoCaller: String = "Agent Activity",
        unavailableText: String = "The agent isn't available."
    ) {
        self.caller = caller
        self.trigger = trigger
        self.undoCaller = undoCaller
        self.unavailableText = unavailableText
    }

    /// The default labels: callers unchanged, `notice` as "on arrival".
    public static let standard = AgentActivityLabels()

    /// `notice` (an arrival run) reads "on arrival"; every other kind is nil.
    @Sendable
    public static func defaultTrigger(_ kind: String) -> String? {
        kind == "notice" ? AgentActivityText.onArrival : nil
    }
}
