//
//  BrowserDeveloperPanel.swift
//  AgenticDeveloperHubSDK
//

import AppKit
import OSLog
import AgenticDeveloperHubSDKCore

/// The Developer settings panel, modelled on Safari's: Developer Mode first,
/// above the groups, then Automation, Compatibility, Security, Privacy and
/// Extensions with Safari's items in Safari's order. The items this toolkit can
/// honour work; the rest are shown off and disabled, so the panel reads as
/// Safari's does while promising nothing it cannot deliver
/// (`principle-of-least-astonishment`). Which items are which, and why, is
/// `docs/designs/adweb-developer-mode.md` in ADKitchen.
///
/// Developer Mode is `UserSettings.browserWebInspectorEnabled`, the key Allow
/// Web Inspector wrote (`keys-never-change`), so whoever had that on has
/// Developer Mode on. A page's web view follows it live
/// (`WebKitBrowserEngine.applyLiveSettings` sets `isInspectable`).
///
/// Global scope only: a pane's settings sheet has no Developer topic.
@MainActor
final class BrowserDeveloperPanel: BrowserTopicPanel {

    /// Every control's identifier is `settings.developer.<slug>`.
    static func identifier(_ slug: String) -> String { "settings.developer.\(slug)" }

    static let modeIdentifier = identifier("mode")
    static let smartSearchJavaScriptIdentifier = identifier("javascript-from-smart-search")
    static let addTemporaryExtensionIdentifier = identifier("add-temporary-extension")

    /// Debug builds only: a folder Add Temporary Extension… loads instead of
    /// asking for one, so a quiet check can press the button through
    /// accessibility without driving an open panel. Everything after the
    /// choice is the button's own path.
    static let temporaryExtensionFolderEnvironmentKey = "ADH_DEVELOPER_TEMPORARY_EXTENSION_FOLDER"

    /// A Safari item this panel shows off and disabled: its title and slug.
    struct DeferredItem {
        let title: String
        let slug: String
    }

    /// The disabled items, by group, in Safari's order; the working ones
    /// are built in `viewDidLoad` between them.
    static let automationDeferredBefore = DeferredItem(
        title: "Allow remote automation and external agents", slug: "remote-automation")
    static let automationDeferredAfter = DeferredItem(
        title: "Allow JavaScript from Apple Events", slug: "javascript-from-apple-events")
    static let compatibilityItems = [
        DeferredItem(title: "Disable site-specific quirks", slug: "disable-site-quirks")
    ]
    static let securityItems = [
        DeferredItem(title: "Disable local file restrictions", slug: "disable-local-file-restrictions"),
        DeferredItem(title: "Disable cross-origin restrictions", slug: "disable-cross-origin-restrictions")
    ]
    static let privacyItems = [
        DeferredItem(title: "Enable Intelligent Tracking Prevention debug mode", slug: "itp-debug"),
        DeferredItem(title: "Enable Private Click Measurement debug mode", slug: "pcm-debug")
    ]
    static let unsignedExtensions = DeferredItem(
        title: "Allow unsigned extensions", slug: "allow-unsigned-extensions")

    private static let logger = Logger(subsystem: "AgenticDeveloperHubSDK", category: "BrowserDeveloper")

    /// Loads a folder as a temporary extension and returns its id: the
    /// global profile's host's (`globalTemporaryExtensionLoader`). `nil`
    /// leaves the button disabled.
    private let temporaryExtensionLoader: ((URL) async throws -> String)?

    /// The view models of the deferred items, kept so their rows stay off.
    private var deferredModels: [ComposableSettings.ViewModel<Bool>] = []

    /// The global profile's temporary-extension loader
    /// (`SafariExtensionHost.loadTemporaryExtension(at:)`), or `nil` where
    /// web extensions do not run: before macOS 15.4, or in an app that has
    /// not said where extensions live.
    static func globalTemporaryExtensionLoader() -> ((URL) async throws -> String)? {
        guard #available(macOS 15.4, *), SafariExtensionSupport.isAvailable else { return nil }
        // The host is looked up when the button is pressed, so building the
        // panel starts no extension host of its own.
        return { folder in
            guard let host = SafariExtensionHost.host(for: BrowserExtensionProfile.global) else {
                throw CocoaError(.featureUnsupported)
            }
            return try await host.loadTemporaryExtension(at: folder)
        }
    }

    init(binding: BrowserSettingsBinding, temporaryExtensionLoader: ((URL) async throws -> String)?) {
        self.temporaryExtensionLoader = temporaryExtensionLoader
        super.init(title: "Developer", symbol: "hammer", binding: binding)
    }

    override var helpContent: ComposableSettings.PanelHelp? {
        ComposableSettings.PanelHelp(topics: [
            .init(
                title: "Developer Mode",
                body: "Makes every page inspectable with Safari's Web Inspector: right-click a "
                    + "page and choose Inspect Element, or open Safari's Develop menu and find "
                    + "this app under your Mac's name. It applies to open pages at once and to "
                    + "every page loaded after. Off is the default because an inspectable page "
                    + "is one any process with Safari's privileges can read."
            ),
            .init(
                title: "Allow JavaScript from Smart Search Field",
                body: "With it on, a javascript: address typed in the address bar runs in the "
                    + "page in front, as a bookmarklet does, unless that page's JavaScript is "
                    + "turned off (Behavior > Enable JavaScript). With it off, such an address "
                    + "is refused and nothing runs. An empty script never runs."
            ),
            .init(
                title: "Add Temporary Extension…",
                body: "Choose a folder holding an unpacked web extension (one with a "
                    + "manifest.json). It runs until the app quits, read from where it is, "
                    + "and is never added to the Extensions list's saved library. Choosing the "
                    + "same folder again reloads it. A folder with no valid manifest loads "
                    + "nothing and says why."
            ),
            .init(
                title: "Disabled Items",
                body: "The other items are Safari's, shown so the panel reads as Safari's does. "
                    + "They are not built yet and stay off."
            )
        ])
    }

