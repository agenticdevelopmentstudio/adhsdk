import AppKit
import Foundation
import Testing
import AgenticDeveloperHubSDKAgents
import AIPluginKit
@testable import AgenticDeveloperHubSDKMacOS

// The conformance vectors of recipe `agent-permissions-table`
// (agent-permissions-table-001 … -014), plus the model choice items.

private func tool(_ name: String, default permission: ToolPermission = .auto) -> AgentToolInfo {
    AgentToolInfo(
        name: name, description: "", inputSchemaJSON: "{}", permission: permission,
        defaultPermission: permission, mutating: false)
}

private func info(_ name: String, _ permission: ToolPermission, default fallback: ToolPermission = .auto)
    -> ToolPermissionInfo {
    ToolPermissionInfo(
        tool: name, permission: permission, defaultPermission: fallback, overridden: permission != fallback,
        mutating: false)
}

private let readNotices = AgentPermissionGroup(
    title: "Read notices", tools: ["list_notices", "get_notice", "notice_stats"])
private let globalRules = AgentPermissionGroup(
    title: "Change global rules", tools: ["update_style_set", "update_overrides", "set_ingest_denylist"])

@Suite("Agent permission group resolution")
struct AgentPermissionGroupResolveTests {

    @Test("001: a group lists only reported tools; an empty group is hidden")
    func reportedOnly() {
        let answer = AgentPermissionGroup(title: "Answer notices for you", tools: ["respond_to_notice"])
        let resolved = AgentPermissionGroup.resolve([readNotices, answer], reported: ["list_notices", "notice_stats"])
        #expect(resolved == [AgentPermissionGroup(title: "Read notices", tools: ["list_notices", "notice_stats"])])
    }

    @Test("002: a reported tool in no group goes to a last Other group")
    func other() {
        let resolved = AgentPermissionGroup.resolve([readNotices], reported: ["list_notices", "custom_tool"])
        #expect(resolved.map(\.title) == ["Read notices", "Other"])
        #expect(resolved.last?.tools == ["custom_tool"])
    }

    @Test("003: a tool named by two groups appears in the first only")
    func duplicates() {
        let first = AgentPermissionGroup(title: "Change one notice", tools: ["snooze", "hide"])
        let second = AgentPermissionGroup(title: "Hide things", tools: ["hide", "reshow"])
        let resolved = AgentPermissionGroup.resolve([first, second], reported: ["snooze", "hide", "reshow"])
        #expect(resolved[0].tools == ["snooze", "hide"])
        #expect(resolved[1].tools == ["reshow"])
    }

    @Test("004: an unreported (undo-only) tool is absent")
    func undoOnly() {
        let group = AgentPermissionGroup(title: "Change one notice", tools: ["snooze", "restore_notices"])
        let resolved = AgentPermissionGroup.resolve([group], reported: ["snooze"])
        #expect(resolved.flatMap(\.tools) == ["snooze"])
    }

    @Test("No reported tools: no groups")
    func empty() {
        #expect(AgentPermissionGroup.resolve([readNotices, globalRules], reported: []).isEmpty)
    }
}

@Suite("Agent permission cells")
struct AgentPermissionCellTests {

    private let defaults: [String: ToolPermission] = ["list_notices": .auto, "get_notice": .auto, "notice_stats": .auto]

    @Test("005: tools that agree show their permission")
    func uniform() {
        let cell = readNotices.cell(
            toolDefaults: defaults,
            permissions: [info("list_notices", .auto), info("get_notice", .auto), info("notice_stats", .auto)])
        #expect(cell.permission == .auto)
        #expect(cell.title == "Allow")
    }

    @Test("006: tools that differ read Mixed")
    func mixed() {
        let cell = readNotices.cell(
            toolDefaults: defaults,
            permissions: [info("list_notices", .auto), info("get_notice", .ask), info("notice_stats", .auto)])
        #expect(cell.isMixed)
        #expect(cell.title == "Mixed")
    }

    @Test("007: a shared default names itself")
    func sharedDefault() {
        let cell = readNotices.cell(toolDefaults: defaults, permissions: nil)
        #expect(cell.defaultItemTitle == "Use default (Allow)")
    }

    @Test("008: different defaults read Use each tool's default")
    func differentDefaults() {
        let cell = readNotices.cell(
            toolDefaults: ["list_notices": .auto, "get_notice": .ask, "notice_stats": .auto], permissions: nil)
        #expect(cell.defaultPermission == nil)
        #expect(cell.defaultItemTitle == "Use each tool's default")
    }

    @Test("011: a tool the set omits counts as its default")
    func missingFromSet() {
        let cell = readNotices.cell(
            toolDefaults: ["list_notices": .ask, "get_notice": .ask, "notice_stats": .ask],
            permissions: [info("list_notices", .ask, default: .ask), info("get_notice", .ask, default: .ask)])
        #expect(cell.permission == .ask)
    }
}

