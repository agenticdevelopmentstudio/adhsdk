import Testing
import AppKit
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

@MainActor
@Suite(.serialized, .exclusiveAccess(to: .userSettings))
struct ThemeUITests {

    init() {
        UserSettings.shared = UserSettings(with: InMemorySettingsStorageProvider())
    }

    @Test("SwatchGridView builds and accepts colors")
    func swatchGrid() {
        let palette = SemanticPalette(theme: BuiltInThemes.dracula)
        let grid = ComposableSettings.SwatchGridView(colors: palette.ansiColors)
        grid.setColors(SemanticPalette(theme: BuiltInThemes.nord).ansiColors)
        #expect(!grid.subviews.isEmpty)
    }

    @Test("ThemePreviewView renders a theme")
    func preview() {
        let preview = ComposableSettings.ThemePreviewView(theme: BuiltInThemes.gruvboxDark)
        preview.show(BuiltInThemes.solarizedLight)
        #expect(!preview.subviews.isEmpty)
    }

    @Test("ThemePickerView builds")
    func picker() {
        let picker = ComposableSettings.ThemePickerView()
        #expect(!picker.subviews.isEmpty)
    }

    @Test("ThemeDetailPanelViewController builds a flipped, scrollable preview tab")
    func detailPanelScroll() {
        let store = ThemeStore()
        guard let theme = store.allThemes.first else { Issue.record("no themes"); return }
        let panel = ThemeDetailPanelViewController(
            theme: theme, store: store, onRowInvalidated: {})
        panel.loadViewIfNeeded()

        // The detail is a tab view now — Preview and Edit — so the scrolling
        // one is the Preview tab's own view, not the panel's root.
        let tabs = panel.view.subviews.compactMap { $0 as? NSTabView }.first
        let preview = tabs?.tabViewItems.first { $0.label == "Preview" }
        let scroll = preview?.view as? NSScrollView
        #expect(scroll != nil)
        // Content must pin to the TOP — the document view has to be flipped.
        #expect(scroll?.documentView?.isFlipped == true)
    }

    // MARK: - Accessibility identifiers

    @Test("the Preview and Edit tabs answer theme.tab.preview and theme.tab.edit")
    func detailTabsAreIdentified() {
        let store = ThemeStore()
        guard let theme = store.allThemes.first else { Issue.record("no themes"); return }
        let panel = ThemeDetailPanelViewController(theme: theme, store: store, onRowInvalidated: {})
        panel.loadViewIfNeeded()
        let tabs = panel.view.subviews.compactMap { $0 as? NSTabView }.first
        // A tab's button is the item itself, reached through AppKit's
        // attribute protocol; `AccessibilityIDTests.tabItemAnswersItsIdentifier`
        // pins that the item answers `AXIdentifier` with this value.
        let ids = tabs?.tabViewItems.map { ($0 as? AccessibilityIdentifiedTabViewItem)?.accessibilityIdentifierValue }
        #expect(ids == ["theme.tab.preview", "theme.tab.edit"])
    }

