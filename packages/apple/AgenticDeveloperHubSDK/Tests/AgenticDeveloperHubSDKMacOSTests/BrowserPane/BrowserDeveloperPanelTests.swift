import AppKit
import XCTest
import WebKit
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// The Developer topic, the top-level browser panels and a typed
/// `javascript:` address (browser-settings recipe: `developer-mode`,
/// `developer-groups`, `developer-deferred-items`,
/// `javascript-from-address-bar`, `add-temporary-extension`,
/// `top-level-topics`; ADKitchen contract adweb-fixes-and-developer-mode,
/// criteria 3.1 and 3.2). Asserted through the panels' views and the store,
/// never pixels.
@MainActor
final class BrowserDeveloperPanelTests: XCTestCase {

    // MARK: - Fixtures

    private func makeSettings() -> SettingsStore {
        UserSettings(
            with: InMemorySettingsStorageProvider(),
            secureSettingsProvider: InMemorySecureSettingsStorageProvider()
        )
    }

    private func makePanels(settings: SettingsStore) -> BrowserTopLevelSettingsPanels {
        BrowserTopLevelSettingsPanels(
            history: nil, siteData: BrowserSiteData(dataStore: .nonPersistent()), settings: settings)
    }

    private func developerView(_ panels: BrowserTopLevelSettingsPanels) -> NSView {
        panels.developer.view
    }

    /// Every control under `view` with an accessibility identifier, top to
    /// bottom as the view tree holds them.
    private func controls(in view: NSView) -> [NSControl] {
        view.subviews.flatMap { subview -> [NSControl] in
            var found: [NSControl] = []
            if let control = subview as? NSControl, !control.accessibilityIdentifier().isEmpty {
                found.append(control)
            }
            return found + controls(in: subview)
        }
    }

    private func control(_ identifier: String, in view: NSView) throws -> NSControl {
        try XCTUnwrap(controls(in: view).first { $0.accessibilityIdentifier() == identifier }, identifier)
    }

    private func groupTitles(in view: NSView) -> [String] {
        view.subviews.flatMap { subview -> [String] in
            if let group = subview as? ComposableSettings.GroupView { return [group.title ?? ""] }
            return groupTitles(in: subview)
        }
    }

    private static let deferredSlugs = [
        "remote-automation", "javascript-from-apple-events", "disable-site-quirks",
        "disable-local-file-restrictions", "disable-cross-origin-restrictions",
        "itp-debug", "pcm-debug", "allow-unsigned-extensions"
    ]

    // MARK: - Top-level panels (3.1)

    /// 3.1.1, 3.1.3: the leading panels in order, then Developer and Reset,
    /// and nothing titled Web Browser.
    func test_topLevelPanelOrder() {
        let panels = makePanels(settings: makeSettings())
        var expected = ["General", "Behavior", "Appearance", "Privacy and Security", "Downloads"]
        if #available(macOS 15.4, *), SafariExtensionSupport.isAvailable { expected.append("Extensions") }
        XCTAssertEqual(panels.leading.map(\.descriptor.title), expected)
        XCTAssertEqual(panels.developer.descriptor.title, "Developer")
        XCTAssertEqual(panels.reset.descriptor.title, "Reset")
        let all = panels.leading + [panels.developer, panels.reset]
        XCTAssertFalse(all.contains { $0.descriptor.title == "Web Browser" })
    }

    /// 3.1.6-3.1.13: a moved panel shows the identifiers the container's topic
    /// of the same title shows.
    func test_movedPanelsKeepTheirIdentifiers() {
        let settings = makeSettings()
        let container = BrowserSettingsPanelViewController(
            history: nil, siteData: BrowserSiteData(dataStore: .nonPersistent()), settings: settings)
        _ = container.view
        let panels = makePanels(settings: settings)
        for moved in panels.leading + [panels.reset] {
            guard let topic = container.panels.first(where: { $0.descriptor.title == moved.descriptor.title })
            else { XCTFail("no topic \(moved.descriptor.title)"); continue }
            let before = controls(in: topic.view).map { $0.accessibilityIdentifier() }
            let after = controls(in: moved.view).map { $0.accessibilityIdentifier() }
            XCTAssertEqual(after, before, moved.descriptor.title)
        }
    }

