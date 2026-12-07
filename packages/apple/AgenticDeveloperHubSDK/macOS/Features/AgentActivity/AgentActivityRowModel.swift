// macOS/Features/AgentActivity/AgentActivityRowModel.swift
//
// The Agent Activity view's logic, with no AppKit and no client: the wording,
// the actor filter, one row's texts, and the entries the view holds (load,
// feed, undo). The view controller only draws what these say.
//
// Recipe: `cookbook/ai/agents/agent-activity-view` (row-model-pure, row-model-no-ui).
import Foundation
import AgenticDeveloperHubSDKAgents

/// The view's fixed wording, in one place.
public enum AgentActivityText {
    public static let title = "Agent Activity"
    public static let show = "Show"
    public static let search = "Search"
    public static let columnTime = "Time"
    public static let columnBy = "By"
    public static let columnChange = "Change"
    public static let byAgent = "Agent"
    public static let byExternal = "External"
    public static let byYou = "You"
    public static let byUnknown = "—"
    public static let all = "All"
    public static let undo = "Undo"
    public static let undone = "Undone"
    public static let dash = "—"
    public static let onArrival = "on arrival"
    public static let expired = "expired"
    public static let separator = " · "
    public static let alreadyUndone = "Already undone"
    public static let changedSince = "Changed since — not undone"
    public static let cannotUndo = "Can't be undone"
    public static let noticeGone = "The notice is gone"
    public static let empty = "Nothing yet. Changes the agent, an external model or you make to notices "
        + "show up here, and each can be undone."
    public static let noMatch = "No matching changes."

    /// `approved by you` / `approved by <label>`, likewise for denied.
    static func answered(_ verb: String, by approver: String?, labels: AgentActivityLabels) -> String {
        guard let approver else { return verb }
        let who = approver == "user" ? "you" : labels.caller(approver)
        return "\(verb) by \(who)"
    }
}

/// The "Show" segments, in order.
public enum AgentActivityFilter: Int, CaseIterable, Sendable {
    case all, agent, external, you

    public var title: String {
        switch self {
        case .all: return AgentActivityText.all
        case .agent: return AgentActivityText.byAgent
        case .external: return AgentActivityText.byExternal
        case .you: return AgentActivityText.byYou
        }
    }

    /// The actor the segment keeps; nil for All.
    public var actor: ActivityActor? {
        switch self {
        case .all: return nil
        case .agent: return .agent
        case .external: return .external
        case .you: return .user
        }
    }
}

/// One listed entry's texts.
public struct AgentActivityRowModel: Sendable {

    /// What the trailing cell shows when no undo is running or refused.
    public enum Trailing: Sendable, Equatable {
        case undo
        case undone(tooltip: String)
        case none
    }

    public let entry: ActivityEntry
    /// The entry that undid this one, when it is held.
    public let undoEntry: ActivityEntry?
    private let labels: AgentActivityLabels
    private let locale: Locale

    public init(
        entry: ActivityEntry, undoEntry: ActivityEntry?, labels: AgentActivityLabels, locale: Locale = .current
    ) {
        self.entry = entry
        self.undoEntry = undoEntry
        self.labels = labels
        self.locale = locale
    }

    public var id: UUID { entry.id }

    // MARK: - Cells

    /// `Agent`, `External` or `You`; `—` for an entry with no actor.
    public var byText: String {
        switch entry.actor {
        case .agent: return AgentActivityText.byAgent
        case .external: return AgentActivityText.byExternal
        case .user: return AgentActivityText.byYou
        case nil: return AgentActivityText.byUnknown
        }
    }

    /// `HH:mm` for an entry from `now`'s day, else a short date and time.
    public func timeText(now: Date, calendar: Calendar) -> String {
        if calendar.isDate(entry.occurredAt, inSameDayAs: now) {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateFormat = "HH:mm"
            return formatter.string(from: entry.occurredAt)
        }
        return Self.dateTimeText(entry.occurredAt, calendar: calendar, locale: locale, style: .short)
    }