    @Test("every Edit topic's controls carry an identifier, wells and steppers included")
    func editTopicControlsAreIdentified() {
        let store = ThemeStore()
        // An editable copy and a locked built-in: a locked theme hides or
        // disables controls but must still tag them.
        let custom = store.duplicate(BuiltInThemes.solarizedDark)
        for theme in [custom, BuiltInThemes.solarizedDark] {
            let context = ThemeEditorContext(theme: theme, store: store)
            let topics: [ThemeTopicPanel] = [
                ThemeDetailsTopicPanel(context: context, onRenamed: { _ in }),
                ThemeColorsTopicPanel(context: context),
                ThemeProjectTopicPanel(context: context),
                ThemeTypographyTopicPanel(context: context),
                ThemeTerminalTopicPanel(context: context)
            ]
            for topic in topics {
                topic.loadViewIfNeeded()
                let controls = Self.descendants(of: topic.view).filter {
                    $0 is NSColorWell || $0 is NSStepper || $0 is NSSlider || $0 is NSPopUpButton
                }
                for control in controls {
                    #expect(!control.accessibilityIdentifier().isEmpty,
                            "\(topic.descriptor.title): \(type(of: control)) has no identifier")
                }
            }
        }
    }

    @Test("the Edit topics' named controls carry their identifiers")
    func editTopicIdentifiers() {
        let store = ThemeStore()
        let context = ThemeEditorContext(theme: BuiltInThemes.solarizedDark, store: store)
        func ids(_ topic: ThemeTopicPanel) -> Set<String> {
            topic.loadViewIfNeeded()
            return Set(Self.descendants(of: topic.view).map { $0.accessibilityIdentifier() })
        }

        let details = ids(ThemeDetailsTopicPanel(context: context, onRenamed: { _ in }))
        #expect(details.isSuperset(of: ["theme.details.name", "theme.details.style",
                                        "theme.details.attribution"]))

        let project = ids(ThemeProjectTopicPanel(context: context))
        #expect(project.isSuperset(of: ["theme.project.outline-active-pane",
                                        "theme.project.use-projects-settings",
                                        "theme.color.project.pane-backdrop",
                                        "theme.color.project.pane-outline"]))

        let typography = ids(ThemeTypographyTopicPanel(context: context))
        #expect(typography.contains("theme.typography.scale"))
        for role in TextRole.allCases {
            #expect(typography.isSuperset(of: ["theme.typography.size.\(role.rawValue)",
                                               "theme.typography.size-stepper.\(role.rawValue)",
                                               "theme.typography.weight.\(role.rawValue)"]))
        }

        let colors = ids(ThemeColorsTopicPanel(context: context))
        #expect(colors.contains("theme.color.window-background"))
        #expect(colors.contains("theme.color.accent"))

        let terminal = ids(ThemeTerminalTopicPanel(context: context))
        #expect(terminal.isSuperset(of: ["theme.color.terminal.foreground", "theme.color.terminal.ansi-0",
                                         "theme.terminal.padding.top",
                                         "theme.terminal.padding-stepper.top",
                                         "theme.terminal.font-size", "theme.terminal.cursor-shape",
                                         "theme.terminal.cursor-blink",
                                         "theme.terminal.use-terminal-settings"]))
    }

    @Test("the Edit topics' pop-ups carry labels, locked theme or not")
    func editTopicPopUpLabels() {
        // A built-in theme is locked, so its pop-ups are disabled: the case
        // where a pop-up shows no value to be read by.
        let context = ThemeEditorContext(theme: BuiltInThemes.solarizedDark, store: ThemeStore())
        func labels(_ topic: ThemeTopicPanel) -> [String: String] {
            topic.loadViewIfNeeded()
            var byID: [String: String] = [:]
            for view in Self.descendants(of: topic.view) where view is NSPopUpButton {
                byID[view.accessibilityIdentifier()] = view.accessibilityLabel() ?? ""
            }
            return byID
        }

        let details = labels(ThemeDetailsTopicPanel(context: context, onRenamed: { _ in }))
        #expect(details["theme.details.style"] == "Style")

        let typography = labels(ThemeTypographyTopicPanel(context: context))
        for role in TextRole.allCases {
            #expect(typography["theme.typography.weight.\(role.rawValue)"]
                    == "\(role.rawValue.capitalized) weight")
        }

        let terminal = labels(ThemeTerminalTopicPanel(context: context))
        #expect(terminal["theme.terminal.cursor-shape"] == "Cursor shape")
    }

    @Test("a stepper's arrows get their own identifiers and labels")
    func stepperArrowsAreIdentified() {
        let context = ThemeEditorContext(theme: BuiltInThemes.solarizedDark, store: ThemeStore())
        let typography = ThemeTypographyTopicPanel(context: context)
        typography.loadViewIfNeeded()
        let stepper = Self.descendants(of: typography.view).compactMap { $0 as? NSStepper }
            .first { $0.accessibilityIdentifier() == "theme.typography.size-stepper.body" }
        let arrows = (stepper?.cell?.accessibilityChildren() ?? []).compactMap { $0 as? NSAccessibilityProtocol }
        #expect(Set(arrows.map { $0.accessibilityIdentifier() }) == [
            "theme.typography.size-stepper.body.increment", "theme.typography.size-stepper.body.decrement"
        ])
        #expect(Set(arrows.compactMap { $0.accessibilityLabel() }) == ["Increase body size", "Decrease body size"])
    }

    private static func descendants(of view: NSView) -> [NSView] {
        view.subviews + view.subviews.flatMap { descendants(of: $0) }
    }

    /// applescript-read-write 1.9: the tab view's own tab buttons are AppKit's
    /// private elements, with no identifier to give them, so Preview / Edit is
    /// a segmented control an accessibility client can address.
    @Test("Preview and Edit are an identified segmented control that drives the tabs")
    func detailPanelTabsAreAddressable() throws {
        let store = ThemeStore()
        let theme = try #require(store.allThemes.first)
        let panel = ThemeDetailPanelViewController(theme: theme, store: store, onRowInvalidated: {})
        panel.loadViewIfNeeded()

        let control = try #require(panel.view.subviews.compactMap { $0 as? NSSegmentedControl }.first)
        let tabs = try #require(panel.view.subviews.compactMap { $0 as? NSTabView }.first)
        #expect(control.accessibilityIdentifier() == "settings.theme.tabs")
        #expect(control.segmentCount == 2)
        #expect(control.label(forSegment: 0) == "Preview")
        #expect(control.label(forSegment: 1) == "Edit")
        #expect(tabs.tabViewType == .noTabsNoBorder)

        // `sendAction` goes through `NSApp`, nil until something asks for it.
        _ = NSApplication.shared
        control.selectedSegment = 1
        _ = control.sendAction(control.action, to: control.target)
        #expect(tabs.selectedTabViewItem?.label == "Edit")

        tabs.selectTabViewItem(at: 0)
        #expect(control.selectedSegment == 0)
    }

    @Test("ThemeSettingsPanelViewController builds one panel per theme")
    func panel() {
        let panel = ThemeSettingsPanelViewController()
        #expect(panel.descriptor.title == "Theme")
        // Loading the view runs viewDidLoad, which populates one detail panel per
        // theme in the nested split.
        panel.loadViewIfNeeded()
        #expect(!panel.panels.isEmpty)
        #expect(panel.panels.count == ThemeStore().allThemes.count)
    }
}
