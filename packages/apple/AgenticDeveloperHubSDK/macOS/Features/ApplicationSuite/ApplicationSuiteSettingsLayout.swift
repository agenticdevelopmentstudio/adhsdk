import AgenticDeveloperHubSDKCore
import AppKit

/// The settings window every app of a suite shows, the same in each: a
/// System heading, then an Appearance heading, each holding the suite's
/// listed panels in a fixed order, then the app's own panels.
///
/// | Heading | Listed panels, in order |
/// |---|---|
/// | System | General, Accounts, AI Providers, Daemon (with a daemon), Keyboard Shortcuts, Permissions, Secrets |
/// | Appearance | General, Spacing, Themes |
///
/// An app's own panel filed under System or Appearance comes after that
/// heading's listed panels; one filed under a heading of the app's own comes
/// after both, under that heading as the app spells it, the headings in the
/// order the app gives and then alphabetically. Within a heading the app's
/// own topics are alphabetical, General first; a panel naming a section is a
/// row of that section's topic. A listed panel is never replaced or moved by
/// an own panel of the same title.
///
/// The host and every helper build their window from this, so their System
/// and Appearance lists are the same (`ApplicationSuiteAppDelegate`).
@MainActor
public struct ApplicationSuiteSettingsLayout {

    /// The first heading.
    public nonisolated static let systemHeading = "System"

    /// The second heading.
    public nonisolated static let appearanceHeading = "Appearance"

    /// One of the suite's listed panels.
    public enum ListedPanel: String, CaseIterable, Sendable {
        case general
        case accounts
        case aiProviders
        case daemon
        case keyboardShortcuts
        case permissions
        case secrets
        case appearanceGeneral
        case spacing
        case themes

        /// Its title in the sidebar.
        public var title: String {
            switch self {
            case .general, .appearanceGeneral: "General"
            case .accounts: "Accounts"
            case .aiProviders: "AI Providers"
            case .daemon: ApplicationSuiteDaemonSettingsPanel.title
            case .keyboardShortcuts: "Keyboard Shortcuts"
            case .permissions: "Permissions"
            case .secrets: "Secrets"
            case .spacing: "Spacing"
            case .themes: "Themes"
            }
        }

        /// The heading it is listed under.
        public var heading: String {
            switch self {
            case .appearanceGeneral, .spacing, .themes: ApplicationSuiteSettingsLayout.appearanceHeading
            default: ApplicationSuiteSettingsLayout.systemHeading
            }
        }
    }

    /// The suite.
    public let definition: ApplicationSuiteDefinition

    /// The app the window is for.
    public let appName: String

    public init(definition: ApplicationSuiteDefinition, appName: String) {
        self.definition = definition
        self.appName = appName
    }

    /// The heading a helper's own feature panels go under, after System and
    /// Appearance (ADTerminal's Terminal, ADWeb's Web Browser, ADEmail's
    /// Integrations).
    public nonisolated static let featuresHeading = "Features"

    /// Files `panel` as a topic of its own under `heading`, titled `title`
    /// when one is given, and hands it back, so an app's own panel is filed
    /// where it is built.
    @MainActor
    public static func own<Panel: ComposableSettingsPanel>(
        _ panel: Panel, under heading: String = featuresHeading, titled title: String? = nil
    ) -> Panel {
        if let title { panel.descriptor.title = title }
        panel.descriptor.heading = heading
        panel.descriptor.section = nil
        return panel
    }

    /// The listed panels of this suite, in order: Daemon only when the
    /// suite has a daemon.
    public var listedPanels: [ListedPanel] {
        ListedPanel.allCases.filter { $0 != .daemon || definition.daemon != nil }
    }

    /// The System heading's listed titles, in order.
    public var systemTitles: [String] {
        listedPanels.filter { $0.heading == Self.systemHeading }.map(\.title)
    }

