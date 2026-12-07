// macOS/Features/AgentChat/AgentChatStatusText.swift
import Foundation
import AgenticDeveloperHubSDKAgents
import AgenticDeveloperHubSDKCore

/// The chat window's status row, as one line:
/// `Session started 10:41 AM · 2 changes · 1 waiting for approval · 1.2k in · 340 out`,
/// or `Working… · 1.2k in · 340 out` while the agent works. Zero counts, an
/// unknown start and zero usage are left out; nil means hide the row.
///
/// Pure, so every wording rule is a test without a window.
/// Recipe: `cookbook/ai/agents/agent-chat-window`.
public enum AgentChatStatusText {

    public static func text(
        status: ChatSessionStatus?, isResponding: Bool, locale: Locale = .current, timeZone: TimeZone = .current
    ) -> String? {
        var parts: [String] = []
        let working = isResponding || (status?.isWorking ?? false)
        if working {
            parts.append(AgentChatStrings.working)
        } else if let status {
            if let started = status.startedAt {
                parts.append(AgentChatStrings.started(time(started, locale: locale, timeZone: timeZone)))
            }
            if status.changes > 0 { parts.append(AgentChatStrings.changes(status.changes)) }
            if status.waitingForApproval > 0 { parts.append(AgentChatStrings.waiting(status.waitingForApproval)) }
        }
        if let usage = status?.usage, usage.totalTokens > 0 {
            parts.append(AgentChatStrings.tokens(
                input: tokens(usage.inputTokens, locale: locale), output: tokens(usage.outputTokens, locale: locale)))
        }
        return parts.isEmpty ? nil : parts.joined(separator: AgentChatStrings.separator)
    }

    /// The locale's short time: `10:41 AM`.
    public static func time(_ date: Date, locale: Locale, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    /// `999`, then `1k`, `1.2k`, `12.3k`, then `1.3M`.
    public static func tokens(_ count: Int, locale: Locale) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.maximumFractionDigits = 1
        formatter.roundingMode = .halfUp
        func format(_ value: Double) -> String { formatter.string(from: NSNumber(value: value)) ?? "\(value)" }
        switch count {
        case ..<1_000: return format(Double(count))
        case ..<1_000_000: return format(Double(count) / 1_000) + "k"
        default: return format(Double(count) / 1_000_000) + "M"
        }
    }
}

/// What the config bar and the window title say about the agent's model.
///
/// `model` is the bar's text after `Model: ` (`Default · Claude Opus 5.5`,
/// `Claude Opus 5.5`, `Removed model`, or `—` before the agent is read);
/// `modelName` is the resolved entry's name, for the window title, nil when
/// the selector resolves to no enabled entry. A role resolves as the
/// registry does: the first enabled entry, in order, that holds it.
public struct AgentChatModelText: Equatable, Sendable {
    public var model: String
    public var modelName: String?

    public init(model: String, modelName: String?) {
        self.model = model
        self.modelName = modelName
    }

    /// Before the agent and the registry are read, or when a read failed.
    public static var unknown: AgentChatModelText {
        AgentChatModelText(model: AgentChatStrings.unknownModel, modelName: nil)
    }

    public static func make(selector: ModelSelector?, entries: [ModelEntry]?) -> AgentChatModelText {
        guard let selector, let entries else { return .unknown }
        switch selector {
        case .role(let role):
            let name = entries.first { $0.enabled && $0.roles.contains(role) }?.configuration.name
            let entry = name ?? AgentModelChoiceStrings.none
            return AgentChatModelText(
                model: AgentChatStrings.role(ModelRole.displayName(for: role), entry: entry), modelName: name)
        case .config(let id, _):
            guard let entry = entries.first(where: { $0.id == id }) else {
                return AgentChatModelText(model: AgentModelChoiceStrings.unavailable(nil), modelName: nil)
            }
            guard entry.enabled else {
                return AgentChatModelText(
                    model: AgentModelChoiceStrings.unavailable(entry.configuration.name), modelName: nil)
            }
            return AgentChatModelText(model: entry.configuration.name, modelName: entry.configuration.name)
        }
    }

    /// `Model: <model>`.
    public var barText: String { AgentChatStrings.modelLine(model) }

    /// `<title> — <model name>`, or the title alone when there is no name.
    public func windowTitle(_ title: String) -> String {
        guard let modelName else { return title }
        return AgentChatStrings.title(title, model: modelName)
    }
}

/// The chat window's strings.
public enum AgentChatStrings {

    private final class BundleToken {}

    private static var bundle: Bundle { Bundle(for: BundleToken.self) }

    private static func text(_ key: String, _ value: String, _ comment: String) -> String {
        NSLocalizedString(key, bundle: bundle, value: value, comment: comment)
    }

    public static let separator = " · "

    public static var working: String {
        text("agent.chat.status.working", "Working…", "Status row while the agent works")
    }
    public static var newSession: String { text("agent.chat.new-session", "New Session", "Button") }
    public static var chooseModel: String { text("agent.chat.choose-model", "Choose Model…", "Button") }
    public static var settings: String { text("agent.chat.settings", "Agent Settings", "The title-bar gear button") }
    public static var modelLabel: String { text("agent.chat.model.label", "Model:", "Config bar label") }
    public static var unknownModel: String {
        text("agent.chat.model.unknown", "—", "Config bar before the agent is read")
    }

    public static func started(_ time: String) -> String {
        String(format: text("agent.chat.status.started", "Session started %@", "Status row: the start time"), time)
    }

    public static func changes(_ count: Int) -> String {
        count == 1
            ? String(format: text("agent.chat.status.change", "%d change", "Status row: one change"), count)
            : String(format: text("agent.chat.status.changes", "%d changes", "Status row: changes"), count)
    }

    public static func waiting(_ count: Int) -> String {
        String(format: text("agent.chat.status.waiting", "%d waiting for approval", "Status row: approvals"), count)
    }

    public static func tokens(input: String, output: String) -> String {
        String(format: text("agent.chat.status.tokens", "%1$@ in · %2$@ out", "Status row: tokens"), input, output)
    }

    public static func role(_ role: String, entry: String) -> String {
        let format = text("agent.chat.model.role", "%1$@ · %2$@", "Config bar: the role, then its entry")
        return String(format: format, role, entry)
    }

    public static func modelLine(_ model: String) -> String {
        String(format: text("agent.chat.model", "Model: %@", "Config bar: the agent's model"), model)
    }

    public static func title(_ title: String, model: String) -> String {
        String(format: text("agent.chat.title", "%1$@ — %2$@", "Window title: the title, then the model"), title, model)
    }
}
