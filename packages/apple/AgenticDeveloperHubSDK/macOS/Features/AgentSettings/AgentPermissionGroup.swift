import Foundation
import AgenticDeveloperHubSDKAgents

/// One row of ``AgentPermissionsTableView``: a title a person decides by
/// ("Change global rules") and the tools it governs, in order.
///
/// Pure value logic, with no AppKit: ``resolve(_:reported:otherTitle:)`` turns a
/// host's groups into the rows to show for the tools a daemon reports, and
/// ``cell(toolDefaults:permissions:)`` works out what one permission set's cell
/// shows for the group (recipe `agent-permissions-table`).
public struct AgentPermissionGroup: Sendable, Equatable {
    public var title: String
    public var tools: [String]

    public init(title: String, tools: [String]) {
        self.title = title
        self.tools = tools
    }

    /// The rows to show, in `groups` order, then one last `otherTitle` group.
    ///
    /// - A group keeps only the tools in `reported`, in its own order; a group
    ///   left with none is dropped (an undo-only tool, which the daemon does not
    ///   report, never shows).
    /// - A tool named by more than one group stays in the first that names it.
    /// - A reported tool in no group goes into the `otherTitle` group, in the
    ///   order reported, which is present only when it holds a tool.
    public static func resolve(
        _ groups: [AgentPermissionGroup], reported: [String], otherTitle: String = AgentPermissionStrings.other
    ) -> [AgentPermissionGroup] {
        let reportedSet = Set(reported)
        var placed = Set<String>()
        var resolved: [AgentPermissionGroup] = []
        for group in groups {
            var tools: [String] = []
            for tool in group.tools where reportedSet.contains(tool) && !placed.contains(tool) {
                placed.insert(tool)
                tools.append(tool)
            }
            if !tools.isEmpty { resolved.append(AgentPermissionGroup(title: group.title, tools: tools)) }
        }
        var others: [String] = []
        for tool in reported where !placed.contains(tool) {
            placed.insert(tool)
            others.append(tool)
        }
        if !others.isEmpty { resolved.append(AgentPermissionGroup(title: otherTitle, tools: others)) }
        return resolved
    }

    /// What this group's cell shows in one permission set.
    ///
    /// - Parameters:
    ///   - toolDefaults: each reported tool's own default (`GET agent/tools`).
    ///   - permissions: the set's `[ToolPermissionInfo]`; nil, or a list that
    ///     omits a tool, counts that tool as its default permission.
    public func cell(
        toolDefaults: [String: ToolPermission], permissions: [ToolPermissionInfo]?
    ) -> AgentPermissionCell {
        var infos: [String: ToolPermissionInfo] = [:]
        for info in permissions ?? [] where infos[info.tool] == nil { infos[info.tool] = info }
        var effective: [ToolPermission] = []
        var defaults: [ToolPermission] = []
        for tool in tools {
            guard let fallback = toolDefaults[tool] ?? infos[tool]?.defaultPermission else { continue }
            defaults.append(fallback)
            effective.append(infos[tool]?.permission ?? fallback)
        }
        return AgentPermissionCell(permission: Self.shared(effective), defaultPermission: Self.shared(defaults))
    }

    private static func shared(_ values: [ToolPermission]) -> ToolPermission? {
        guard let first = values.first, values.allSatisfy({ $0 == first }) else { return nil }
        return first
    }
}

/// What one cell of the permissions table shows: the group's tools' shared
/// effective permission (nil when they differ: the cell reads `Mixed`) and
/// their shared default (nil when they differ: `Use each tool's default`).
public struct AgentPermissionCell: Sendable, Equatable {
    public var permission: ToolPermission?
    public var defaultPermission: ToolPermission?

    public init(permission: ToolPermission?, defaultPermission: ToolPermission?) {
        self.permission = permission
        self.defaultPermission = defaultPermission
    }

    public var isMixed: Bool { permission == nil }

    /// The cell's title: `Allow`, `Ask`, `Never` or `Mixed`.
    public var title: String {
        permission.map(AgentPermissionStrings.title(for:)) ?? AgentPermissionStrings.mixed
    }

    /// The menu item that clears the overrides: `Use default (<default>)`, or
    /// `Use each tool's default` when the tools' defaults differ.
    public var defaultItemTitle: String {
        AgentPermissionStrings.defaultItem(defaultPermission)
    }
}

/// The permissions table's strings (recipe `agent-permissions-table`,
/// Localization).
public enum AgentPermissionStrings {

    private final class BundleToken {}

    private static var bundle: Bundle { Bundle(for: BundleToken.self) }

    public static var heading: String {
        NSLocalizedString(
            "agent.permissions.heading", bundle: bundle, value: "What it may do",
            comment: "First column heading of the agent permissions table")
    }

    public static var mixed: String {
        NSLocalizedString(
            "agent.permissions.mixed", bundle: bundle, value: "Mixed",
            comment: "Permission cell whose tools differ")
    }

    public static var other: String {
        NSLocalizedString(
            "agent.permissions.other", bundle: bundle, value: "Other",
            comment: "Title of the group of tools in no group")
    }

    /// `Allow` for `auto`, `Ask` for `ask`, `Never` for `never`.
    public static func title(for permission: ToolPermission) -> String {
        switch permission {
        case .auto:
            return NSLocalizedString(
                "agent.permissions.allow", bundle: bundle, value: "Allow", comment: "Permission cell and menu item")
        case .ask:
            return NSLocalizedString(
                "agent.permissions.ask", bundle: bundle, value: "Ask", comment: "Permission cell and menu item")
        case .never:
            return NSLocalizedString(
                "agent.permissions.never", bundle: bundle, value: "Never", comment: "Permission cell and menu item")
        }
    }

    /// `Use default (<title>)`, or `Use each tool's default` for nil.
    public static func defaultItem(_ permission: ToolPermission?) -> String {
        guard let permission else {
            return NSLocalizedString(
                "agent.permissions.default.varies", bundle: bundle, value: "Use each tool's default",
                comment: "Menu item clearing the overrides when the tools' defaults differ")
        }
        let format = NSLocalizedString(
            "agent.permissions.default", bundle: bundle, value: "Use default (%@)",
            comment: "Menu item clearing the overrides; the argument is the default's title")
        return String(format: format, title(for: permission))
    }
}