    static let keywords: [String] = [
        "Developer Mode", "developer", "develop", "Web Inspector", "inspect element", "inspectable",
        "Allow JavaScript from Smart Search field", "javascript:", "bookmarklet",
        "Add Temporary Extension…", "temporary extension", "unpacked extension",
        automationDeferredBefore.title, automationDeferredAfter.title, unsignedExtensions.title
    ] + (compatibilityItems + securityItems + privacyItems).map(\.title)

    override var searchKeywords: [String] { Self.keywords }

    override func viewDidLoad() {
        super.viewDidLoad()
        settingsView.addGroup(makeModeGroup())

        let automation = ComposableSettings.GroupView(withTitle: "Automation")
        addDeferred(Self.automationDeferredBefore, to: automation)
        let smartSearch = binding.model(
            "Allow JavaScript from Smart Search field", UserSettings.browserAllowsJavaScriptFromAddressBar)
        let smartSearchView = ComposableSettings.CheckboxView(with: smartSearch)
        _ = smartSearchView.toggle.accessibilityID(Self.smartSearchJavaScriptIdentifier)
        binding.add(
            smartSearchView, model: smartSearch, key: UserSettings.browserAllowsJavaScriptFromAddressBar,
            to: automation)
        addDeferred(Self.automationDeferredAfter, to: automation)
        settingsView.addGroup(automation)

        settingsView.addGroup(deferredGroup("Compatibility", Self.compatibilityItems))
        settingsView.addGroup(deferredGroup("Security", Self.securityItems))
        settingsView.addGroup(deferredGroup("Privacy", Self.privacyItems))

        let extensions = ComposableSettings.GroupView(withTitle: "Extensions")
        addDeferred(Self.unsignedExtensions, to: extensions)
        let add = ComposableSettings.ButtonViewModel(title: "Add Temporary Extension…") { [weak self] in
            self?.addTemporaryExtension()
        }
        let addView = ComposableSettings.ButtonView(viewModel: add, placement: .leading)
        _ = addView.button.accessibilityID(Self.addTemporaryExtensionIdentifier)
        addView.button.isEnabled = temporaryExtensionLoader != nil
        binding.register(add, as: Self.addTemporaryExtensionIdentifier)
        extensions.addSettingSubview(addView)
        settingsView.addGroup(extensions)
    }

    /// Developer Mode on its own, above the captioned groups, as Safari's
    /// "Show features for web developers" is.
    private func makeModeGroup() -> ComposableSettings.GroupView {
        let group = ComposableSettings.GroupView(withHeaderView: NSView())
        let mode = binding.model("Developer Mode", UserSettings.browserWebInspectorEnabled)
        let modeView = ComposableSettings.CheckboxView(with: mode)
        _ = modeView.toggle.accessibilityID(Self.modeIdentifier)
        binding.add(modeView, model: mode, key: UserSettings.browserWebInspectorEnabled, to: group)
        return group
    }

    private func deferredGroup(_ title: String, _ items: [DeferredItem]) -> ComposableSettings.GroupView {
        let group = ComposableSettings.GroupView(withTitle: title)
        items.forEach { addDeferred($0, to: group) }
        return group
    }

    /// A Safari item that is not built: a checkbox, off and disabled. It
    /// reads and writes no setting, so it can never turn on.
    private func addDeferred(_ item: DeferredItem, to group: ComposableSettings.GroupView) {
        let model = ComposableSettings.ViewModel<Bool>(title: item.title, get: { false }, set: { _ in })
        deferredModels.append(model)
        let view = ComposableSettings.CheckboxView(with: model)
        _ = view.toggle.accessibilityID(Self.identifier(item.slug))
        view.toggle.isEnabled = false
        group.addSettingSubview(view)
    }

    // MARK: Add Temporary Extension…

    private func addTemporaryExtension() {
        #if DEBUG
        if let path = ProcessInfo.processInfo.environment[Self.temporaryExtensionFolderEnvironmentKey],
           !path.isEmpty {
            loadTemporaryExtension(at: URL(fileURLWithPath: path, isDirectory: true))
            return
        }
        #endif
        ComposableSettings.Alerts.chooseFolder(
            on: view.window,
            prompt: "Load",
            message: "Choose a folder holding an unpacked web extension. It runs until the app quits."
        ) { [weak self] url in
            guard let url else { return }
            self?.loadTemporaryExtension(at: url)
        }
    }

    /// Loads `folder` for this session, or shows why it would not load.
    func loadTemporaryExtension(at folder: URL) {
        guard let loader = temporaryExtensionLoader else { return }
        Task { @MainActor [weak self] in
            do {
                let id = try await loader(folder)
                let path = folder.path
                Self.logger.notice(
                    "temporary extension \(id, privacy: .public) loaded from \(path, privacy: .public)")
            } catch {
                let (path, reason) = (folder.path, error.localizedDescription)
                Self.logger.error(
                    "temporary extension at \(path, privacy: .public) not loaded: \(reason, privacy: .public)")
                ComposableSettings.Alerts.report(
                    "The extension in “\(folder.lastPathComponent)” could not be loaded: \(reason)",
                    on: self?.view.window)
            }
        }
    }
}