    /// 3.1.15: the user agent picker is in General.
    func test_userAgentPickerIsInGeneral() throws {
        let panels = makePanels(settings: makeSettings())
        let general = try XCTUnwrap(panels.leading.first { $0.descriptor.title == "General" })
        XCTAssertNoThrow(try control("settings.browser.user-agent.choice", in: general.view))
    }

    /// With no choice stored, the picker follows the custom text: clearing it
    /// moves the picker off Custom, where the choice in use now is.
    func test_userAgentPickerFollowsTheCustomTextWithNoChoiceStored() throws {
        let settings = makeSettings()
        settings.set("Old/1", for: UserSettings.browserCustomUserAgent)
        let panels = makePanels(settings: settings)
        let general = try XCTUnwrap(panels.leading.first { $0.descriptor.title == "General" })
        let control = try control("settings.browser.user-agent.choice", in: general.view)
        let picker = try XCTUnwrap(control as? NSPopUpButton)
        XCTAssertEqual(picker.titleOfSelectedItem, "Custom")
        settings.set("", for: UserSettings.browserCustomUserAgent)
        // The panel hears the store through `receive(on: .main)`.
        pumpMainQueueUntilDrained()
        XCTAssertEqual(BrowserUserAgent.choice(in: settings), .safari)
        XCTAssertEqual(picker.indexOfSelectedItem, 0)
        XCTAssertEqual(picker.titleOfSelectedItem, "Safari")
    }

    /// 3.2.11: no Allow Web Inspector anywhere, in either form.
    func test_noAllowWebInspector() {
        let settings = makeSettings()
        let panels = makePanels(settings: settings)
        for panel in panels.leading + [panels.developer, panels.reset] {
            let titles = controls(in: panel.view).compactMap { $0.accessibilityLabel() ?? ($0 as? NSButton)?.title }
            XCTAssertFalse(titles.contains("Allow Web Inspector"), panel.descriptor.title)
            let inspector = "settings.browser.safari.inspector"
            XCTAssertFalse(controls(in: panel.view).contains { $0.accessibilityIdentifier() == inspector })
        }
        let container = BrowserSettingsPanelViewController(
            history: nil, siteData: BrowserSiteData(dataStore: .nonPersistent()), settings: settings)
        _ = container.view
        for topic in container.panels {
            let titles = controls(in: topic.view).compactMap { $0.accessibilityLabel() ?? ($0 as? NSButton)?.title }
            XCTAssertFalse(titles.contains("Allow Web Inspector"), topic.descriptor.title)
        }
    }

    /// 3.1.17: search still finds the moved controls under their panels.
    func test_searchKeywords() {
        let panels = makePanels(settings: makeSettings())
        XCTAssertTrue(panels.developer.searchKeywords.contains("Developer Mode"))
        XCTAssertTrue(panels.developer.searchKeywords.contains("Web Inspector"))
        let general = panels.leading.first { $0.descriptor.title == "General" }
        XCTAssertFalse(general?.searchKeywords.contains("Allow Web Inspector") ?? true)
    }

    /// The coordinator keeps an app's authored order when asked to.
    func test_coordinatorKeepsAuthoredOrder() {
        let panels = makePanels(settings: makeSettings())
        let coordinator = ComposableSettings.AppCoordinator(
            settingsPanels: panels.leading, sortsPanels: false, commandRegistry: CommandRegistry())
        coordinator.addPanel(panels.developer)
        coordinator.addPanel(panels.reset)
        let titles = coordinator.settingsWindow.settingPanels.map(\.descriptor.title)
        XCTAssertEqual(Array(titles.suffix(2)), ["Developer", "Reset"])
        XCTAssertEqual(titles.first, "General")
    }

    // MARK: - Developer Mode (3.2 a-d)

    /// 3.2.1-3.2.3: a checkbox, `settings.developer.mode`, off, first.
    func test_developerModeIsFirstAndOff() throws {
        let panels = makePanels(settings: makeSettings())
        let view = developerView(panels)
        let first = try XCTUnwrap(controls(in: view).first)
        XCTAssertEqual(first.accessibilityIdentifier(), "settings.developer.mode")
        let box = try XCTUnwrap(first as? NSSwitch)
        XCTAssertEqual(box.accessibilityLabel(), "Developer Mode")
        XCTAssertEqual(box.state, .off)
        XCTAssertTrue(box.isEnabled)
    }

