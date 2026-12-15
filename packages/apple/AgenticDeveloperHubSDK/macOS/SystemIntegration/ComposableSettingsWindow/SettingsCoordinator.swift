import AppKit
import OSLog
import AgenticDeveloperHubSDKCore

extension ComposableSettings {
    /// Owns the Whippet settings window and the gear-button bridge from the
    /// session-watcher panel. Whippet-local because the window is Whippet-local.
    @MainActor
    open class AppCoordinator: AppFeature {

        /// The windows scripts name (`open window`, `close window`, `list windows`).
        open override var scriptWindows: [ScriptWindow] {
            [.single("settings", controller: { [weak self] in self?.settingsWindow },
                     present: { [weak self] in self?.showWindow() })]
        }

        public let settingsWindow: ComposableSettings.SettingsWindow

        /// The sidebar's section titles, top to bottom. See `sortedForSidebar`.
        private let sectionOrder: [String]

        /// The sidebar row each section is shown as, by section title.
        private let sectionIcons: [String: NSImage]

        /// False keeps the panels in the order they were handed over,
        /// `addPanel` appending at the end. See `init`.
        private let sortsPanels: Bool

        /// Every panel handed over, before sections are folded into topic lists.
        private var panels: [any ComposableSettingsPanel]

        /// One topic per section, kept across `addPanel` so the row a reader
        /// is on survives a panel arriving late.
        /// Keyed by `topicKey`, so two headings can each hold a topic of the same name.
        private var sectionTopics: [String: SectionTopicsPanel] = [:]

        /// Puts the panels into the sidebar's topics, when the app's layout is
        /// not this coordinator's own (`ApplicationSuiteMembership`'s suite
        /// layout); nil: sections in `sectionOrder`, alphabetical within each.
        public typealias Arrangement = @MainActor ([any ComposableSettingsPanel]) -> [any ComposableSettingsPanel]
        private let arrangement: Arrangement?

        /// The ids this feature's actions answer to.
        public enum CommandID {
            public static let showSettings = "settings.action.showSettings"
        }

        /// - Parameter sectionOrder: The order of the sidebar's sections, by the
        ///   titles panels carry in `descriptor.section`. Empty (the default)
        ///   leaves one alphabetical list for apps whose panels have no sections.
        /// - Parameter sectionIcons: The icon of each section's sidebar row, by
        ///   section title. A section left out takes its first panel's icon.
        /// - Parameter sortsPanels: True (the default) sorts the sidebar as
        ///   `sortedForSidebar` says. False lists the panels in the order they
        ///   are handed over, then each `addPanel` after them, for an app whose
        ///   panel order is meaning (ADWeb's settings follow Safari's); a
        ///   section is still shown as one topic, where its first panel is.
        /// - Parameter commandRegistry: See `ProjectsCoordinator.init` —
        ///   required, so a dropped registry is a compile error rather than a
        ///   palette that silently lost this feature.
        public init(
            windowTitle: String = "Settings",
            settingsPanels: [any ComposableSettingsPanel],
            sectionOrder: [String] = [],
            sectionIcons: [String: NSImage] = [:],
            sortsPanels: Bool = true,
            arrangement: Arrangement? = nil,
            commandRegistry registry: CommandRegistry
        ) {
            let settingsWindow = ComposableSettings.SettingsWindow()
            settingsWindow.windowTitle = windowTitle
            // The topics arrive already in the order `sortedForSidebar` gives
            // them, sections included; an alphabetical pass on top would mix the
            // sections in among the unsectioned panels.
            settingsWindow.viewController?.sortsPanelsByTitle = false
            self.sectionOrder = sectionOrder
            self.sectionIcons = sectionIcons
            self.sortsPanels = sortsPanels
            self.arrangement = arrangement
            self.panels = settingsPanels

            settingsWindow.windowSpec = WindowSpec(
                defaultSize: NSSize(width: 720, height: 480),
                minSize: NSSize(width: 550, height: 420),
                defaultPosition: .center,
                persistsFrame: true
            )

            self.settingsWindow = settingsWindow
            super.init()
            publishTopics()

            registry.register(AppCommand(
                id: CommandID.showSettings,
                title: "Settings…",
                category: "Settings",
                run: { [weak self] in self?.showWindow() }
            ))

            self.menuContributions = [
                MenuContribution(
                    slot: .app,
                    title: "Settings…",
                    commandID: CommandID.showSettings,
                    registry: registry,
                    order: 10,
                    key: ","
                )
            ]

            self.scriptingKeys = [ScriptingKey.settingsVisible, ScriptingKey.currentTheme]
        }

