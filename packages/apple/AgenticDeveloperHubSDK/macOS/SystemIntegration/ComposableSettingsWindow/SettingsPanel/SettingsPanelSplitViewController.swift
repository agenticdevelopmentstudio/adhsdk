import AppKit
import Foundation
import AgenticDeveloperHubSDKCore

extension ComposableSettings {

    /// Base class for every settings panel. One instance is hosted in the
    /// right-hand detail pane of a `SplitViewController`; the sidebar metadata
    /// lives on the panel itself via the open overrides below. The panel *is* the
    /// list item — no wrapper struct.
    @MainActor
    open class SettingsPanelSplitViewController: SplitViewController, ComposableSettingsPanel {

        /// This is what is user for the settings panel list
        public let descriptor: SettingsPanelDescriptor

        /// Reference prose for the detail pane's help drawer; `nil` means this
        /// panel offers none. Redeclared here for the same dispatch reason as on
        /// `SettingsPanelViewController` — see the note there.
        ///
        /// The help shown is the *outer* panel's: only the window's root split is
        /// given a help presenter, so a nested split hosts its own sub-panels but
        /// never its own drawer, and one panel's worth of help sits beside the
        /// whole topic list.
        open var helpContent: PanelHelp? { nil }

        /// The selected topic's help first — a topic list is a selection, and
        /// the reader is mostly asking about the topic — then this panel's own,
        /// minus any topic the selection already titled the same. The panel's
        /// help follows rather than yielding: a selection always exists, so help
        /// that only showed when the selection had none was never seen at all.
        open var effectiveHelpContent: PanelHelp? {
            let selected = effectiveHelp?.topics ?? []
            let titles = Set(selected.map(\.title))
            let own = (helpContent?.topics ?? []).filter { !titles.contains($0.title) }
            let topics = selected + own
            return topics.isEmpty ? nil : PanelHelp(topics: topics)
        }

        /// Nothing by default: a nested split is searched through the panels
        /// it hosts. Redeclared for the same dispatch reason as `helpContent`.
        open var searchKeywords: [String] { [] }

        public init(with descriptor: SettingsPanelDescriptor? = nil) {
            if let descriptor {
                self.descriptor = descriptor
            } else {
                self.descriptor = SettingsPanelDescriptor()
            }
            super.init()
            // A nested topic/detail panel titles its own sidebar with its panel
            // name by default (subclasses may override, e.g. Theme → "Themes").
            self.sidebarTitle = self.descriptor.title
            // The settings window's sidebar is a topic list too, and this list
            // sits beside it in the same window, so its rows are addressed under
            // the panel (`topic-list.themes.item.terminal`) rather than sharing
            // `topic-list.item.terminal` with the sidebar's Terminal topic.
            listViewController.itemAccessibilityPrefix = Self.listItemAccessibilityPrefix(for: self.descriptor)
        }

        /// The row identifier prefix of a nested panel's own topic list:
        /// `topic-list.<slug of the panel's title>.item.`, the same slug the
        /// panel's view carries in `settings.panel.<slug>`.
        public static func listItemAccessibilityPrefix(for descriptor: SettingsPanelDescriptor) -> String {
            TopicListViewController.itemAccessibilityPrefix(scope: descriptor.title)
        }

        public required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        /// A modest floor so the nested detail (the sub-panel content) can't be
        /// squeezed to a sliver. It stays below the outer detail's own floor, so it
        /// caps the inner content rather than compounding the window's minimum width.
        /// It grows with the text size, or at the largest sizes a sub-panel's
        /// form (a label, a field and a button to a row) is cut short at 200.
        open override var detailMinimumThickness: CGFloat {
            (200 * max(1, ThemeManager.shared?.textScale ?? 1)).rounded()
        }

        /// Nested topic lists are content-sized and unified to one width by the
        /// parent split, so switching between sibling panels never shifts the inner
        /// divider and every title stays fully disclosed.
        open override var contentSizedSidebar: Bool { true }
    }
}