    /// 3.2.8 and 3.2.9: the key Allow Web Inspector wrote.
    func test_developerModeReadsTheInspectorKey() throws {
        let settings = makeSettings()
        settings.set(true, for: UserSettings.browserWebInspectorEnabled)
        let box = try XCTUnwrap(
            try control("settings.developer.mode", in: developerView(makePanels(settings: settings))) as? NSSwitch)
        XCTAssertEqual(box.state, .on)
        XCTAssertEqual(UserSettings.browserWebInspectorEnabled.name, "browser.web_inspector_enabled")
    }

    /// 3.2.4, 3.2.5: the box writes the key a Safari pane's web view follows.
    func test_developerModeWritesTheKey() throws {
        let settings = makeSettings()
        let panels = makePanels(settings: settings)
        // The panel registers its rows when its view loads.
        _ = developerView(panels)
        let row = try XCTUnwrap(panels.binding.rows(named: UserSettings.browserWebInspectorEnabled.name).first)
        let model = try XCTUnwrap(row.model as? ComposableSettings.ViewModel<Bool>)
        model.settingObserver.value = true
        XCTAssertTrue(settings.get(UserSettings.browserWebInspectorEnabled))
        model.settingObserver.value = false
        XCTAssertFalse(settings.get(UserSettings.browserWebInspectorEnabled))
    }

    // MARK: - Groups and items (3.2 e, h, i)

    /// 3.2.12-3.2.18 and 3.2.43-3.2.44: groups, items, order, identifiers.
    func test_groupsAndItemsInOrder() {
        let view = developerView(makePanels(settings: makeSettings()))
        XCTAssertEqual(
            groupTitles(in: view).filter { !$0.isEmpty },
            ["Automation", "Compatibility", "Security", "Privacy", "Extensions"])
        let identifiers = controls(in: view).map { $0.accessibilityIdentifier() }
        XCTAssertEqual(identifiers, [
            "settings.developer.mode",
            "settings.developer.remote-automation",
            "settings.developer.javascript-from-smart-search",
            "settings.developer.javascript-from-apple-events",
            "settings.developer.disable-site-quirks",
            "settings.developer.disable-local-file-restrictions",
            "settings.developer.disable-cross-origin-restrictions",
            "settings.developer.itp-debug",
            "settings.developer.pcm-debug",
            "settings.developer.allow-unsigned-extensions",
            "settings.developer.add-temporary-extension"
        ])
        XCTAssertEqual(Set(identifiers).count, identifiers.count)
        let titles = controls(in: view).compactMap { $0.accessibilityLabel() ?? ($0 as? NSButton)?.title }
        XCTAssertEqual(titles, [
            "Developer Mode",
            "Allow remote automation and external agents",
            "Allow JavaScript from Smart Search field",
            "Allow JavaScript from Apple Events",
            "Disable site-specific quirks",
            "Disable local file restrictions",
            "Disable cross-origin restrictions",
            "Enable Intelligent Tracking Prevention debug mode",
            "Enable Private Click Measurement debug mode",
            "Allow unsigned extensions",
            "Add Temporary Extension…"
        ])
    }

    /// 3.2.33-3.2.41: the deferred items are off, disabled and store nothing.
    func test_deferredItemsAreDisabled() throws {
        let view = developerView(makePanels(settings: makeSettings()))
        for slug in Self.deferredSlugs {
            let box = try XCTUnwrap(try control("settings.developer.\(slug)", in: view) as? NSSwitch)
            XCTAssertFalse(box.isEnabled, slug)
            XCTAssertEqual(box.state, .off, slug)
        }
    }