        open override func registerScripting(with router: ScriptingRouter) {
            registerSettingsScripting(with: router)
        }

        /// Builds every panel a script may see, with the scripting catalog
        /// listening, so its settings become `setting` elements. A privacy
        /// panel (`UnscriptableSettingsPanel`) is never built here.
        func loadPanelsForScripting() {
            for panel in panels { loadForScripting(panel) }
        }

        private func loadForScripting(_ panel: any ComposableSettingsPanel) {
            guard !(panel is UnscriptableSettingsPanel) else { return }
            SettingsScriptingCatalog.shared.capture {
                // A section's panels are handed over before its view exists.
                if let container = panel as? any SettingsPanelContainer {
                    container.containedPanels.forEach(loadForScripting)
                    return
                }
                _ = panel.view
                // A nested split fills `panels` as its view loads.
                if let split = panel as? SplitViewController {
                    split.panels.forEach(loadForScripting)
                }
            }
        }

        /// Whether the scripting catalog has built the panels, so a panel added
        /// later must be built into it at once (see `addPanel`).
        private var scriptingCatalogPrepared = false

        /// Builds every scriptable panel with the catalog listening before the
        /// window can build any of them itself. The catalog learns a panel's
        /// settings only from the reads its view makes while loading, and a view
        /// loads once: a panel the user opened before any script asked would
        /// otherwise read its settings unheard, and its settings would be missing
        /// from `every setting` for the rest of the run. Building the panels a
        /// little early, once, is the price of a catalog that is always whole.
        private func prepareScriptingCatalog() {
            let catalog = SettingsScriptingCatalog.shared
            guard catalog.loader != nil else { return }
            catalog.loadIfNeeded()
            scriptingCatalogPrepared = true
        }

        public func showWindow() {
            prepareScriptingCatalog()
            NSApp.activateUnlessQuiet()
            settingsWindow.showWindow()
        }

        /// Shows the window at `panel`, a panel handed over unsectioned (its
        /// own sidebar row): a menu item that names one place in the
        /// settings, such as a browser's Developer Settings….
        public func showWindow(at panel: any ComposableSettingsPanel) {
            showWindow()
            settingsWindow.viewController?.selectPanel(panel)
        }

        /// Append a panel to the settings sidebar after construction. Used for
        /// panels whose dependencies (plugin managers, coordinators) aren't
        /// available when `SettingsCoordinator` is built.
        public func addPanel(_ panel: any ComposableSettingsPanel) {
            panels.append(panel)
            publishTopics()
            // Once the window may be showing, the user can open the new panel
            // before any script asks, so it is built into the catalog now, for
            // the reason `prepareScriptingCatalog` gives.
            if scriptingCatalogPrepared {
                loadForScripting(panel)
            } else {
                SettingsScriptingCatalog.shared.needsLoad = true
            }
        }

