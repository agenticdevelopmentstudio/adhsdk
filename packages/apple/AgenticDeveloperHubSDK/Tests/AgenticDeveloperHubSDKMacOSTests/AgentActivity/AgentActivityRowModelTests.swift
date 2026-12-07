// Tests/AgenticDeveloperHubSDKMacOSTests/AgentActivity/AgentActivityRowModelTests.swift
import XCTest
@testable import AgenticDeveloperHubSDKAgents
@testable import AgenticDeveloperHubSDKMacOS

/// Conformance for `cookbook/ai/agents/agent-activity-view`: the row model and
/// the held entries (vectors 002–014, 017, 018 and 020). Dates are in a fixed
/// calendar and time zone.
final class AgentActivityRowModelTests: XCTestCase {

    static let locale = Locale(identifier: "en_US")
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .gmt
        calendar.locale = locale
        return calendar
    }()

    /// 2026-12-06 at `hour`:`minute` in the fixed zone.
    static func today(_ hour: Int, _ minute: Int) -> Date {
        let components = DateComponents(year: 2026, month: 12, day: 6, hour: hour, minute: minute)
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }

    static func entry(
        at date: Date = today(10, 41), actor: ActivityActor? = .agent, agentId: String = "notifications",
        tool: String = "set_urgency", summary: String = "6 notices → fyi", reason: String? = nil,
        inverse: Bool = true, approval: ActivityApproval? = nil, trigger: String? = nil,
        undoneAt: Date? = nil, undoneBy: UUID? = nil, undoOf: UUID? = nil
    ) -> ActivityEntry {
        ActivityEntry(
            occurredAt: date, actor: actor, agentId: agentId, sessionId: nil, tool: tool, argumentsJSON: "{}",
            reason: reason, summary: summary,
            inverse: inverse ? ToolInvocation(tool: "restore_notices", argumentsJSON: "{}") : nil,
            undoneAt: undoneAt, undoneBy: undoneBy, undoOf: undoOf, approval: approval, trigger: trigger)
    }

    private let cliLabels = AgentActivityLabels(caller: { $0 == "rooster-cli" ? "rooster CLI" : $0 })

    private func row(_ entry: ActivityEntry, undo: ActivityEntry? = nil, labels: AgentActivityLabels = .standard)
        -> AgentActivityRowModel {
        AgentActivityRowModel(entry: entry, undoEntry: undo, labels: labels, locale: Self.locale)
    }

    private func held(_ entries: [ActivityEntry]) -> AgentActivityEntries {
        var store = AgentActivityEntries()
        store.beginLoad()
        store.finishLoad(entries)
        return store
    }

    // MARK: - Vectors

    func test002UndoEntriesAreHiddenAndNameTheUndoer() throws {
        let original = Self.entry(at: Self.today(10, 31))
        let undo = Self.entry(at: Self.today(10, 35), actor: .user, agentId: "rooster-cli",
                              tool: "restore_notices", undoOf: original.id)
        var undone = original
        undone.undoneAt = undo.occurredAt
        undone.undoneBy = undo.id
        let rows = held([undo, undone]).rows(labels: cliLabels, filter: .all, search: "", locale: Self.locale)
        XCTAssertEqual(rows.map(\.id), [original.id])
        guard case .undone(let tooltip) = try XCTUnwrap(rows.first).trailing(calendar: Self.calendar) else {
            return XCTFail("not undone")
        }
        XCTAssertTrue(tooltip.hasPrefix("Undone by rooster CLI at "), tooltip)
    }

    func test003TimeTodayAndOlder() {
        let now = Self.today(12, 0)
        let recent = row(Self.entry(at: Self.today(10, 43)))
        XCTAssertEqual(recent.timeText(now: now, calendar: Self.calendar), "10:43")
        let older = row(Self.entry(at: Self.today(10, 43).addingTimeInterval(-3 * 86_400)))
        let expected = AgentActivityRowModel.dateTimeText(
            older.entry.occurredAt, calendar: Self.calendar, locale: Self.locale, style: .short)
        XCTAssertEqual(older.timeText(now: now, calendar: Self.calendar), expected)
        XCTAssertTrue(recent.fullTimeText(calendar: Self.calendar).contains("2026"))
        XCTAssertTrue(older.fullTimeText(calendar: Self.calendar).contains("2026"))
    }

    func test004ByCellAndActorFilter() {
        let agent = Self.entry(actor: .agent)
        let external = Self.entry(actor: .external, agentId: "mcp-client")
        let user = Self.entry(actor: .user, agentId: "rooster-cli")
        let rows = held([agent, external, user]).rows(labels: .standard, filter: .external, search: "")
        XCTAssertEqual(rows.map(\.id), [external.id])
        XCTAssertEqual(rows.first?.byText, "External")
        XCTAssertEqual(row(agent).byText, "Agent")
        XCTAssertEqual(row(user).byText, "You")
    }

    func test005SearchTrimsIgnoresCaseAndCombinesWithFilter() {
        let inSummary = Self.entry(actor: .agent, summary: "mute Slack")
        let inReason = Self.entry(actor: .external, agentId: "mcp-client", reason: "slack is noise")
        let inCaller = Self.entry(actor: .user, agentId: "slack-bot", summary: "snooze")
        let other = Self.entry(actor: .user, summary: "unrelated")
        let store = held([inSummary, inReason, inCaller, other])
        let all = store.rows(labels: .standard, filter: .all, search: "  SLACK ")
        XCTAssertEqual(Set(all.map(\.id)), [inSummary.id, inReason.id, inCaller.id])
        let you = store.rows(labels: .standard, filter: .you, search: "  SLACK ")
        XCTAssertEqual(you.map(\.id), [inCaller.id])
    }

    func test005SearchMatchesCallerLabelAndIsPlainText() {
        let entry = Self.entry(actor: .user, agentId: "rooster-cli", summary: "a.*b")
        XCTAssertTrue(row(entry, labels: cliLabels).matches(filter: .all, search: "ROOSTER cli"))
        XCTAssertTrue(row(entry).matches(filter: .all, search: "a.*"))
        XCTAssertFalse(row(entry).matches(filter: .all, search: "a.b"))
        XCTAssertTrue(row(Self.entry(summary: "café")).matches(filter: .all, search: "CAFE"))
    }

    func test006ApprovedByYouWithReason() {
        let entry = Self.entry(
            tool: "update_overrides", reason: "you asked for CI failures to be full screen",
            approval: ActivityApproval(requestId: "r1", outcome: .approved, answeredBy: "user"))
        XCTAssertEqual(row(entry).secondaryLine, "approved by you · “you asked for CI failures to be full screen”")
        XCTAssertEqual(row(entry).trailing(calendar: Self.calendar), .undo)
    }

    func test007ExternalCallerAndReason() {
        let entry = Self.entry(actor: .external, agentId: "mcp-client", reason: "user is presenting")
        XCTAssertEqual(row(entry).secondaryLine, "mcp-client · “user is presenting”")
    }

    func test008UserCallerLabel() {
        let entry = Self.entry(actor: .user, agentId: "rooster-cli")
        XCTAssertEqual(row(entry, labels: cliLabels).secondaryLine, "rooster CLI")
    }

    func test009OnArrivalAndReason() {
        let entry = Self.entry(reason: "CI failure on main", trigger: "notice")
        XCTAssertEqual(row(entry).secondaryLine, "on arrival · “CI failure on main”")
    }

    func test010NoPartsNoSecondLine() {
        XCTAssertNil(row(Self.entry(reason: nil)).secondaryLine)
        XCTAssertNil(row(Self.entry(reason: "")).secondaryLine)
    }

    func test011DeniedByYouShowsDash() {
        let entry = Self.entry(inverse: false,
                               approval: ActivityApproval(requestId: "r1", outcome: .denied, answeredBy: "user"))
        XCTAssertEqual(row(entry).secondaryLine, "denied by you")
        XCTAssertTrue(row(entry).isApprovalRefused)
        XCTAssertEqual(row(entry).trailing(calendar: Self.calendar), .none)
    }

    func test012Expired() {
        let entry = Self.entry(approval: ActivityApproval(requestId: "r1", outcome: .expired, answeredBy: nil))
        XCTAssertEqual(row(entry).secondaryLine, "expired")
        XCTAssertEqual(row(entry).trailing(calendar: Self.calendar), .none, "an expired call never ran")
    }

    func test012ApproverOtherThanUserReadsAsLabel() {
        let entry = Self.entry(approval: ActivityApproval(requestId: "r1", outcome: .approved,
                                                          answeredBy: "rooster-cli"))
        XCTAssertEqual(row(entry, labels: cliLabels).secondaryLine, "approved by rooster CLI")
    }

    func test013UndoUndoneAndDash() {
        let undoable = Self.entry()
        let undo = Self.entry(at: Self.today(10, 50), actor: .user, agentId: "rooster-cli")
        let undone = Self.entry(undoneAt: undo.occurredAt, undoneBy: undo.id)
        let fixed = Self.entry(inverse: false)
        XCTAssertEqual(row(undoable).trailing(calendar: Self.calendar), .undo)
        let when = AgentActivityRowModel.dateTimeText(undo.occurredAt, calendar: Self.calendar,
                                                      locale: Self.locale, style: .short)
        XCTAssertEqual(row(undone, undo: undo, labels: cliLabels).trailing(calendar: Self.calendar),
                       .undone(tooltip: "Undone by rooster CLI at \(when)"))
        XCTAssertEqual(row(fixed).trailing(calendar: Self.calendar), .none)
    }

    func test014UndoneWithoutHeldUndoer() {
        let undoneAt = Self.today(10, 50)
        let entry = Self.entry(undoneAt: undoneAt, undoneBy: UUID())
        let when = AgentActivityRowModel.dateTimeText(
            undoneAt, calendar: Self.calendar, locale: Self.locale, style: .short)
        XCTAssertEqual(row(entry).trailing(calendar: Self.calendar), .undone(tooltip: "Undone \(when)"))
    }

    func test017FeedDuringLoadAppliesAfterIt() {
        let listed = Self.entry(at: Self.today(10, 40))
        let arriving = Self.entry(at: Self.today(10, 45))
        var store = AgentActivityEntries()
        store.beginLoad()
        store.apply(ActivityFeedItem(kind: .recorded, entry: arriving))
        XCTAssertTrue(store.entries.isEmpty, "applied before the load finished")
        store.finishLoad([listed])
        XCTAssertEqual(store.entries.map(\.id), [arriving.id, listed.id])

        var undone = listed
        undone.undoneAt = Self.today(10, 50)
        store.apply(ActivityFeedItem(kind: .undone, entry: undone))
        let rows = store.rows(labels: .standard, filter: .all, search: "", locale: Self.locale)
        guard case .undone = rows.last?.trailing(calendar: Self.calendar) else { return XCTFail("not undone") }
        store.apply(ActivityFeedItem(kind: .undone, entry: Self.entry()))
        XCTAssertEqual(store.entries.count, 2, "an undone item for an entry not held is ignored")
    }

    func test017RecordedReplacesSameId() {
        var entry = Self.entry()
        var store = held([entry])
        entry.summary = "changed"
        store.apply(ActivityFeedItem(kind: .recorded, entry: entry))
        XCTAssertEqual(store.entries.map(\.summary), ["changed"])
    }

    func test018EmptyThenFilteredToNothing() {
        let empty = held([])
        XCTAssertEqual(empty.content(of: empty.rows(labels: .standard, filter: .all, search: "")), .empty)
        let agentOnly = held([Self.entry(actor: .agent)])
        let rows = agentOnly.rows(labels: .standard, filter: .you, search: "")
        XCTAssertEqual(agentOnly.content(of: rows), .noMatch)
        var failed = AgentActivityEntries()
        failed.beginLoad()
        failed.failLoad()
        XCTAssertEqual(failed.content(of: []), .unavailable)
    }

    func test020DefaultLabels() {
        let labels = AgentActivityLabels.standard
        XCTAssertEqual(labels.caller("mcp-client"), "mcp-client")
        XCTAssertEqual(labels.trigger("notice"), "on arrival")
        XCTAssertNil(labels.trigger("schedule"))
        XCTAssertEqual(labels.undoCaller, "Agent Activity")
        XCTAssertEqual(labels.unavailableText, "The agent isn't available.")
        XCTAssertNil(row(Self.entry(trigger: "schedule")).secondaryLine)
    }

    func testEntryWithNoActorShowsOnlyUnderAll() {
        let entry = Self.entry(actor: nil)
        XCTAssertEqual(row(entry).byText, "—")
        XCTAssertTrue(row(entry).matches(filter: .all, search: ""))
        for filter in [AgentActivityFilter.agent, .external, .you] {
            XCTAssertFalse(row(entry).matches(filter: filter, search: ""))
        }
    }

    func testRefusalTexts() {
        let cases: [(Int, String, String)] = [
            (409, "already_undone", "Already undone"), (409, "conflict", "Changed since — not undone"),
            (409, "not_invertible", "Can't be undone"), (404, "target_not_found", "The notice is gone"),
            (404, "not_found", "The notice is gone"), (500, "http_500", "boom")
        ]
        for (status, code, text) in cases {
            let error = AgentClientError(status: status, code: code, message: "boom")
            XCTAssertEqual(AgentActivityRowModel.refusalText(for: error), text, code)
        }
        XCTAssertTrue(AgentActivityRowModel.refusalNeedsReload(
            AgentClientError(status: 409, code: "conflict", message: "")))
        XCTAssertFalse(AgentActivityRowModel.refusalNeedsReload(
            AgentClientError(status: 409, code: "not_invertible", message: "")))
    }
}