    /// 3.2.19, 3.2.42: the working items are enabled whatever Developer Mode
    /// says; Smart Search is off on a fresh store.
    func test_workingItemsAreEnabled() throws {
        let settings = makeSettings()
        let view = developerView(makePanels(settings: settings))
        let smart = try XCTUnwrap(
            try control("settings.developer.javascript-from-smart-search", in: view) as? NSSwitch)
        XCTAssertTrue(smart.isEnabled)
        XCTAssertEqual(smart.state, .off)
        XCTAssertFalse(settings.get(UserSettings.browserAllowsJavaScriptFromAddressBar))
        XCTAssertEqual(
            UserSettings.browserAllowsJavaScriptFromAddressBar.name,
            "browser.developer.allows_javascript_from_address_bar")
        let add = try control("settings.developer.add-temporary-extension", in: view)
        XCTAssertEqual(add.isEnabled, BrowserDeveloperPanel.globalTemporaryExtensionLoader() != nil)
    }

    // MARK: - Add Temporary Extension… (3.2 g)

    /// 3.2.28, 3.2.29: a folder with no manifest, or an unreadable one, is
    /// refused by the loader the button calls, and nothing is installed.
    @available(macOS 15.4, *)
    func test_temporaryExtensionRefusesAFolderWithoutAManifest() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("developer-panel-\(UUID().uuidString)")
        let empty = root.appendingPathComponent("empty")
        let broken = root.appendingPathComponent("broken")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: broken.appendingPathComponent("manifest.json"))
        defer { try? FileManager.default.removeItem(at: root) }
        guard let loader = BrowserDeveloperPanel.globalTemporaryExtensionLoader() else {
            throw XCTSkip("this host runs no web extensions")
        }
        for folder in [empty, broken] {
            do {
                _ = try await loader(folder)
                XCTFail("\(folder.lastPathComponent) loaded")
            } catch {}
        }
    }

    // MARK: - javascript: from the address bar (3.2 f)

    /// 3.2.20, 3.2.21: what a typed entry carries, percent-decoded, spaces
    /// and all; anything else is not a script.
    func test_javaScriptSourceOfATypedEntry() {
        XCTAssertEqual(
            WebBrowserPaneViewController.javaScriptSource(typed: "javascript:document.title='ran here'"),
            "document.title='ran here'")
        XCTAssertEqual(
            WebBrowserPaneViewController.javaScriptSource(typed: "  JavaScript:alert(%22hi%22)  "),
            "alert(\"hi\")")
        // An empty script still takes the script path (and runs nothing), so
        // it is never loaded as a URL past the gate.
        XCTAssertEqual(WebBrowserPaneViewController.javaScriptSource(typed: "javascript:"), "")
        XCTAssertEqual(WebBrowserPaneViewController.javaScriptSource(typed: "javascript:%20"), "")
        XCTAssertNil(WebBrowserPaneViewController.javaScriptSource(typed: "example.com"))
        XCTAssertNil(WebBrowserPaneViewController.javaScriptSource(typed: "https://javascript.info"))
    }

    // A pane's saved override of a setting only the Developer panel sets
    // (Allow Web Inspector was a pane sheet row) is dropped when the pane's
    // store is made, so the global Developer Mode reaches it.
    func test_aPaneKeepsNoOverrideOfAGlobalOnlySetting() {
        let global = makeSettings()
        let state = EphemeralPaneStateStore()
        let old = LayeredSettingsStore(overrides: PaneStateSettingsStorageProvider(store: state), fallback: global)
        old.set(true, for: UserSettings.browserWebInspectorEnabled)
        old.set(2.0, for: UserSettings.browserPageZoom)
        XCTAssertTrue(old.hasOverride(UserSettings.browserWebInspectorEnabled))

        let pane = ComposableTabsViewRegistry.paneSettings(over: state, fallback: global)
        let layered = try? XCTUnwrap(pane as? LayeredSettingsStore)
        XCTAssertEqual(layered?.hasOverride(UserSettings.browserWebInspectorEnabled), false)
        XCTAssertEqual(layered?.hasOverride(UserSettings.browserPageZoom), true)
        global.set(true, for: UserSettings.browserWebInspectorEnabled)
        XCTAssertTrue(pane.get(UserSettings.browserWebInspectorEnabled))
        global.set(false, for: UserSettings.browserWebInspectorEnabled)
        XCTAssertFalse(pane.get(UserSettings.browserWebInspectorEnabled))
    }
}