    /// The full date and time, for the Time cell's tooltip.
    public func fullTimeText(calendar: Calendar) -> String {
        Self.dateTimeText(entry.occurredAt, calendar: calendar, locale: locale, style: .full)
    }

    /// The tool, shown in bold before the summary.
    public var toolText: String { entry.tool }

    /// The summary, after the tool.
    public var summaryText: String { entry.summary }

    /// The approval part of the second line, or nil.
    public var approvalText: String? {
        guard let approval = entry.approval else { return nil }
        switch approval.outcome {
        case .approved: return AgentActivityText.answered("approved", by: approval.answeredBy, labels: labels)
        case .denied: return AgentActivityText.answered("denied", by: approval.answeredBy, labels: labels)
        case .expired: return AgentActivityText.expired
        }
    }

    /// Whether the approval part says the call never ran (denied, expired).
    public var isApprovalRefused: Bool {
        switch entry.approval?.outcome {
        case .denied, .expired: return true
        case .approved, nil: return false
        }
    }

    /// The second line's parts in order: approval, caller, trigger, reason.
    public var secondaryParts: [String] {
        var parts: [String] = []
        if let approvalText { parts.append(approvalText) }
        if entry.actor == .external || entry.actor == .user { parts.append(labels.caller(entry.agentId)) }
        if let trigger = entry.trigger, let text = labels.trigger(trigger) { parts.append(text) }
        if let reason = entry.reason, !reason.isEmpty {
            let open = locale.quotationBeginDelimiter ?? "“"
            let close = locale.quotationEndDelimiter ?? "”"
            parts.append(open + reason + close)
        }
        return parts
    }

    /// The parts joined with ` · `, or nil when none applies.
    public var secondaryLine: String? {
        let parts = secondaryParts
        return parts.isEmpty ? nil : parts.joined(separator: AgentActivityText.separator)
    }

    /// Undo, Undone (with who and when) or nothing.
    public func trailing(calendar: Calendar) -> Trailing {
        if let undoneAt = entry.undoneAt {
            let when = Self.dateTimeText(undoneAt, calendar: calendar, locale: locale, style: .short)
            if let undoEntry {
                return .undone(tooltip: "Undone by \(labels.caller(undoEntry.agentId)) at \(when)")
            }
            return .undone(tooltip: "Undone \(when)")
        }
        return entry.isUndoable ? .undo : .none
    }

    /// `Undo <tool> <summary>`, the Undo button's spoken label.
    public var undoAccessibilityLabel: String {
        ([AgentActivityText.undo, entry.tool, entry.summary].filter { !$0.isEmpty }).joined(separator: " ")
    }

    // MARK: - Filter and search

    /// Whether the entry passes the segment and the search (a plain text
    /// match, ignoring case, diacritics and the search's outer whitespace, in
    /// the tool, summary, reason, caller name and caller label).
    public func matches(filter: AgentActivityFilter, search: String) -> Bool {
        if let actor = filter.actor, entry.actor != actor { return false }
        let needle = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return true }
        let haystacks = [entry.tool, entry.summary, entry.reason ?? "", entry.agentId, labels.caller(entry.agentId)]
        return haystacks.contains {
            $0.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive], locale: locale) != nil
        }
    }

    // MARK: - Undo refusals

    /// What a failed Undo shows in the trailing cell, the chat window's texts.
    public static func refusalText(for error: any Error) -> String {
        if let error = error as? AgentClientError {
            switch error.code {
            case "already_undone": return AgentActivityText.alreadyUndone
            case "conflict": return AgentActivityText.changedSince
            case "not_invertible": return AgentActivityText.cannotUndo
            case "target_not_found", "not_found": return AgentActivityText.noticeGone
            default: break
            }
        }
        return error.localizedDescription
    }

    /// Whether a failed Undo means another client changed the log, so it
    /// should be loaded again (`already_undone`, `conflict`).
    public static func refusalNeedsReload(_ error: any Error) -> Bool {
        guard let error = error as? AgentClientError else { return false }
        return error.code == "already_undone" || error.code == "conflict"
    }

    /// A date and time in `calendar`'s zone and `locale`'s format.
    public static func dateTimeText(
        _ date: Date, calendar: Calendar, locale: Locale, style: DateFormatter.Style
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = style
        formatter.timeStyle = style == .full ? .medium : style
        return formatter.string(from: date)
    }
}