        /// Hands the window its sidebar: each unsectioned panel as a topic of
        /// its own, and each section as one topic whose list is its panels.
        private func publishTopics() {
            if let arrangement {
                settingsWindow.settingPanels = arrangement(panels)
                return
            }
            var topics: [any ComposableSettingsPanel] = []
            var members: [String: [any ComposableSettingsPanel]] = [:]
            let ordered = sortsPanels ? Self.sortedForSidebar(panels, sectionOrder: sectionOrder) : panels
            for panel in ordered {
                guard let section = panel.descriptor.section else {
                    topics.append(panel)
                    continue
                }
                let heading = panel.descriptor.heading
                let key = Self.topicKey(heading: heading, section: section)
                if members[key] == nil {
                    let topic = sectionTopics[key]
                        ?? SectionTopicsPanel(section: section, icon: sectionIcons[section] ?? panel.descriptor.icon)
                    topic.descriptor.heading = heading
                    sectionTopics[key] = topic
                    topics.append(topic)
                }
                members[key, default: []].append(panel)
            }
            sectionTopics = sectionTopics.filter { members[$0.key] != nil }
            for (key, topic) in sectionTopics {
                topic.setSectionPanels(members[key] ?? [])
            }
            settingsWindow.settingPanels = topics
        }

        /// The sidebar is grouped by section and alphabetical within each one, so a
        /// panel added late lands where its section and name say rather than at the
        /// bottom. Unsectioned panels come first, then the sections in
        /// `sectionOrder`, then any section that list does not name, alphabetically
        /// — a panel is never dropped for carrying a title nobody listed. The list
        /// builds one sidebar section per run of equal titles, so this sort is what
        /// keeps each section in one piece.
        ///
        /// Sorting lives here and not in `SplitViewController` because that class
        /// also backs *nested* topic lists (a theme's Details/Colors/Typography),
        /// where authored order is meaning.
        static func sortedForSidebar(
            _ panels: [any ComposableSettingsPanel],
            sectionOrder: [String]
        ) -> [any ComposableSettingsPanel] {
            func rank(_ section: String?) -> (Int, String) {
                guard let section else { return (0, "") }
                if let index = sectionOrder.firstIndex(of: section) { return (1 + index, "") }
                return (1 + sectionOrder.count, section)
            }
            // Within a heading, topics by name and a topic's panels by title, each
            // with "General" first: the general settings of a thing come before
            // its particulars.
            func before(_ lhs: String, _ rhs: String) -> Bool? {
                if lhs == rhs { return nil }
                if lhs == generalTitle { return true }
                if rhs == generalTitle { return false }
                return lhs.localizedStandardCompare(rhs) == .orderedAscending
            }
            return panels.sorted {
                let lhs = rank($0.descriptor.heading ?? $0.descriptor.section)
                let rhs = rank($1.descriptor.heading ?? $1.descriptor.section)
                if lhs.0 != rhs.0 { return lhs.0 < rhs.0 }
                if lhs.1 != rhs.1 { return lhs.1.localizedStandardCompare(rhs.1) == .orderedAscending }
                let lhsTopic = $0.descriptor.section ?? $0.descriptor.title
                let rhsTopic = $1.descriptor.section ?? $1.descriptor.title
                if let order = before(lhsTopic, rhsTopic) { return order }
                return before($0.descriptor.title, $1.descriptor.title) ?? false
            }
        }

        /// The title sorted first wherever it appears.
        static let generalTitle = "General"

        static func topicKey(heading: String?, section: String) -> String {
            "\(heading ?? "")\u{1F}\(section)"
        }

        public override func value(forScriptingKey key: String) -> Any? {
            switch key {
            case ScriptingKey.settingsVisible: return settingsWindow.isVisible
            case ScriptingKey.currentTheme: return scriptingCurrentTheme
            default: return nil
            }
        }

        public override func setValue(_ value: Any?, forScriptingKey key: String) {
            switch key {
            case ScriptingKey.currentTheme:
                setScriptingCurrentTheme(value)
            case ScriptingKey.settingsVisible:
                if (value as? Bool) == true {
                    prepareScriptingCatalog()
                    settingsWindow.showWindow()
                } else {
                    settingsWindow.dismiss()
                }
            default:
                break
            }
        }
    }

}