    /// The Appearance heading's listed titles, in order.
    public var appearanceTitles: [String] {
        listedPanels.filter { $0.heading == Self.appearanceHeading }.map(\.title)
    }

    /// The window's topics, top to bottom, each carrying its heading: the
    /// listed panels (titled and filed by the layout) and then the app's own.
    ///
    /// - Parameters:
    ///   - listed: the panel for each of ``listedPanels``; one missing is
    ///     left out.
    ///   - own: the app's own panels, each with the heading (and section) it
    ///     is filed under; one with no heading is filed under the app's name.
    ///   - ownHeadingOrder: the order of the app's own headings.
    public func arrange(
        listed: [ListedPanel: any ComposableSettingsPanel],
        own: [any ComposableSettingsPanel],
        ownHeadingOrder: [String] = []
    ) -> [any ComposableSettingsPanel] {
        for (kind, panel) in listed {
            panel.descriptor.title = kind.title
            panel.descriptor.heading = kind.heading
            panel.descriptor.section = nil
        }
        for panel in own where panel.descriptor.heading == nil {
            panel.descriptor.heading = appName
        }
        let fixed = [Self.systemHeading, Self.appearanceHeading]
        let ownHeadings = Set(own.compactMap(\.descriptor.heading)).subtracting(fixed)
        let ordered = ownHeadingOrder.filter { ownHeadings.contains($0) }
        let rest = ownHeadings.subtracting(ordered)
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        var topics: [any ComposableSettingsPanel] = []
        for heading in fixed + ordered + rest {
            topics += listedPanels.filter { $0.heading == heading }.compactMap { listed[$0] }
            topics += Self.ownTopics(own.filter { $0.descriptor.heading == heading }, heading: heading)
        }
        return topics
    }

    /// The headings of `topics` and the titles under each, in order: what the
    /// sidebar shows.
    public static func sidebar(_ topics: [any ComposableSettingsPanel]) -> [(heading: String, titles: [String])] {
        var rows: [(heading: String, titles: [String])] = []
        for topic in topics {
            let heading = topic.descriptor.heading ?? ""
            if rows.last?.heading == heading {
                rows[rows.count - 1].titles.append(topic.descriptor.title)
            } else {
                rows.append((heading, [topic.descriptor.title]))
            }
        }
        return rows
    }

    /// The titles under `heading` in `topics`, in order.
    public static func titles(under heading: String, in topics: [any ComposableSettingsPanel]) -> [String] {
        sidebar(topics).first { $0.heading == heading }?.titles ?? []
    }

    /// An own heading's topics: each unsectioned panel a topic of its own,
    /// each section one topic listing its panels, alphabetical with General
    /// first.
    private static func ownTopics(
        _ panels: [any ComposableSettingsPanel], heading: String
    ) -> [any ComposableSettingsPanel] {
        var topics: [any ComposableSettingsPanel] = []
        var sections: [String: ComposableSettings.SectionTopicsPanel] = [:]
        var members: [String: [any ComposableSettingsPanel]] = [:]
        for panel in panels {
            guard let section = panel.descriptor.section else {
                topics.append(panel)
                continue
            }
            if sections[section] == nil {
                let topic = ComposableSettings.SectionTopicsPanel(section: section, icon: panel.descriptor.icon)
                topic.descriptor.heading = heading
                sections[section] = topic
                topics.append(topic)
            }
            members[section, default: []].append(panel)
        }
        for (section, topic) in sections {
            topic.setSectionPanels(sortedByTitle(members[section] ?? []))
        }
        return sortedByTitle(topics)
    }

    private static func sortedByTitle(_ panels: [any ComposableSettingsPanel]) -> [any ComposableSettingsPanel] {
        let general = ListedPanel.general.title
        return panels.sorted {
            let lhs = $0.descriptor.title, rhs = $1.descriptor.title
            if lhs == general, rhs != general { return true }
            if rhs == general { return false }
            return lhs.localizedStandardCompare(rhs) == .orderedAscending
        }
    }
}