/// The entries the view holds, newest first, undo entries included, and how
/// the load, the live feed and Undo change them.
///
/// A feed item that arrives while a load runs is kept and applied after the
/// load (feed-after-load); a `recorded` item inserts in time order or replaces
/// the entry with its id; an `undone` item replaces a held entry and is
/// ignored otherwise.
public struct AgentActivityEntries: Sendable {

    /// What the table area shows.
    public enum Content: Equatable, Sendable {
        case rows([UUID])
        case empty
        case noMatch
        case unavailable
    }

    public private(set) var entries: [ActivityEntry] = []
    public private(set) var isUnavailable = false
    public private(set) var isLoading = false
    private var pending: [ActivityFeedItem] = []

    public init() {}

    // MARK: - Load

    public mutating func beginLoad() {
        isLoading = true
    }

    /// Replaces the entries with a load's answer, then applies the feed items
    /// that arrived meanwhile.
    public mutating func finishLoad(_ loaded: [ActivityEntry]) {
        entries = loaded.sorted { $0.occurredAt > $1.occurredAt }
        isUnavailable = false
        endLoad()
    }

    /// A load threw: the entries stay, the view says the agent is unavailable.
    public mutating func failLoad() {
        isUnavailable = true
        endLoad()
    }

    private mutating func endLoad() {
        isLoading = false
        let items = pending
        pending = []
        for item in items { apply(item) }
    }

    // MARK: - Feed and Undo

    public mutating func apply(_ item: ActivityFeedItem) {
        if isLoading {
            pending.append(item)
            return
        }
        switch item.kind {
        case .recorded: upsert(item.entry)
        case .undone: replace(item.entry)
        }
    }

    /// An Undo that worked: the undone entry replaces its row, the undo entry
    /// is held (hidden) so the tooltip names who undid it.
    public mutating func apply(_ result: UndoResult) {
        upsert(result.undone)
        upsert(result.undo)
    }

    private mutating func upsert(_ entry: ActivityEntry) {
        if let index = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[index] = entry
            return
        }
        let index = entries.firstIndex { $0.occurredAt <= entry.occurredAt } ?? entries.endIndex
        entries.insert(entry, at: index)
    }

    private mutating func replace(_ entry: ActivityEntry) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        entries[index] = entry
    }

    // MARK: - Rows

    /// The listed rows (no undo entries), newest first, that pass the filter
    /// and the search.
    public func rows(
        labels: AgentActivityLabels, filter: AgentActivityFilter, search: String, locale: Locale = .current
    ) -> [AgentActivityRowModel] {
        let byId = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return listed.compactMap { entry in
            let undoEntry = entry.undoneBy.flatMap { byId[$0] }
            let row = AgentActivityRowModel(entry: entry, undoEntry: undoEntry, labels: labels, locale: locale)
            return row.matches(filter: filter, search: search) ? row : nil
        }
    }

    /// What the table area shows for these rows.
    public func content(of rows: [AgentActivityRowModel]) -> Content {
        if isUnavailable { return .unavailable }
        if listed.isEmpty { return .empty }
        return rows.isEmpty ? .noMatch : .rows(rows.map(\.id))
    }

    private var listed: [ActivityEntry] { entries.filter { $0.undoOf == nil } }
}