@MainActor
@Suite("Agent permissions table view")
struct AgentPermissionsTableViewTests {

    private let sets = [
        AgentPermissionsTableView.PermissionSet(id: "notifications", title: "Agent"),
        AgentPermissionsTableView.PermissionSet(id: "external", title: "External (MCP)")
    ]
    private let tools = ["list_notices", "get_notice", "notice_stats"].map { tool($0) }
        + ["update_style_set", "update_overrides", "set_ingest_denylist"].map { tool($0, default: .ask) }

    private func table(onChange: (@MainActor (String, [String], ToolPermission?) -> Void)? = nil)
        -> AgentPermissionsTableView {
        let view = AgentPermissionsTableView(sets: sets, groups: [readNotices, globalRules])
        view.onChange = onChange
        view.update(tools: tools, permissions: [:])
        return view
    }

    private func choose(_ title: String, in popUp: NSPopUpButton) {
        popUp.selectItem(withTitle: title)
        _ = popUp.sendAction(popUp.action, to: popUp.target)
    }

    @Test("A table in a window settles its layout with the tool names filling their column")
    func layoutSettles() async throws {
        let view = table()
        view.translatesAutoresizingMaskIntoConstraints = false
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 400),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let content = try #require(window.contentView)
        content.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            view.topAnchor.constraint(equalTo: content.topAnchor)
        ])
        // Before the fix this raised "more Update Constraints in Window passes
        // than there are views" (the tool names shrank on every pass).
        window.layoutIfNeeded()
        let names = try #require(firstWrappingLabel(in: view))
        let width = names.frame.width
        #expect(width > 100)
        // The wrapping widths are applied on the next turn, after the pass.
        // Suspend, so the main queue drains the widths' next-turn block
        // (a run loop spun inside this main-queue job would not).
        try await Task.sleep(for: .milliseconds(50))
        window.layoutIfNeeded()
        #expect(names.frame.width == width)
        #expect(abs(names.preferredMaxLayoutWidth - width.rounded(.down)) < 1)
    }

    @Test("016: each set's popups line up in one column under its heading, whatever the row's text")
    func columnsAlign() async throws {
        let view = table()
        view.translatesAutoresizingMaskIntoConstraints = false
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 400),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let content = try #require(window.contentView)
        content.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            view.topAnchor.constraint(equalTo: content.topAnchor)
        ])
        window.layoutIfNeeded()
        // Suspend, so the main queue drains the widths' next-turn block
        // (a run loop spun inside this main-queue job would not).
        try await Task.sleep(for: .milliseconds(50))
        window.layoutIfNeeded()
        for set in sets {
            let read = try #require(view.popUp(set: set.id, group: readNotices.title))
            let rules = try #require(view.popUp(set: set.id, group: globalRules.title))
            let readX = read.convert(read.bounds, to: view).minX
            let rulesX = rules.convert(rules.bounds, to: view).minX
            #expect(abs(readX - rulesX) < 0.5)
        }
        let external = try #require(view.popUp(set: "external", group: readNotices.title))
        // The last column sits at the trailing edge (inset 14), not after the text.
        #expect(abs(external.convert(external.bounds, to: view).maxX - (view.bounds.width - 14)) < 0.5)
    }

    private func firstWrappingLabel(in view: NSView) -> NSTextField? {
        for sub in view.subviews {
            if let field = sub as? NSTextField, field.stringValue == "list_notices, get_notice, notice_stats" {
                return field
            }
            if let found = firstWrappingLabel(in: sub) { return found }
        }
        return nil
    }

    @Test("006: a mixed cell has a disabled, selected first item Mixed")
    func mixedItem() throws {
        let view = table()
        view.update(tools: tools, permissions: [
            "external": [info("list_notices", .auto), info("get_notice", .ask), info("notice_stats", .auto)]
        ])
        let popUp = try #require(view.popUp(set: "external", group: "Read notices"))
        #expect(popUp.indexOfSelectedItem == 0)
        #expect(popUp.titleOfSelectedItem == "Mixed")
        #expect(popUp.item(at: 0)?.isEnabled == false)
        #expect(view.popUp(set: "notifications", group: "Read notices")?.itemTitles.contains("Mixed") == false)
    }

    @Test("007: items are Allow, Ask, Never, a separator, Use default (Allow)")
    func items() throws {
        let popUp = try #require(table().popUp(set: "notifications", group: "Read notices"))
        #expect(popUp.itemTitles == ["Allow", "Ask", "Never", "", "Use default (Allow)"])
        #expect(popUp.item(at: 3)?.isSeparatorItem == true)
        #expect(popUp.titleOfSelectedItem == "Allow")
    }

    @Test("009: choosing Never reports every tool of the group once")
    func chooseNever() throws {
        var calls: [(String, [String], ToolPermission?)] = []
        let view = table { calls.append(($0, $1, $2)) }
        choose("Never", in: try #require(view.popUp(set: "external", group: "Change global rules")))
        #expect(calls.count == 1)
        #expect(calls.first?.0 == "external")
        #expect(calls.first?.1 == ["update_style_set", "update_overrides", "set_ingest_denylist"])
        #expect(calls.first?.2 == .never)
    }

    @Test("010: choosing Use default reports nil")
    func chooseDefault() throws {
        var calls: [(String, [String], ToolPermission?)] = []
        let view = table { calls.append(($0, $1, $2)) }
        choose("Use default (Ask)", in: try #require(view.popUp(set: "notifications", group: "Change global rules")))
        #expect(calls.count == 1)
        #expect(calls.first?.0 == "notifications")
        #expect(calls.first?.2 == nil)
    }

    @Test("Choosing the value already shown still reports it")
    func chooseSame() throws {
        var count = 0
        let view = table { _, _, _ in count += 1 }
        choose("Allow", in: try #require(view.popUp(set: "notifications", group: "Read notices")))
        #expect(count == 1)
    }

    @Test("012: an update replaces the user's unconfirmed choice")
    func updateReplaces() throws {
        let view = table()
        choose("Never", in: try #require(view.popUp(set: "external", group: "Read notices")))
        view.update(tools: tools, permissions: [:])
        #expect(view.popUp(set: "external", group: "Read notices")?.titleOfSelectedItem == "Allow")
    }

    @Test("013: disabled disables every popup and dims the rows")
    func disabled() throws {
        let view = table()
        view.isEnabled = false
        for set in sets {
            for group in ["Read notices", "Change global rules"] {
                #expect(view.popUp(set: set.id, group: group)?.isEnabled == false)
            }
        }
        #expect(view.groupRows.count == 2)
        #expect(view.groupRows.allSatisfy { $0.alphaValue < 1 && !$0.isHidden })
    }

    @Test("014: headings, then a row per group with its tool names")
    func headingsAndRows() throws {
        let view = table()
        #expect(view.headingTitles == ["What it may do", "Agent", "External (MCP)"])
        #expect(view.resolvedGroups.map(\.title) == ["Read notices", "Change global rules"])
        let row = try #require(view.groupRows.first)
        #expect(row.accessibilityLabel() == "Read notices, list_notices, get_notice, notice_stats")
        let popUp = try #require(view.popUp(set: "external", group: "Read notices"))
        #expect(popUp.accessibilityLabel() == "Read notices, External (MCP)")
    }

    @Test("No reported tools: no rows")
    func noTools() {
        let view = table()
        view.update(tools: [], permissions: [:])
        #expect(view.groupRows.isEmpty)
    }
}

@Suite("Agent model choice items")
struct AgentModelChoiceTests {

    private func entry(_ name: String, roles: [String] = [], enabled: Bool = true) -> ModelEntry {
        ModelEntry(
            configuration: AIProviderConfiguration(name: name, pluginIdentifier: "p", templateId: "t"),
            roles: roles, enabled: enabled)
    }

    @Test("Roles with resolved names, a separator, then enabled entries")
    func items() {
        let opus = entry("Claude Opus 5.5", roles: ["smart"])
        let off = entry("Old", roles: ["fast"], enabled: false)
        let items = AgentModelChoice.items(entries: [opus, off], selection: nil, includesSameAsModelRole: false)
        #expect(items.map(\.title) == [
            "Default (Claude Opus 5.5)", "Fast (none)", "Local (none)", "Embedding (none)", "", "Claude Opus 5.5"
        ])
        #expect(items[4] == .separator)
        #expect(items[5].selector == .config(id: opus.id, model: nil))
    }

    @Test("Same as Model role comes first and stores nil")
    func sameAsModelRole() {
        let items = AgentModelChoice.items(entries: [], selection: nil, includesSameAsModelRole: true)
        #expect(items.first == .sameAsModelRole)
        #expect(items.first?.title == "Same as Model role")
        #expect(AgentModelChoice.index(of: nil, in: items) == 0)
        #expect(!items.contains(.separator))
    }

    @Test("A config selection matches its entry whatever the model override")
    func configSelection() {
        let opus = entry("Claude Opus 5.5")
        let selection = ModelSelector.config(id: opus.id, model: "claude-opus-5-5")
        let items = AgentModelChoice.items(entries: [opus], selection: selection, includesSameAsModelRole: false)
        #expect(AgentModelChoice.index(of: selection, in: items).map { items[$0].title } == "Claude Opus 5.5")
    }

    @Test("A removed entry shows as an unavailable item; an outside role is added")
    func unavailable() {
        let removed = AgentModelChoice.items(
            entries: [], selection: .config(id: UUID(), model: nil), includesSameAsModelRole: false)
        #expect(removed.last == .unavailable(title: "Removed model"))
        let cheap = AgentModelChoice.items(entries: [], selection: .role("cheap"), includesSameAsModelRole: false)
        #expect(AgentModelChoice.index(of: .role("cheap"), in: cheap).map { cheap[$0].title } == "cheap (none)")
    }
}
