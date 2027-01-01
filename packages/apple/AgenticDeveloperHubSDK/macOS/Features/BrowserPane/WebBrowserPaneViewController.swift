//
//  WebBrowserPaneViewController.swift
//  AgenticDeveloperHubSDK
//

import AppKit
import Combine
import os
import UniformTypeIdentifiers
import WebKit
import AgenticDeveloperHubSDKUI
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreUI
import AgenticDeveloperHubSDKCoreMacOS
import AgenticDeveloperHubSDKDatabase

/// A web browser in a pane: an address bar over a page some `BrowserEngine`
/// renders, remembering where it was so a project window reopens on the same
/// page. `SafariBrowserPaneViewController` puts WebKit under it,
/// `ChromeBrowserPaneViewController` (the Chromium framework) Chromium.
///
/// Everything a browser pane is regardless of engine lives here — the bar,
/// the remembered address, history, downloads' destination, the media
/// question, the drive seam a model reaches it through, and every session
/// privacy setting: the input gate, the activation shield, Pause Events, the
/// storage jar and the cookie policy — so the two panes differ in exactly one
/// thing, the engine, and a privacy setting means the same on either
/// (`separation-of-concerns`, `dry`). A subclass hands in an engine factory
/// and names itself; it overrides nothing else.
///
/// The engine is made from a factory rather than handed in, because some
/// settings are fixed when an engine is made — the storage jar above all —
/// and a pane that moves jars throws its engine away and makes another on the
/// page it was showing (`rebuildEngine`).
///
/// Deliberately *not* the extension webview. That one shows HTML an extension
/// hands it behind a custom scheme and opens every link in the user's default
/// browser; this one navigates the open web in place, which is what the word
/// "browser" means to the person who split a pane off for it
/// (`principle-of-least-astonishment`).
///
/// The page area is tabs, like the Document pane's: a `MultiTabbedViewController`
/// under the address bar, one engine per tab, and the bar, the title and the
/// drive seam all follow the tab in front. A window a page opens — a
/// `target="_blank"` link, a `window.open()`, a sign-in or 2FA window — opens
/// as a new tab whose engine is tied to the opener, so `window.opener` works
/// and the window can post its answer back and close itself
/// (`browserEngine(_:didOpenPopup:)`, `browserEngineDidRequestClose`).
///
/// What it remembers in its own state store is two keys: `tabs`, every tab's
/// address and title and which was in front, and `url`, the front tab's
/// address — kept so a pane stored before tabs reopens where it was.
@MainActor
open class WebBrowserPaneViewController: NSViewController {

    /// Turns what the user typed into something an engine can load.
    ///
    /// A string with a scheme loads as written. Anything else is taken to be a
    /// host, and `https` is put in front of it — the user who types
    /// `example.com` means the site, not a file named that. Whitespace around
    /// the entry is trimmed; whitespace inside it means it was not an address,
    /// and the entry is refused rather than searched for, because a search
    /// engine is a choice this pane does not make (`explicit-over-implicit`).
    /// Returns `nil` for an entry that resolves to nothing loadable.
    ///
    /// A path — `/Users/x/a.html` or `~/a.html` — or a `file://` address
    /// loads as a file URL, spaces and all, only when it names an existing
    /// file; a directory or a missing path resolves to nothing. WebKit draws
    /// no listing for a directory, and loading one would grant the page read
    /// access to the whole tree for a page that never renders.
    public static func resolveAddress(_ entry: String) -> URL? {
        let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("/") || trimmed.hasPrefix("~") || trimmed.lowercased().hasPrefix("file:") {
            return resolveFilePath(trimmed)
        }
        guard !trimmed.isEmpty, trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            return nil
        }
        if let url = URL(string: trimmed), let scheme = url.scheme, !scheme.isEmpty,
           // `localhost:8080` parses as scheme `localhost` with no host; a real
           // scheme carries `//` or is one of the few that never does.
           trimmed.contains("://") || ["about", "mailto", "data", "javascript"].contains(scheme.lowercased()) {
            return url
        }
        return URL(string: "https://" + trimmed)
    }

    /// `entry` — an absolute or home-relative path, or a `file://` address —
    /// as a standardized file URL when it names an existing file, else `nil`.
    /// The path rules are File ▸ Open Location's (`OpenLocation`), so the two
    /// places that take a typed path read it the same way.
    static func resolveFilePath(_ entry: String, fileManager: FileManager = .default) -> URL? {
        guard case .file(let url) = OpenLocation.resolve(entry, fileManager: fileManager) else { return nil }
        return url
    }

    /// The state-store key the current address lives under.
    static let addressKey = "url"

    /// The state-store key the tab list lives under (`StoredBrowserTabs`).
    static let tabsKey = "tabs"

    /// What a tab with no page and no title is called.
    public static let newTabTitle = "New Tab"

    /// The page shown when the store remembers nothing and no home was given.
    public static let blankPage = URL(string: "about:blank")!

    /// What a new pane jar is named before its page has a title.
    public static let untitledLabel = "Browser"

    public typealias ResolvedJar = BrowserResolvedJar
    public typealias EngineFactory = @MainActor (BrowserEngineConfiguration) -> BrowserEngine

    /// The engine rendering the page in the tab in front. Changes with the
    /// tab, and is replaced whole when the pane moves to another storage jar
    /// (`rebuildEngine`).
    public private(set) var engine: BrowserEngine

    /// The pane's tabs, in bar order. Never empty: closing the last tab
    /// empties it instead.
    private var tabs: [BrowserTab] = []
    /// True while a tab a page opened is being brought forward, so `activate`
    /// leaves the address bar's editing and the keyboard focus alone.
    private var isActivatingPopup = false
    /// The tab in front, whose engine is `engine`.
    private var activeTab: BrowserTab
    /// The tab bar and the page area under the address bar. Internal, not
    /// private, so tests can read the edge its tabs are on.
    let tabStrip = MultiTabbedViewController()
    /// How many tabs the pane has opened, restored ones included: the next
    /// tab's number in `tabKey`.
    private var tabsOpened = 0
    /// The tab list last written to the store, so an unchanged list is not
    /// written again.
    private var lastStoredTabs: String?
    /// Set while the strip is being handed the tabs, whose activations are
    /// not the user's.
    private var isInstallingTabs = false

    private let makeEngine: EngineFactory
    /// Told about every tab the pane opens, brings forward, changes and
    /// closes, so something that keeps its own list of the pane's tabs (the
    /// Safari pane's web extensions) stays in step with the bar.
    weak var tabObserver: BrowserPaneTabObserver?
    /// Told about each engine a rebuild makes, after the pane has wired it,
    /// so a subclass can carry its own per-engine state (a test seam) over.
    var onEngineMade: ((BrowserEngine) -> Void)?
    private let store: PaneStateStore
    let settings: SettingsStore
    private let history: (any BrowserHistoryStoring)?
    private let fallbackHomeURL: URL
    /// Which engine draws the page; what the model tools report and open by.
    public let engineKind: BrowserEngineKind
    private let minimizedSymbol: String
    private let logger = Logger(subsystem: "AgenticDeveloperHubSDK", category: "BrowserPane")
    private static let logger = Logger(subsystem: "AgenticDeveloperHubSDK", category: "BrowserPane")

    /// Which project, worktree and node this pane belongs to.
    public let paneContext: BrowserPaneContext
    /// The pane's own layered settings, when the factory built it with one.
    public var paneSettings: LayeredSettingsStore? { settings as? LayeredSettingsStore }
    /// The engine's own maintenance, which the pane's settings window hands
    /// its engine topics: the Chrome pane sets it, so its settings can show the
    /// engine's version and manage its jar's extensions. `nil` for a Safari
    /// pane, whose topics need none.
    public var engineMaintenance: BrowserEngineMaintenance?
    /// Whether the user has paused this pane's events (Pause Events, spec
    /// section 7). Set only through `setEventsPaused(_:)`, so the gate, the
    /// shield and the privacy button's red always move with it. Not persisted: a relaunch
    /// reloads the page anyway, and a pane that came back paused would look
    /// broken.
    public private(set) var isEventsPaused = false
    /// Asked to open a log of the events this pane delivered and withheld
    /// (the debug-only Show Browser Log gear item). `nil` opens the log pane
    /// beside the browser in its project window; a web browser window sets it
    /// to its own split under the page.
    public var onShowBrowserLog: ((WebBrowserPaneViewController) -> Void)?
    /// The pane's effective Agent access, read from its own layered settings
    /// so a per-pane override counts.
    public var agentAccess: BrowserAgentAccess { settings.get(UserSettings.browserPrivacyAgentAccess) }
    /// The pane's effective Agent can see history, read from its own layered
    /// settings so a per-pane override counts.
    public var agentHistoryAccess: BrowserAgentHistoryAccess {
        settings.get(UserSettings.browserAgentHistoryAccess)
    }
    /// The pane's effective Hide Images, read from its own layered settings
    /// so a per-pane override counts: the one value the browser tools
    /// (`BrowserPaneHandle.hidesImages`) and the Agent preview and Agent
    /// source build the agent's page under.
    public var agentHidesImages: Bool { settings.get(UserSettings.browserPrivacyHideImages) }
    /// The history store this pane records into, which `browser_history`
    /// reads under All history.
    public var historyStore: (any BrowserHistoryStoring)? { history }
    /// Whether the agent is held off this pane: its events are paused and its
    /// Agent while paused setting says the agent pauses too.
    public var isPausedForAgent: Bool {
        isEventsPaused && settings.get(UserSettings.browserPrivacyAgentWhilePaused) == .paused
    }
    /// Where this pane's downloads are recorded, set by a host that keeps a
    /// download history (ADWeb, `AppDataStores.browserDownloads()`); `nil`
    /// records nothing (the Kitchen). Either way the downloads themselves
    /// belong to the download manager, not to the pane.
    ///
    /// It is also the host's opt-in to the downloads UI: a pane with a
    /// history shows the Downloads button beside the address bar
    /// (`browser.downloads-button`) and its popover; one without shows none.
    public var downloadHistory: (any BrowserDownloadsStoring)? {
        didSet { refreshDownloadsButton() }
    }
    /// Who owns the pane's downloads: the process-wide manager, which a test
    /// swaps for its own.
    var downloadManager: BrowserDownloadManager = .shared {
        didSet {
            downloadsObservation = nil
            refreshDownloadsButton()
        }
    }
    /// The Downloads button beside the address bar, shown while the pane has
    /// a ``downloadHistory``: still while nothing runs, animated while any
    /// download of the manager runs (`BrowserDownloadsButton`).
    let downloadsButton = BrowserDownloadsButton()
    /// The running downloads' popover, while one has been opened.
    private(set) var downloadsPopover: BrowserDownloadsPopover?
    /// Follows the manager while the button shows.
    private var downloadsObservation: BrowserDownloadManager.Observation?
    /// The privacy words, shared with the private terminals. The host sets
    /// it; a pane without one that turns Agent Privacy on is closed to models
    /// (`BrowserAgentPrivacy.unavailable`) rather than left unconcealed.
    public var privacyVault: PrivacyWordsVault? {
        didSet {
            observePrivacyWords()
            refreshPageWordFilter()
        }
    }
    /// Follows the vault's words, so an edit redraws a private pane's page.
    private var privacyWordsObservation: AnyCancellable?
    /// Whether Agent Privacy is on for this pane: the global switch, or the
    /// pane's own override of it.
    public var isAgentPrivacyOn: Bool { BrowserSettings.isAgentPrivacyOn(in: settings) }
    /// The address the privacy words are matched against
    /// (``PrivacyWord/sites``): the front tab's page, or nil for the blank
    /// page and no page, where only the `*` words apply.
    public var privacyWordsURL: URL? { Self.privacyWordsURL(of: engine) }

    private static func privacyWordsURL(of engine: BrowserEngine) -> URL? {
        privacyWordsURL(engine.url)
    }

    private static func privacyWordsURL(_ url: URL?) -> URL? {
        url.flatMap { $0 == blankPage ? nil : $0 }
    }

    /// What Agent Privacy means for a model tool call on this pane right now:
    /// the front tab's page.
    public func agentPrivacy() -> BrowserAgentPrivacy {
        agentPrivacy(at: privacyWordsURL)
    }

    /// What Agent Privacy means for `browser_history`: every enabled word
    /// whatever its sites (`PrivacyWordsVault.everySiteFilter`). History spans
    /// sites, so the words of the page in front would leave a word scoped to
    /// another site in clear on that site's lines; concealing with every word
    /// conceals more, the safe direction. `unavailable` and `conflicting` as
    /// for `agentPrivacy()`.
    public func agentHistoryPrivacy() -> BrowserAgentPrivacy {
        guard isAgentPrivacyOn else { return .off }
        guard let privacyVault else { return .unavailable }
        do {
            guard try privacyVault.load(), let filter = privacyVault.everySiteFilter else { return .unavailable }
            return .checking(filter)
        } catch {
            logger.error(
                "Agent Privacy could not read the privacy words: \(error.localizedDescription, privacy: .public)")
            return .unavailable
        }
    }

    /// What Agent Privacy means at `url`. The words are the enabled words
    /// whose sites match it (`PrivacyWordsVault.filter(for:)`). Reads them
    /// without prompting; words that cannot be read that way make the pane
    /// `unavailable`, which the tools refuse.
    private func agentPrivacy(at url: URL?) -> BrowserAgentPrivacy {
        guard isAgentPrivacyOn else { return .off }
        guard let privacyVault else { return .unavailable }
        do {
            guard try privacyVault.load(), let filter = privacyVault.filter(for: url)
            else { return .unavailable }
            return .checking(filter)
        } catch {
            logger.error(
                "Agent Privacy could not read the privacy words: \(error.localizedDescription, privacy: .public)")
            return .unavailable
        }
    }

    /// What the page in front wrote to `console.*` since its last
    /// navigation. Each tab's engine keeps its own, so one tab's messages are
    /// never reported as another's; a rebuild hands each tab's log on to its
    /// new engine, so it outlives the engine all the same.
    public var consoleLog: BrowserConsoleLog { engine.consoleLog }
    /// What this pane delivered to its page, withheld from it, and did around
    /// it (spec section 12). In memory only, and recorded in every build; only
    /// debug builds have a pane that shows it.
    public let eventLog = BrowserEventLog()
    /// Whether the pane has left the layout for good
    /// (`paneContentWillBeDiscarded`), so a log pane stops following it.
    public private(set) var isDiscarded = false
    /// The jar the current engine was built on.
    public private(set) var resolvedJar: ResolvedJar
    /// The in-memory session every tab shares while the jar is ephemeral,
    /// kept across rebuilds (`BrowserEphemeralSession`).
    private var ephemeralSession: BrowserEphemeralSession
    /// Whether the current engine captures the page console: read once, where
    /// the engine is built, and used for the engine and the automation alike.
    /// A construction-time setting; a change waits for a rebuild.
    private(set) var capturesConsole: Bool
    /// The construction-time settings the current engine was built with
    /// (`BrowserSettings.constructionSnapshot`), so closing the settings
    /// can tell whether the pane still matches them.
    private(set) var builtConstructionSettings: [String: String]
    /// The construction-time settings in effect when the first of the
    /// pane's open settings sessions opened; `nil` while none is up. Closing
    /// the last one rebuilds only for what changed since then, so a global
    /// change made earlier — which an open pane does not follow (spec
    /// sections 3 and 4) — is never applied by a close that changed nothing.
    private(set) var settingsSnapshot: [String: String]?
    /// How many settings sessions are open on the pane: the settings window
    /// and the Privacy popover can both be up. They share the one snapshot,
    /// taken by the first to open and compared by the last to close, so
    /// neither overwrites what the other recorded, the first close never
    /// consumes it from under the other, and a jar change held back while
    /// either was up is applied once both have gone.
    private var openSettingsSessions = 0
    /// Whether a settings session is open on the pane. While one is, a jar
    /// change waits for the last to close rather than rebuilding under it.
    var isSettingsOpen: Bool { settingsSnapshot != nil }
    /// What the jar's row was last named, so a title change writes only when
    /// the name it would write is new.
    private var jarLabel: String?
    /// When `jarLabel` may next be rewritten.
    private var jarLabelGate = BrowserJarLabelGate()

    private var builtAutomation: BrowserAutomation?
    /// The driving seam a model reaches the pane through. Built on first
    /// use so a pane nobody drives pays nothing for it, and moved to the new
    /// engine on a rebuild, so a handle taken before it still drives the page
    /// on screen.
    public var automation: BrowserAutomation {
        if let builtAutomation { return builtAutomation }
        let automation = BrowserAutomation(driver: engine, console: consoleLog)
        // Through the pane, so an agent's navigation is one the tab was told
        // to make (`startLoad`), as a typed address is.
        automation.loadsPage = { [weak self] url in
            guard let self else { return }
            self.startLoad(url, in: self.activeTab)
        }
        automation.isConsoleCaptureOn = capturesConsole
        automation.onDriveStateChange = { [weak self] driving in
            guard let self else { return }
            // The start of every drive is a use of this pane, so it becomes
            // the default for the next caller that names none.
            if driving { BrowserPaneFocus.shared.note(self) }
            self.drivenBadge.setDriven(driving)
        }
        automation.onAction = { [weak self] name, succeeded in
            self?.eventLog.record(
                channel: "agent", event: name, decision: .info, detail: succeeded ? "succeeded" : "failed")
        }
        builtAutomation = automation
        return automation
    }

    private(set) weak var addressBar: NSStackView?
    /// The badges' `isHidden`, followed so a bar left with nothing to show
    /// gives its space back (`refreshBarInsets`).
    private var badgeObservations: [NSKeyValueObservation] = []
    let newTabButton = KeyboardReachableButton()
    /// The horizontal bar the + follows the last tab on, or `nil` while it
    /// sits in the address row because the tabs are down a side.
    private var newTabButtonEdge: Edge?
    let drivenBadge = BrowserDrivenBadge()
    /// Why the last navigation was refused, until the next one starts. A
    /// refused navigation leaves the page as it was, so without it the
    /// address the user typed would seem to have been ignored.
    let refusalNotice: NSTextField = {
        let label = NSTextField(labelWithString: "")
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setAccessibilityIdentifier("browser.refusal")
        label.isHidden = true
        return label
    }()
    let addressField = NSTextField()
    /// The bordered, rounded box the address field sits in.
    private(set) lazy var addressBox = BrowserAddressBox(field: addressField)
    /// The front page's selecting mode (recipe `workspace/browser/element-picker`),
    /// made for a WebKit engine the first time selecting starts on it.
    private(set) var selectingMode: BrowserSelectingMode?
    private var hiddenItemsPopover: BrowserHiddenItemsPopover?
    /// "Hide elements from agent" in the privacy toolbar (recipe
    /// `workspace/browser/hide-from-agent`), and the agent list's popover.
    let hideFromAgentButton = BrowserHideFromAgentButton()
    private var agentItemsPopover: BrowserHiddenItemsPopover?
    /// The installed buttons between the address box and the menu button:
    /// the pane's own privacy button first (while the strip is hidden),
    /// then whatever `addToolbarAccessory` adds (a Safari pane's extensions).
    let installedBar = NSStackView()
    /// The privacy eye: green and slashed while any privacy setting is in
    /// force, so the state never rests on colour alone. It
    /// opens the privacy settings from the address bar, where it sits while
    /// the toolbar is hidden; in the toolbar it only shows the state, and
    /// `privacySettingsButton` opens them.
    let privacyButton = KeyboardReachableButton()
    /// The gear at the privacy toolbar's trailing end: the privacy settings.
    let privacySettingsButton = KeyboardReachableButton()
    /// Secrets in the privacy toolbar: the Secrets window, for the pane's
    /// privacy vault. Hidden while the pane has no vault.
    let secretsButton = KeyboardReachableButton()
    /// The browser menu at the row's trailing end (`makePaneMenuItems`).
    let menuButton = KeyboardReachableButton()
    /// The privacy toolbar under the address row, while shown: the General,
    /// Events and Agents groups (`BrowserPrivacyStripGroupView`), each a row
    /// of item buttons (`BrowserPrivacyStatus.items`), with equal gaps
    /// between them and before the Agent view control.
    let privacyStrip: NSStackView = {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 0
        stack.detachesHiddenViews = true
        stack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        // Past the point where every label is truncated to its symbol, the
        // strip clips its trailing items rather than widen the window: just
        // above the labels' `BrowserPrivacyStripStyle.labelCompressionResistance`,
        // so they truncate first, and below `windowSizeStayPut`. At the
        // default `.required` the truncated items' floors summed to about
        // 700 points, which still pushed a centred project window past the
        // right edge of a 1920-point screen.
        stack.setClippingResistancePriority(
            .init(BrowserPrivacyStripStyle.labelCompressionResistance.rawValue + 5), for: .horizontal)
        // Takes the row's spare width, which its spacers share out.
        stack.setHuggingPriority(.init(1), for: .horizontal)
        stack.distribution = .fill
        stack.setAccessibilityIdentifier("browser.privacy-strip")
        return stack
    }()
    let backButton = KeyboardReachableButton()
    let forwardButton = KeyboardReachableButton()
    let reloadButton = KeyboardReachableButton()

    /// The window's first responder, followed while the pane is on screen.
    private var firstResponderObservation: NSKeyValueObservation?
    /// Whether the page held first responder at the last change, so the log
    /// records the page gaining and losing it rather than every move between
    /// two controls outside it.
    private var pageHeldFirstResponder: Bool?
    /// The pane's window's key and occlusion notifications, for the log.
    private var windowObservers: [NSObjectProtocol] = []
    /// Key and resign-key of the engine's page window (`observePageWindow`).
    private var pageWindowObservers: [NSObjectProtocol] = []
    /// The settings subscriptions; made again with every engine.
    private var cancellables: Set<AnyCancellable> = []

    /// - Parameters:
    ///   - makeEngine: Makes what renders the page, from the configuration
    ///     the pane resolved; called again on every rebuild. The pane becomes
    ///     each engine's delegate.
    ///   - engineKind: Which engine `makeEngine` makes, for the model tools,
    ///     and the name the pane calls itself while it shows nothing.
    ///   - minimizedSymbol: The SF Symbol a minimized pane shows.
    ///   - store: Where the pane remembers its address between launches.
    ///   - settings: The browser settings the pane honours.
    ///   - history: Where visits are recorded; `nil` records nothing.
    ///   - homeURL: What a pane opens on when nothing is remembered *and* the
    ///     Home Page setting is blank.
    ///   - context: The project, worktree and node the pane belongs to.
    public init(
        makeEngine: @escaping EngineFactory,
        engineKind: BrowserEngineKind,
        minimizedSymbol: String,
        store: PaneStateStore,
        settings: SettingsStore,
        history: (any BrowserHistoryStoring)?,
        homeURL: URL,
        context: BrowserPaneContext = .detached
    ) {
        self.makeEngine = makeEngine
        self.engineKind = engineKind
        self.minimizedSymbol = minimizedSymbol
        self.store = store
        self.settings = settings
        self.history = history
        self.fallbackHomeURL = homeURL
        self.paneContext = context
        let session = BrowserEphemeralSession()
        self.ephemeralSession = session
        let jar = Self.resolveJar(settings: settings, context: context, label: Self.untitledLabel, session: session)
        let capturesConsole = settings.get(UserSettings.browserPrivacyConsoleCapture)
        self.resolvedJar = jar
        self.capturesConsole = capturesConsole
        self.builtConstructionSettings = BrowserSettings.constructionSnapshot(in: settings)
        // A fresh console log per engine (`consoleLog`).
        func configuration() -> BrowserEngineConfiguration {
            BrowserEngineConfiguration(
                settings: settings, consoleLog: BrowserConsoleLog(), jar: jar, capturesConsole: capturesConsole)
        }
        let first = makeEngine(configuration())
        self.engine = first
        // Every remembered tab gets an engine now and its page when it is
        // first brought forward (`activate`), so a pane that comes back with
        // ten tabs loads one page, not ten.
        let stored = Self.readStoredTabs(from: store)
        let selected = min(max(stored.selectedIndex, 0), max(stored.tabs.count - 1, 0))
        var restored: [BrowserTab] = []
        for (index, entry) in stored.tabs.enumerated() {
            let tabEngine = index == 0 ? first : makeEngine(configuration())
            // The front tab with no address falls back to the Home Page
            // (`restorationURL`, below); a tab behind it was on a blank page.
            let url = entry.url.flatMap { URL(string: $0, encodingInvalidCharacters: false) }
            restored.append(BrowserTab(
                id: entry.id ?? UUID(), accessibilityKey: Self.tabKey(ordinal: index + 1, in: store), engine: tabEngine,
                pendingURL: url ?? (index == selected ? nil : Self.blankPage), storedTitle: entry.title,
                hadHistory: entry.mayHaveHadHistory, heldURL: url))
        }
        if restored.isEmpty {
            // An address with no tab list is a pane stored before tabs, whose
            // page's history is as unknown as an old tab's
            // (`StoredBrowserTab.mayHaveHadHistory`).
            restored = [BrowserTab(accessibilityKey: Self.tabKey(ordinal: 1, in: store),
                                   engine: first, pendingURL: nil, storedTitle: nil,
                                   hadHistory: store.paneStateValue(forKey: Self.addressKey) != nil)]
        }
        self.tabsOpened = restored.count
        self.tabs = restored
        self.activeTab = restored[min(selected, restored.count - 1)]
        super.init(nibName: nil, bundle: nil)
        jarLabel = jar.jarID == nil ? nil : Self.untitledLabel
        context.jars?.noteUse(of: jar.jarID, by: self)
        recordJarFallback(jar)
        tabs.forEach { wireEngine(of: $0) }
        engine = activeTab.engine
        if activeTab.pendingURL == nil { activeTab.pendingURL = restorationURL }
        tabStrip.delegate = self
        // One edge of tabs, on whichever the tab positions put first.
        tabStrip.keepsTabsOnPrimaryEdge = true
        applyTabPositionsOverride()
        applyCookiePolicy()
        observeSettings()
    }

    /// Puts the tab strip on the pane's own tab positions when its settings
    /// layer overrides `browser.tabs.positions`, and back on the app-wide
    /// ones when it does not.
    private func applyTabPositionsOverride() {
        let override = BrowserSettings.tabPositionsOverride(in: settings)
        guard override != tabStrip.tabPositionsOverride else { return }
        tabStrip.overrideTabPositions(override)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public var onPaneTitleChange: (() -> Void)?

    /// Posted, with the pane as its object, whenever `paneTitle` may have
    /// changed. `onPaneTitleChange` is the host's one slot; this is for
    /// anything else following a pane, such as its Browser Log, whatever
    /// engine it is on.
    public static let paneTitleDidChangeNotification = Notification.Name("WebBrowserPaneTitleDidChange")

    private func announceTitleChange() {
        onPaneTitleChange?()
        NotificationCenter.default.post(name: Self.paneTitleDidChangeNotification, object: self)
    }

    /// The address the pane will restore to: what the store remembers, else
    /// the Home Page setting, else the registration's home.
    var restorationURL: URL {
        // `encodingInvalidCharacters: false`: since macOS 14 `URL(string:)` percent-encodes what it
        // cannot parse, so "not a url" would come back as a relative URL instead of falling through.
        if let remembered = store.paneStateValue(forKey: Self.addressKey),
           let url = URL(string: remembered, encodingInvalidCharacters: false) {
            return url
        }
        return BrowserSettings.homePage(in: settings) ?? fallbackHomeURL
    }

    // MARK: - Engine

    /// Everything a new engine needs from the pane before it shows a page.
    /// One place, so the engine a rebuild makes is wired exactly as the first
    /// one was (`dry`).
    private func wireEngine(of tab: BrowserTab) {
        let engine = tab.engine
        engine.delegate = self
        tab.loadEnds = engine.loadingChanges.filter { !$0 }.sink { [weak self, weak engine] _ in
            // Not from an engine being torn down, whose reports are over.
            guard let self, let engine, engine.delegate === self else { return }
            self.settle(engine)
            self.persistTabs()
        }
        engine.onInputDecision = { [weak self] channel, event, delivered, synthesized, detail in
            self?.recordInput(channel, event, delivered: delivered, synthesized: synthesized, detail: detail)
        }
        engine.inputGate = BrowserInputGate(settings: settings, isPaused: isEventsPaused)
        engine.setActivationShieldActive(isActivationShieldWanted)
        engine.setHidesImages(settings.get(UserSettings.browserPrivacyHideImages))
        engine.setPageWordFilter(pageWordFilter(for: engine))
        if let webView = (engine as? WebKitBrowserEngine)?.webView as? BrowserMenuWebView {
            webView.contextMenuItems = { [weak self, weak webView] menu, point in
                guard let self, let webView else { return [] }
                return self.contextMenuItems(menu, at: point, in: webView, preview: nil)
            }
        }
    }

    /// The words `engine`'s page is drawn through: the privacy words whose
    /// sites match its address while Agent Privacy is on and they can be read
    /// and used (`BrowserAgentPrivacy`), otherwise none. The one place that
    /// answer is computed, so the switch, an edit of the words, a navigation
    /// (asked before its document starts, and checked at its commit) and a
    /// rebuilt engine (through `wireEngine`) all land on the same one.
    private func pageWordFilter(for engine: BrowserEngine) -> TextSubstitutionFilter? {
        pageWordFilter(at: engine.url)
    }

    private func pageWordFilter(at url: URL?) -> TextSubstitutionFilter? {
        if case .enabled(let filter) = agentPrivacy(at: Self.privacyWordsURL(url)) { return filter }
        return nil
    }

    /// The front tab's words, which the pane's address and title are shown
    /// through.
    private var pageWordFilter: TextSubstitutionFilter? { pageWordFilter(for: engine) }

    /// The words `tab`'s name is shown through: those of its own page, or of
    /// the page it was told to load or waits to load before its engine has
    /// one — never the front tab's, whose site-scoped words are not this
    /// tab's.
    private func pageWordFilter(for tab: BrowserTab) -> TextSubstitutionFilter? {
        pageWordFilter(at: tab.engine.url ?? tab.requestedURL ?? tab.pendingURL)
    }

    private func refreshPageWordFilter() {
        for tab in tabs {
            tab.engine.setPageWordFilter(pageWordFilter(for: tab.engine))
            retitle(tab)
        }
        if !addressFieldHoldsTheUsersText { showAddress(engine.url ?? activeTab.requestedURL) }
        announceTitleChange()
        refreshAgentPrivacyStatus()
        refreshAgentViews()
    }

    /// Brings what the pane says of Agent Privacy — the toolbar's Privacy
    /// Words item and the title-bar indicator — up to what it means for the
    /// front page now (`agentPrivacy()`): the switch, the vault, its words
    /// and the page's site all move it, not the switch alone.
    private func refreshAgentPrivacyStatus() {
        refreshAddressRowControls()
        (parent as? PaneViewController)?.refreshAccessories()
    }

    /// `text` as the pane's own chrome shows it — the address, the tab names
    /// and the pane's title: through the privacy words, in the case of the
    /// word each replaces, while Agent Privacy is on, as the page is drawn.
    /// Only what is shown; what is stored (history, the reopen address)
    /// keeps the real text.
    private func shown(_ text: String) -> String {
        shown(text, through: pageWordFilter)
    }

    private func shown(_ text: String, through filter: TextSubstitutionFilter?) -> String {
        filter?.concealing(text, matchingCase: true) ?? text
    }

    /// The page's title in the real words, for what is stored — history, the
    /// tabs the pane reopens with, a jar's label. The page script has drawn
    /// the title through the privacy words, so it is revealed back; the
    /// stand-ins hold no real word (`BrowserAgentPrivacy.conflicting`), so
    /// that gives back what the page wrote, unless the page itself used a
    /// stand-in.
    private func storedTitle(of engine: BrowserEngine) -> String? {
        guard let title = engine.title else { return nil }
        return pageWordFilter(for: engine)?.revealing(title) ?? title
    }

    /// Puts `url` in the address field as the pane shows it; the blank page
    /// and no page at all leave it empty.
    private func showAddress(_ url: URL?) {
        let text = url.map { address -> String in
            guard address != Self.blankPage else { return "" }
            // An address carries its words escaped, so they are concealed
            // in those forms too.
            return pageWordFilter?.includingURLForms.concealing(address.absoluteString, matchingCase: true)
                ?? address.absoluteString
        } ?? ""
        addressField.stringValue = text
        // A field with focus shows its field editor's text, not its own.
        (addressField.currentEditor() as? NSTextView)?.string = text
        shownAddress = url.map { (text, $0) }
    }

    /// Whether the address field holds text the user typed, which the page's
    /// address must not overwrite: the field is being edited (it has an
    /// editor exactly then -- not a comparison against the window's first
    /// responder, which is nil on both sides before the pane is in a window,
    /// as it is when the restoration load lands) and its text is not what the
    /// pane last showed. Focus alone is not enough: a new tab focuses its
    /// empty field, and a load that does not take focus from it (an agent's
    /// `navigate`) would then never show its address.
    private var addressFieldHoldsTheUsersText: Bool {
        guard let editor = addressField.currentEditor() else { return false }
        return editor.string != (shownAddress?.text ?? "")
    }

    /// What `showAddress` last wrote into the field and the address it stands
    /// for. Return on that text, unedited, loads the address itself: the
    /// stand-ins it shows cannot always be revealed back to it (a real word
    /// inside a longer one is concealed but never revealed).
    private var shownAddress: (text: String, url: URL)?

    private func observePrivacyWords() {
        // `words`, not `filter`: a page also uses its site's words, which
        // `filter` (the `*` words) does not change for. Received on the
        // main queue, so by the time it runs the vault holds the new words.
        privacyWordsObservation = privacyVault?.$words
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.isAgentPrivacyOn else { return }
                self.refreshPageWordFilter()
            }
    }

    /// Recomputes the engine's input gate from the pane's settings and its
    /// pause state. The one place the gate is built, so a settings change, a
    /// pause change and a rebuilt engine (through `wireEngine`) all land on
    /// the same answer. Only the page is gated; the pane's address bar and
    /// chrome never are, so the address bar and the back, forward and reload
    /// buttons still work while the pane is paused.
    private func refreshInputGate() {
        let gate = BrowserInputGate(settings: settings, isPaused: isEventsPaused)
        for tab in tabs { tab.engine.inputGate = gate }
    }

    /// Raises or lowers the activation shield from the Hide Focus setting and
    /// the pause state: up when either asks for it. The one place that answer
    /// is computed, beside `refreshInputGate` for the same reasons.
    private func refreshActivationShield() {
        let active = isActivationShieldWanted
        for tab in tabs { tab.engine.setActivationShieldActive(active) }
    }

    /// Hides or shows every tab's images from Agent Privacy's Hide Images.
    private func refreshHiddenImages() {
        let hides = settings.get(UserSettings.browserPrivacyHideImages)
        for tab in tabs { tab.engine.setHidesImages(hides) }
    }

    private var isActivationShieldWanted: Bool {
        settings.get(UserSettings.browserPrivacyHideActivation) || isEventsPaused
    }

    // MARK: - Settings

    /// Private browsing first — a store that lives only as long as the pane,
    /// whatever jar is chosen — and otherwise the jar the setting names,
    /// through the registry. With no registry there is nowhere to keep a
    /// worktree or pane jar, so the pane is on the shared store.
    ///
    /// The WebKit store stays unmade until an engine asks for it, so a
    /// Chrome pane never makes one.
    ///
    /// An ephemeral jar's store is `session`'s, so every engine resolved
    /// against the same session — every tab of a pane, before and after a
    /// rebuild — shares one in-memory session rather than each making its
    /// own. Without one, the jar gets a session of its own.
    public static func resolveJar(
        settings: SettingsStore, context: BrowserPaneContext, label: String,
        session: BrowserEphemeralSession? = nil
    ) -> ResolvedJar {
        let session = session ?? BrowserEphemeralSession()
        if settings.get(UserSettings.browserPrivateBrowsing) {
            return ResolvedJar(
                webKitDataStore: session.webKitDataStore, jar: nil, jarID: nil, ephemeralSession: session)
        }
        let wanted = settings.get(UserSettings.browserPrivacyStorageJar)
        guard let jars = context.jars else {
            if wanted != .global {
                logger.debug("browser pane has no jar registry; using the shared jar")
            }
            return .global
        }
        let resolution = jars.resolve(wanted, context: context, label: label)
        guard resolution.fallbackReason == nil else {
            // Failed closed: in memory, and shared by the pane's tabs.
            return ResolvedJar(
                webKitDataStore: session.webKitDataStore, jar: resolution.jar, jarID: resolution.jarID,
                fallbackReason: resolution.fallbackReason, ephemeralSession: session
            )
        }
        return ResolvedJar(
            webKitDataStore: resolution.dataStore, jar: resolution.jar, jarID: resolution.jarID,
            fallbackReason: resolution.fallbackReason
        )
    }

    /// Puts a jar that failed closed in the pane's event log, where the
    /// pane's own record of what happened to it lives.
    private func recordJarFallback(_ jar: ResolvedJar) {
        guard let reason = jar.fallbackReason else { return }
        eventLog.record(
            channel: "settings", event: "jarFallback", decision: .info,
            detail: "\(jar.jar?.rawValue ?? "jar") not made, non-persistent store: \(reason)")
    }

    /// The cookie policy belongs to the store, not the page, and a global or
    /// worktree store is shared by other panes. The pane still applies it,
    /// because a private or pane store has no other owner — but only when the
    /// cookie setting itself changes, not on every browser change: a zoom
    /// slider drag is not a reason for every open pane to rewrite the shared
    /// store's policy once per tick.
    private func applyCookiePolicy() {
        let accepts = Self.acceptsCookies(settings: settings, ownsDataStore: resolvedJar.isOwnedByPane)
        for tab in tabs { tab.engine.applyCookiePolicy(acceptsCookies: accepts) }
    }

    /// The cookie policy to put on the pane's store. A pane's own override
    /// counts only on a store the pane alone uses; on a shared one it would
    /// silently change every sibling's policy, so the shared value wins.
    public static func acceptsCookies(settings: SettingsStore, ownsDataStore: Bool) -> Bool {
        if !ownsDataStore, let layered = settings as? LayeredSettingsStore {
            return layered.fallback.get(UserSettings.browserAcceptsCookies)
        }
        return settings.get(UserSettings.browserAcceptsCookies)
    }

    /// What the pane itself follows of the settings. Everything an engine can
    /// change under a page — zoom, user agent, content rules — the engine
    /// follows on its own; the pane follows what needs the pane's state: the
    /// gate and the shield (which need the pause), the cookie policy (which
    /// needs the jar) and the jar (which needs a rebuild).
    private func observeSettings() {
        cancellables.removeAll()
        settings.changes
            .filter { $0.hasPrefix("browser.") }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] key in
                guard let self else { return }
                // A pane's layered store publishes its own overrides and only
                // the shared changes no override hides, so every key here is
                // one that took effect on this pane.
                self.eventLog.record(channel: "settings", event: "changed", decision: .info, detail: key)
                self.refreshInputGate()
                self.refreshActivationShield()
                self.refreshHiddenImages()
                // Only a setting the strip shows can change it.
                if BrowserPrivacyStatus.settingNames.contains(key) { self.refreshAddressRowControls() }
                if key == UserSettings.browserAcceptsCookies.name { self.applyCookiePolicy() }
                if key == UserSettings.browserTabsPositions.name { self.applyTabPositionsOverride() }
                if key == UserSettings.browserPrivacyStorageJar.name { self.storageJarSettingDidChange() }
                if key == UserSettings.browserAgentPrivacy.name { self.refreshPageWordFilter() }
                if BrowserAgentViews.refreshSettingNames.contains(key) { self.refreshAgentViews() }
            }
            .store(in: &cancellables)
        // The agent list changes what the agent receives on every page.
        NotificationCenter.default.publisher(for: .browserHiddenItemsDidChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshAgentViews() }
            .store(in: &cancellables)
        // A pane overriding the cookie setting hides the shared value's
        // changes from `settings`, but on a shared store it is the shared
        // value that applies, so it is followed here as well.
        paneSettings?.fallback.changes
            .filter { $0 == UserSettings.browserAcceptsCookies.name }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyCookiePolicy() }
            .store(in: &cancellables)
    }

    // MARK: - Storage jar

    /// The shared jar setting moved. A pane following it — no override of
    /// its own, not private — moves too, when the jar it would now resolve to
    /// is not the one it is on. A pane's own jar override is applied by its
    /// settings, not here: their close decides when a rebuild is due. While
    /// they are up nothing moves — not even a dropped override — and the last
    /// close compares what changed (spec section 4).
    private func storageJarSettingDidChange() {
        guard !isSettingsOpen else { return }
        guard resolvedJar.jar != nil else { return }
        if paneSettings?.hasOverride(UserSettings.browserPrivacyStorageJar) == true { return }
        guard needsRebuildForJar() else { return }
        rebuildEngine()
    }

    /// Whether the jar setting now names a different store from the one the
    /// engine is on. Answered without making a row: a jar not made yet is a
    /// different one by definition.
    func needsRebuildForJar() -> Bool {
        let wanted = settings.get(UserSettings.browserPrivacyStorageJar)
        guard let jars = paneContext.jars, wanted != .global else {
            return resolvedJar.jar != .global
        }
        // A jar this context cannot have resolves to a non-persistent store
        // under the same name; a pane already on that has nowhere to go.
        guard jars.canIsolate(wanted, context: paneContext) else {
            return !(resolvedJar.isFallback && resolvedJar.jar == wanted)
        }
        guard resolvedJar.jar == wanted else { return true }
        return jars.jarID(for: wanted, context: paneContext) != resolvedJar.jarID
    }

    /// Throws the engine away and makes a new one on the jar the settings
    /// resolve to now, on the page the old one was showing.
    ///
    /// Both engines fix a page's session store when the page is made, so
    /// moving jars is a new engine, not a property change. The old one is
    /// torn down exactly as a discarded pane's is, so it lets go of its store
    /// — WebKit will not remove a store a web view still holds.
    ///
    /// The old engine's back and forward history and any form a page had
    /// half filled in go with it. That is accepted rather than worked around:
    /// changing a pane's jar is rare and deliberate. Its downloads do not:
    /// the download manager owns them, and each finishes in the session it
    /// started in, so no jar's session is handed to another.
    public func rebuildEngine() {
        endSelectingItems(.close)
        selectingMode = nil
        let label = paneTitle
        // Removing the page drops a first responder it held to the window;
        // the new one takes it back, as does a paused pane's, whose page is
        // meant to be focused and frozen (spec section 7) — but only when
        // nothing else in the window holds the focus: a rebuild a global
        // setting caused must not pull the keyboard out of a terminal.
        let responder = viewIfLoaded?.window?.firstResponder
        let focusIsFree = responder == nil || responder === viewIfLoaded?.window
        let refocus = pageHolds(responder) || (isEventsPaused && focusIsFree)
        firstResponderObservation = nil
        cancellables.removeAll()
        // Where each tab was: a navigation still held for the old engine's
        // rules is where it was going, so it wins over the page it showed;
        // a tab never brought forward keeps the page it is waiting to load.
        // Each tab's console goes on to its new engine (`consoleLog`).
        let consoleLogs = tabs.map { $0.engine.consoleLog }
        let destinations = tabs.map { tab -> URL? in
            let shown = tab.engine.url.flatMap { $0 == Self.blankPage ? nil : $0 }
            return tab.engine.heldLoadURL ?? shown ?? tab.requestedURL ?? tab.pendingURL
        }
        // Each tab's name, too: a new engine has no title until its page
        // loads, and a tab behind the front one loads only when brought
        // forward, so without this it would be stored as New Tab.
        let titles = tabs.map { tab -> String? in
            guard let title = self.storedTitle(of: tab.engine), !title.isEmpty,
                  title != Self.blankPage.absoluteString else {
                return tab.storedTitle
            }
            return title
        }
        for tab in tabs {
            tab.engine.delegate = nil
            tab.engine.teardown()
            tab.engine.view.removeFromSuperview()
        }

        let jar = Self.resolveJar(settings: settings, context: paneContext, label: label, session: ephemeralSession)
        // Off an ephemeral jar, the session is let go, so private browsing
        // turned on again later starts clean rather than where it left off.
        if !jar.isEphemeral { ephemeralSession = BrowserEphemeralSession() }
        let capturesConsole = settings.get(UserSettings.browserPrivacyConsoleCapture)
        resolvedJar = jar
        self.capturesConsole = capturesConsole
        builtConstructionSettings = BrowserSettings.constructionSnapshot(in: settings)
        jarLabel = jar.jarID == nil ? nil : label
        paneContext.jars?.noteUse(of: jar.jarID, by: self)
        for (index, tab) in tabs.enumerated() {
            let destination = destinations[index]
            // What the old engine captured is not the new one's to report
            // when capture is now off.
            let made = makeEngine(configuration(
                consoleLog: capturesConsole ? consoleLogs[index] : BrowserConsoleLog()))
            let old = tab.engine
            tab.engine = made
            tab.storedTitle = titles[index]
            tab.resetVisit()
            // The new engine loads the page itself; no page or script opened it.
            tab.becomePanesOwn()
            wireEngine(of: tab)
            onEngineMade?(made)
            tabObserver?.pane(self, didReplaceTab: old, with: made)
            tab.content.show(made.view)
            // The tab in front loads now (below); the others when brought
            // forward. A tab that was on nothing comes back on nothing.
            tab.pendingURL = destination ?? (tab === activeTab ? nil : Self.blankPage)
            // The destination above already weighed the request; left behind,
            // a failed or stopped load's URL would outrank it when the tab
            // list is stored while the new engine has not reported a page.
            tab.requestedURL = nil
        }
        engine = activeTab.engine
        builtAutomation?.retarget(to: engine, console: engine.consoleLog)
        builtAutomation?.isConsoleCaptureOn = capturesConsole
        applyCookiePolicy()
        observeSettings()
        eventLog.record(channel: "settings", event: "rebuild", decision: .info, detail: jar.jar?.rawValue ?? "private")
        recordJarFallback(jar)

        guard isViewLoaded else { return }
        browserEngineTitleDidChange(engine)
        browserEngineHistoryDidChange(engine)
        if view.window != nil { observeFirstResponder() }
        if refocus { view.window?.makeFirstResponder(engine.view) }
        let destination = activeTab.pendingURL ?? restorationURL
        activeTab.pendingURL = nil
        startLoad(destination, in: activeTab)
    }

    /// What every engine the pane makes now is made from, with a console log
    /// of its own.
    private var currentConfiguration: BrowserEngineConfiguration {
        configuration(consoleLog: BrowserConsoleLog())
    }

    private func configuration(consoleLog: BrowserConsoleLog, extensionPageURL: URL? = nil)
        -> BrowserEngineConfiguration {
        BrowserEngineConfiguration(
            settings: settings, consoleLog: consoleLog, jar: resolvedJar, capturesConsole: capturesConsole,
            extensionPageURL: extensionPageURL)
    }

    /// The base address of the running web extension whose page `url` is,
    /// `nil` for any other address, for a WebKit pane.
    private func extensionPageScope(for url: URL, engine tabEngine: BrowserEngine) -> URL? {
        guard tabEngine is WebKitBrowserEngine else { return nil }
        if #available(macOS 15.4, *) {
            return SafariExtensionHost.extensionContext(forPage: url, jar: resolvedJar)?.baseURL
        }
        return nil
    }

    /// Keeps the pane jar's row named after the page, so a list of jars says
    /// what each was for after its pane is gone.
    ///
    /// At most once per committed navigation (`BrowserJarLabelGate`), so a
    /// page that keeps retitling itself does not keep writing the database.
    private func updateJarLabel(finished: Bool) {
        guard resolvedJar.jar == .pane, let jarID = resolvedJar.jarID, let jars = paneContext.jars else { return }
        guard let label = jarLabelGate.label(
            pageTitle: storedTitle(of: engine), fallback: paneTitle, finished: finished, current: jarLabel
        ) else { return }
        jarLabel = label
        jars.updateLabel(jarID: jarID, label: label)
    }

    /// Forgets visits older than the retention setting allows. Run as the
    /// pane comes up, so an old history shrinks without anyone opening the
    /// panel to ask it to.
    private func pruneHistory() {
        guard let history, let cutoff = settings.get(UserSettings.browserHistoryRetention).cutoff() else { return }
        Task { [logger] in
            do {
                try await history.removeVisits(before: cutoff)
            } catch {
                logger.error("browser history prune failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: - View

    open override func loadView() {
        let root = ThemedBackgroundView(role: .windowBackground)
        view = root

        configureButton(
            backButton, symbol: "chevron.left", label: "Back", toolTip: "Go Back", action: #selector(goBack))
        configureButton(
            forwardButton, symbol: "chevron.right", label: "Forward", toolTip: "Go Forward",
            action: #selector(goForward))
        configureButton(
            reloadButton, symbol: "arrow.clockwise", label: "Reload", toolTip: "Reload Page",
            action: #selector(reload))
        configureButton(
            newTabButton, symbol: "plus", label: "New Tab", toolTip: "Open a New Tab",
            action: #selector(newTab(_:)))
        newTabButton.setAccessibilityIdentifier("browser.newtab")
        // Among tabs, a bare glyph, as a browser draws its new-tab control.
        newTabButton.isBordered = false

        addressField.placeholderString = "Enter an address"
        addressField.target = self
        addressField.action = #selector(navigateToTypedAddress)
        // Enter navigates; clicking elsewhere must not, or a half-typed address
        // would load the moment the user reached for the page.
        (addressField.cell as? NSTextFieldCell)?.sendsActionOnEndEditing = false
        addressField.lineBreakMode = .byTruncatingTail
        addressField.usesSingleLineMode = true
        addressField.setAccessibilityIdentifier("browser.address")
        // The placeholder is not spoken once the field holds a URL, so
        // VoiceOver read the address with no name for the field.
        addressField.setAccessibilityLabel("Address")
        addressField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        addressField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        addressBox.hideItemsButton.target = self
        addressBox.hideItemsButton.action = #selector(hideItemsButtonClicked(_:))
        hideFromAgentButton.target = self
        hideFromAgentButton.action = #selector(hideFromAgentButtonClicked(_:))
        updateHideItemsAvailability()
        configureInstalledBar()
        downloadsButton.target = self
        downloadsButton.action = #selector(downloadsButtonClicked(_:))
        refreshDownloadsButton()
        let bar = NSStackView(views: [
            backButton, forwardButton, reloadButton, addressBox, downloadsButton, refusalNotice, drivenBadge,
            installedBar, menuButton
        ])
        bar.orientation = .horizontal
        bar.alignment = .centerY
        bar.spacing = 4
        bar.edgeInsets = Self.barInsets
        bar.translatesAutoresizingMaskIntoConstraints = false
        // A hidden control gives back its space, so a bar whose engine draws
        // its own toolbar is only as wide and tall as the badges it shows.
        bar.detachesHiddenViews = true

        addressBar = bar
        badgeObservations = [drivenBadge, refusalNotice].map { badge in
            badge.observe(\.isHidden) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.refreshBarInsets() }
            }
        }
        let strip = NSStackView(views: [privacyStrip, agentViewBox, secretsButton, privacySettingsButton])
        strip.spacing = 0
        strip.detachesHiddenViews = true
        strip.setCustomSpacing(12, after: agentViewBox)
        strip.setCustomSpacing(8, after: secretsButton)
        strip.edgeInsets = NSEdgeInsets(top: 0, left: 8, bottom: 0, right: 12)
        strip.alignment = .centerY
        strip.setAccessibilityIdentifier("browser.privacy-strip-row")
        privacyStripRow = strip
        let rows = NSStackView(views: [bar, strip])
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 0
        rows.detachesHiddenViews = true
        rows.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            bar.widthAnchor.constraint(equalTo: rows.widthAnchor),
            strip.widthAnchor.constraint(equalTo: rows.widthAnchor),
            // As tall as the address row it sits under.
            strip.heightAnchor.constraint(
                equalToConstant: BrowserAddressBox.height + Self.barInsets.top + Self.barInsets.bottom)
        ])
        strip.isHidden = true
        refreshAddressRowControls()
        installTabStrip(addressBar: rows)
    }

    /// The strip's row, hidden with the toggle off.
    private weak var privacyStripRow: NSView?
    /// The Agent view control (`browser.agent-view`, spec section 2.4), last
    /// in the strip's row: the front tab's mode.
    private(set) lazy var agentViewControl = NSSegmentedControl.browserAgentViewControl(
        target: self, action: #selector(agentViewControlChanged(_:)))
    /// The Agent view control in a bordered box of its own, padded, so it
    /// reads as the one control that changes what the pane shows rather than
    /// one more privacy item.
    private(set) lazy var agentViewBox: NSView = {
        let box = NSView()
        box.translatesAutoresizingMaskIntoConstraints = false
        box.wantsLayer = true
        box.layer?.cornerRadius = 8
        box.layer?.borderWidth = 1
        box.layer?.borderColor = NSColor.separatorColor.cgColor
        let control = agentViewControl
        control.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(control)
        NSLayoutConstraint.activate([
            control.topAnchor.constraint(equalTo: box.topAnchor, constant: 3),
            control.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -3),
            control.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 8),
            control.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -8)
        ])
        box.setContentHuggingPriority(.required, for: .horizontal)
        box.setContentCompressionResistancePriority(.required, for: .horizontal)
        box.setAccessibilityIdentifier("browser.agent-view-box")
        return box
    }()
    /// The items `privacyStrip` last drew, so a refresh that changes none of
    /// them leaves its views alone.
    private var itemsInStrip: [BrowserPrivacyStatus.Item] = []

    private func configureInstalledBar() {
        configureButton(
            privacyButton, symbol: "eye", label: "Privacy", toolTip: "Show This Tab's Privacy Settings",
            action: #selector(showPrivacyDialog))
        privacyButton.setAccessibilityIdentifier("browser.privacy")
        configureButton(
            privacySettingsButton, symbol: "gearshape", label: "Privacy Settings",
            toolTip: "Show This Tab's Privacy Settings", action: #selector(showPrivacyDialog))
        privacySettingsButton.setAccessibilityIdentifier("browser.privacy-settings")
        // Both open the privacy popover, which builds a whole settings panel:
        // an accessibility press is answered before it is built.
        privacyButton.answersAccessibilityPressFirst = true
        privacySettingsButton.answersAccessibilityPressFirst = true
        configureButton(
            secretsButton, symbol: "key", label: "Secrets", toolTip: "Show the Secrets Window",
            action: #selector(showSecretsWindow))
        secretsButton.setAccessibilityIdentifier("browser.privacy-strip.secrets")
        for button in [privacySettingsButton, secretsButton] {
            button.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        configureButton(
            menuButton, symbol: "line.3.horizontal", label: "Browser Menu", toolTip: "Show Browser Menu",
            action: #selector(showBrowserMenu(_:)))
        menuButton.setAccessibilityIdentifier("browser.menu")
        for button in [privacyButton, menuButton] {
            button.isBordered = false
        }
        installedBar.setViews([privacyButton], in: .leading)
        installedBar.orientation = .horizontal
        // Every installed button stays: a stack view otherwise detaches the
        // trailing ones first when the row is short of room.
        for button in installedBar.views {
            installedBar.setVisibilityPriority(.mustHold, for: button)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        installedBar.spacing = 8
        installedBar.alignment = .centerY
        installedBar.setAccessibilityIdentifier("browser.installed-buttons")
        installedBar.setContentHuggingPriority(.required, for: .horizontal)
    }

    /// Brings the installed buttons and the strip up to date with the pane's
    /// settings and pause state. The strip's views are rebuilt only while it
    /// shows and only when its items changed; a hidden strip is rebuilt the
    /// moment it is shown again, since `itemsInStrip` still holds what it
    /// last drew.
    func refreshAddressRowControls() {
        let items = BrowserPrivacyStatus.items(
            settings: settings, isPaused: isEventsPaused, agentPrivacy: agentPrivacy(),
            cookiesLocked: !wouldOwnDataStore(under: settings))
        // Green while any privacy setting is in force, the same green as the
        // toolbar items that are, so the state shows with the toolbar hidden.
        // The symbol changes too (a slashed eye), so the state never rests on
        // colour alone.
        let protecting = BrowserPrivacyStatus.isAnyProtecting(items)
        privacyButton.contentTintColor = protecting ? BrowserPrivacyStripStyle.protectingColor : nil
        let symbol = protecting ? "eye.slash" : "eye"
        if privacyButton.image?.name() != symbol {
            privacyButton.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Privacy")
            privacyButton.image?.setName(symbol)
        }
        privacyButton.setAccessibilityValue(isEventsPaused ? "paused" : "active")
        secretsButton.isHidden = privacyVault == nil
        placePrivacyButton()
        guard settings.get(UserSettings.browserPrivacyShowToolbar) else { return }
        guard items != itemsInStrip else { return }
        itemsInStrip = items
        rebuildPrivacyStrip(items)
    }

    /// The three groups, each with its buttons, Hide from Agent last in
    /// Agents, and an equal gap after each group (the last one before the
    /// Agent view control), so the groups spread evenly across the row.
    private func rebuildPrivacyStrip(_ items: [BrowserPrivacyStatus.Item]) {
        for view in privacyStrip.arrangedSubviews { privacyStrip.removeView(view) }
        hideFromAgentButton.removeFromSuperview()
        var spacers: [NSView] = []
        for group in BrowserPrivacyStatus.Group.allCases {
            let groupView = BrowserPrivacyStripGroupView(group: group)
            for item in items where item.group == group {
                groupView.addArrangedSubview(BrowserPrivacyStripButton(
                    item: item, target: self, action: #selector(privacyStripItemClicked(_:))))
            }
            if group == .agents { groupView.addArrangedSubview(hideFromAgentButton) }
            privacyStrip.addArrangedSubview(groupView)
            let spacer = NSView()
            spacer.translatesAutoresizingMaskIntoConstraints = false
            spacer.setContentHuggingPriority(.init(1), for: .horizontal)
            spacer.widthAnchor.constraint(greaterThanOrEqualToConstant: 8).isActive = true
            privacyStrip.addArrangedSubview(spacer)
            spacers.append(spacer)
        }
        for spacer in spacers.dropFirst() {
            spacer.widthAnchor.constraint(equalTo: spacers[0].widthAnchor).isActive = true
        }
    }

    /// A privacy toolbar item: All Events pauses or resumes every event, a
    /// multi-value item pops up its choices, and the rest toggle their
    /// setting in this pane's settings.
    @objc func privacyStripItemClicked(_ sender: BrowserPrivacyStripButton) {
        let item = sender.item
        if item.lockedReason != nil {
            showPrivacyDialog()
        } else if item.kind == .allEvents {
            setEventsPaused(!isEventsPaused)
        } else if !item.choices.isEmpty {
            sender.popUp(sender.choicesMenu(target: self, action: #selector(privacyStripChoiceSelected(_:))))
        } else {
            BrowserPrivacyStatus.toggle(item.kind, in: settings)
        }
    }

    /// A choice from a multi-value item's menu.
    @objc func privacyStripChoiceSelected(_ sender: NSMenuItem) {
        guard let tag = sender.representedObject as? BrowserPrivacyStripButton.ChoiceTag else { return }
        BrowserPrivacyStatus.choose(tag.value, for: tag.kind, in: settings)
    }

    /// The privacy button sits at the toolbar's leading edge while the
    /// toolbar shows, and in the address bar while it does not.
    private func placePrivacyButton() {
        guard let row = privacyStripRow as? NSStackView else { return }
        let shown = settings.get(UserSettings.browserPrivacyShowToolbar)
        row.isHidden = !shown
        // In the toolbar the eye only shows the state; the gear opens the
        // settings. In the address bar it is the way to them.
        privacyButton.action = shown ? nil : #selector(showPrivacyDialog)
        privacyButton.toolTip = shown ? "This Tab's Privacy" : "Show This Tab's Privacy Settings"
        if shown {
            guard privacyButton.superview !== row else { return }
            installedBar.removeView(privacyButton)
            row.insertView(privacyButton, at: 0, in: .leading)
        } else {
            guard privacyButton.superview !== installedBar else { return }
            row.removeView(privacyButton)
            installedBar.insertView(privacyButton, at: 0, in: .leading)
            installedBar.setVisibilityPriority(.mustHold, for: privacyButton)
        }
    }

    @objc func showPrivacyDialog() {
        let fromToolbar = settings.get(UserSettings.browserPrivacyShowToolbar)
        // Built on the next turn of the run loop, after the click that sent
        // this has finished. An accessibility press is answered before the
        // click (`answersAccessibilityPressFirst`): deferring here alone was
        // not enough, because the click's own highlight loop ran this block
        // inside the request, and the client was answered -25205 (cannot
        // complete) though the popover opened.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            BrowserPrivacySettingsDialog.present(
                for: self, from: fromToolbar ? self.privacySettingsButton : self.privacyButton)
        }
    }

    @objc func showSecretsWindow() {
        guard let privacyVault else { return }
        SecretsWindowController.show(vault: privacyVault)
    }

    /// The address box's "Hide distracting items": stops user-list selecting
    /// while it runs, closes the popover when it is open (the toggle), and
    /// otherwise opens the hidden-items popover for the front page.
    @objc func hideItemsButtonClicked(_ sender: Any?) {
        if let mode = selectingMode, mode.isActive, mode.list == .user {
            mode.end(.stop)
            return
        }
        if hiddenItemsPopover?.closesOnAnchorClick(NSApp.currentEvent) == true {
            hiddenItemsPopover = nil
            return
        }
        Task { [weak self] in
            guard let self, let store = await self.openHiddenItemsStore() else { return }
            let popover = BrowserHiddenItemsPopover(list: .user, store: store, url: self.engine.url) { [weak self] in
                self?.beginSelectingItems(store: store)
            }
            self.hiddenItemsPopover = popover
            popover.show(relativeTo: self.addressBox.hideItemsButton)
        }
    }

    /// The privacy toolbar's "Hide elements from agent": stops agent-list
    /// selecting while it runs, closes its popover when it is open (the
    /// toggle), and otherwise shows its menu.
    @objc func hideFromAgentButtonClicked(_ sender: Any?) {
        if let mode = selectingMode, mode.isActive, mode.list == .agent {
            mode.end(.stop)
            return
        }
        if agentItemsPopover?.closesOnAnchorClick(NSApp.currentEvent) == true {
            agentItemsPopover = nil
            return
        }
        let menu = BrowserHideFromAgentButton.makeMenu(
            target: self, select: #selector(selectItemsToHideFromAgent(_:)),
            list: #selector(showHiddenFromAgent(_:)))
        hideFromAgentButton.popUp(menu)
    }

    /// "Select Items to Hide from the Agent": agent-list selecting on the
    /// view showing, the live page or the Agent preview.
    @objc func selectItemsToHideFromAgent(_ sender: Any?) {
        Task { [weak self] in
            guard let self, let store = await self.openHiddenItemsStore() else { return }
            self.beginSelectingItems(store: store, list: .agent)
        }
    }

    /// "Hidden from the Agent…": the agent list's popover for the front page.
    @objc func showHiddenFromAgent(_ sender: Any?) {
        Task { [weak self] in
            guard let self, let store = await self.openHiddenItemsStore() else { return }
            let popover = BrowserHiddenItemsPopover(list: .agent, store: store, url: self.engine.url) { [weak self] in
                self?.beginSelectingItems(store: store, list: .agent)
            }
            self.agentItemsPopover = popover
            popover.show(relativeTo: self.hideFromAgentButton)
        }
    }

    /// The two hide-items buttons are off on a page with no site (`file:`,
    /// `about:`, `data:`), where an entry could only be saved for every
    /// site. A button stays on while its own selecting runs, as the stop
    /// control. Its tooltip is kept either way.
    func updateHideItemsAvailability() {
        let canSelect = BrowserSelectingMode.canSelect(on: engine.url)
        let selecting = selectingMode?.isActive == true ? selectingMode?.list : nil
        addressBox.hideItemsButton.isEnabled = canSelect || selecting == .user
        hideFromAgentButton.isEnabled = canSelect || selecting == .agent
    }

    private func closeHiddenItemsPopovers() {
        hiddenItemsPopover?.popover.close()
        hiddenItemsPopover = nil
        agentItemsPopover?.popover.close()
        agentItemsPopover = nil
    }

    /// The shared store, awaited rather than blocked on: a button pressed
    /// while the launch open runs waits for it without stalling the app.
    func openHiddenItemsStore() async -> (any BrowserHiddenItemsStoring)? {
        guard let store = await BrowserHiddenItemsStore.currentStore() else {
            Self.logger.error("hidden items: no store is open")
            RefusalFeedback.refuse()
            return nil
        }
        return store
    }

    /// Starts selecting for `list` on the front page. Only a WebKit page can
    /// be picked from; any other engine beeps. The user list picks on the
    /// live page, so it beeps while an agent view covers it; the agent list picks on the Agent preview while it shows
    /// and on the live page otherwise. Agent source has nothing to pick, so
    /// it beeps. One selecting mode per pane: a mode for another engine,
    /// list or view ends before the new one begins.
    func beginSelectingItems(store: any BrowserHiddenItemsStoring, list: BrowserHiddenItemList = .user) {
        guard let webKit = engine as? WebKitBrowserEngine, BrowserSelectingMode.canSelect(on: engine.url) else {
            RefusalFeedback.refuse()
            return
        }
        var preview: BrowserAgentPreviewViewController?
        // The user list picks on the live page, which an agent view covers.
        if list == .user, agentViewMode != .website {
            RefusalFeedback.refuse()
            return
        }
        if list == .agent {
            switch agentViewMode {
            case .website: break
            case .agentPreview: preview = activeAgentViews?.preview
            case .agentSource:
                RefusalFeedback.refuse()
                return
            }
        }
        let view: BrowserSelectingMode.View = preview == nil ? .website : .agentPreview
        let button: BrowserHideItemsButton = list == .agent ? hideFromAgentButton : addressBox.hideItemsButton
        if let mode = selectingMode, mode.engine === webKit, mode.list == list, mode.view == view,
           mode.preview === preview {
            mode.begin()
            return
        }
        selectingMode?.end(.close)
        selectingMode = BrowserSelectingMode(
            engine: webKit, store: store, list: list, button: button, preview: preview, settings: settings)
        selectingMode?.begin()
    }

    /// One pick from the page's context menu, straight to its dialog for
    /// `list`, without the picker; a selecting mode already running ends
    /// first, so a pane never has two.
    func pickOnceForHiding(
        _ candidate: BrowserPickCandidate, list: BrowserHiddenItemList, store: any BrowserHiddenItemsStoring,
        preview: BrowserAgentPreviewViewController?
    ) {
        guard let webKit = engine as? WebKitBrowserEngine else {
            RefusalFeedback.refuse()
            return
        }
        let button: BrowserHideItemsButton = list == .agent ? hideFromAgentButton : addressBox.hideItemsButton
        selectingMode?.end(.close)
        selectingMode = BrowserSelectingMode(
            engine: webKit, store: store, list: list, button: button, preview: preview, settings: settings)
        selectingMode?.pickOnce(candidate)
    }

    /// Ends selecting for `reason`; with `ended`, only when that is the
    /// engine selecting runs on.
    private func endSelectingItems(_ reason: BrowserSelectingMode.EndReason, on ended: BrowserEngine? = nil) {
        guard let mode = selectingMode else { return }
        if let ended, mode.engine !== ended { return }
        mode.end(reason)
    }

    /// Pops the pane's menu (Pause Events, Settings…, Show Browser Log) under
    /// the menu button.
    @objc func showBrowserMenu(_ sender: NSButton) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        makePaneMenuItems().forEach(menu.addItem)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 4), in: sender)
    }

    /// Hides the pane's navigation controls when the engine draws its own
    /// toolbar (Chrome's, with the extension actions on it): two address
    /// bars would be one too many. The badges stay, since only the pane
    /// knows it is paused or being driven.
    private func applyToolbarOwnership() {
        let hidden = engine.providesOwnToolbar
        [backButton, forwardButton, reloadButton, addressBox].forEach { $0.isHidden = hidden }
        refreshDownloadsButton()
        refreshBarInsets()
    }

    // MARK: - Downloads button

    /// Shows the Downloads button while the host keeps a download history
    /// and the pane draws its own address row, following the manager's
    /// running downloads; hides it and stops following otherwise.
    func refreshDownloadsButton() {
        let shows = downloadHistory != nil && !engine.providesOwnToolbar
        downloadsButton.isHidden = !shows
        guard shows else {
            downloadsObservation = nil
            downloadsPopover?.popover.performClose(nil)
            downloadsPopover = nil
            return
        }
        if downloadsObservation == nil {
            downloadsObservation = downloadManager.addObserver { [weak self] _ in
                guard let self else { return }
                self.downloadsButton.showRunning(self.downloadManager.running.count)
            }
        }
        downloadsButton.showRunning(downloadManager.running.count)
    }

    /// The Downloads button: closes the popover when it is open (the
    /// toggle), and otherwise opens it under the button.
    @objc func downloadsButtonClicked(_ sender: Any?) {
        if downloadsPopover?.closesOnAnchorClick(NSApp.currentEvent) == true { return }
        let popover = downloadsPopover ?? BrowserDownloadsPopover(manager: downloadManager, history: downloadHistory)
        downloadsPopover = popover
        popover.show(relativeTo: downloadsButton)
    }

    private static let barInsets = NSEdgeInsets(top: 6, left: 8, bottom: 6, right: 8)

    /// A bar with nothing visible in it collapses to nothing, insets
    /// included, so the page starts right under the tabs.
    private func refreshBarInsets() {
        guard let bar = addressBar else { return }
        let showsAnything = bar.arrangedSubviews.contains { !$0.isHidden }
        bar.edgeInsets = showsAnything ? Self.barInsets : NSEdgeInsets()
    }

    /// Fills the pane with the tab strip, with every tab in it and the
    /// remembered one in front, and the address bar in the strip's slot
    /// between its tabs and the page: tabs, then address bar, then page, as a
    /// browser stacks them. The strip holds the bar strongly from here on;
    /// `addressBar` is only this pane's weak handle on it.
    private func installTabStrip(addressBar bar: NSView) {
        // Every tab's engine is the same kind, so whether the pane's own
        // navigation controls show is decided once, here.
        applyToolbarOwnership()
        addChild(tabStrip)
        // The address and privacy rows stay over the page wherever the tabs
        // are: the centre's top row, not a row tied to the top bar.
        tabStrip.setTopAccessory(bar)
        placeNewTabButton()
        let strip = tabStrip.view
        strip.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(strip)
        NSLayoutConstraint.activate([
            strip.topAnchor.constraint(equalTo: view.topAnchor),
            strip.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            strip.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        // The strip activates the first tab it is given; which tab comes
        // forward is decided here, once, rather than by that.
        let front = activeTab
        isInstallingTabs = true
        for tab in tabs {
            tabStrip.addTab(.init(id: tab.id, title: tabTitle(for: tab), viewController: tab.content,
                                  accessibilityKey: tab.accessibilityKey),
                            on: tabStrip.primaryEdge)
        }
        tabStrip.selectTab(id: front.id, on: tabStrip.primaryEdge)
        isInstallingTabs = false
        activate(front)
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        // The engine reports changes from here on; what is already true is
        // read once now.
        browserEngineTitleDidChange(engine)
        browserEngineAddressDidChange(engine)
        browserEngineHistoryDidChange(engine)
        pruneHistory()
        loadPendingPage(of: activeTab)
    }

    /// A pane that appears — opened, or its tab brought forward — is the one
    /// the user is now looking at, and the window's first responder is
    /// followed from here on, so clicking into the page or tabbing into it
    /// makes this the most recently focused Browser pane too.
    open override func viewDidAppear() {
        super.viewDidAppear()
        BrowserPaneFocus.shared.note(self)
        observeFirstResponder()
        observeWindow()
        observePageWindow()
    }

    open override func viewDidDisappear() {
        super.viewDidDisappear()
        firstResponderObservation = nil
        pageHeldFirstResponder = nil
        windowObservers.forEach { NotificationCenter.default.removeObserver($0) }
        windowObservers = []
        pageWindowObservers.forEach { NotificationCenter.default.removeObserver($0) }
        pageWindowObservers = []
    }

    /// Whether `responder` is the page: the engine's view or a view inside it,
    /// or, for an engine whose page has a window of its own, that window
    /// being key, since its responders are never the pane window's.
    private func pageHolds(_ responder: NSResponder?) -> Bool {
        if engine.pageWindow?.isKeyWindow == true { return true }
        guard let view = responder as? NSView else { return false }
        return view === engine.view || view.isDescendant(of: engine.view)
    }

    /// Follows the key-ness of the engine's own page window, when it has
    /// one: clicking into a Chrome pane makes Chrome's window key, never the
    /// pane window's first responder. Observed for every window and matched
    /// on arrival, because the page window comes after the pane appears and
    /// changes with each engine rebuild.
    private func observePageWindow() {
        pageWindowObservers.forEach { NotificationCenter.default.removeObserver($0) }
        let center = NotificationCenter.default
        pageWindowObservers = [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification].map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let window = note.object as? NSWindow
                MainActor.assumeIsolated {
                    guard let self, let window, window === self.engine.pageWindow else { return }
                    self.pageWindowKeyDidChange(isKey: name == NSWindow.didBecomeKeyNotification)
                }
            }
        }
    }

    private func pageWindowKeyDidChange(isKey: Bool) {
        if isKey != pageHeldFirstResponder {
            pageHeldFirstResponder = isKey
            eventLog.record(
                channel: "window", event: "firstResponder", decision: .info,
                detail: isKey ? "page" : "outside the page")
        }
        if isKey { BrowserPaneFocus.shared.note(self) }
    }

    private func observeFirstResponder() {
        firstResponderObservation = view.window?.observe(\.firstResponder, options: [.new]) { [weak self] window, _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let pageHolds = self.pageHolds(window.firstResponder)
                if pageHolds != self.pageHeldFirstResponder {
                    self.pageHeldFirstResponder = pageHolds
                    self.eventLog.record(
                        channel: "window", event: "firstResponder", decision: .info,
                        detail: pageHolds ? "page" : "outside the page")
                }
                guard pageHolds else { return }
                BrowserPaneFocus.shared.note(self)
            }
        }
    }

    /// Follows the window's key and occlusion state into the log: both
    /// decide what the page can tell about its own focus and visibility.
    private func observeWindow() {
        windowObservers.forEach { NotificationCenter.default.removeObserver($0) }
        windowObservers = []
        guard let window = view.window else { return }
        let center = NotificationCenter.default
        let events: [(Notification.Name, String)] = [
            (NSWindow.didBecomeKeyNotification, "becameKey"),
            (NSWindow.didResignKeyNotification, "resignedKey"),
            (NSWindow.didChangeOcclusionStateNotification, "occlusion")
        ]
        windowObservers = events.map { name, event in
            center.addObserver(forName: name, object: window, queue: .main) { [weak self, weak window] _ in
                MainActor.assumeIsolated {
                    let visible = window?.occlusionState.contains(.visible) == true
                    let detail = event == "occlusion" ? (visible ? "visible" : "occluded") : ""
                    self?.eventLog.record(channel: "window", event: event, decision: .info, detail: detail)
                }
            }
        }
    }

    /// One gate decision into the log. A withheld event the agent sent says
    /// so, since that only happens while the agent is paused too.
    private func recordInput(
        _ channel: BrowserInputChannel, _ event: String, delivered: Bool, synthesized: Bool, detail: String
    ) {
        let decision: BrowserEventLogEntry.Decision = !delivered ? .withheld : synthesized ? .synthesized : .delivered
        let shown = synthesized && !delivered ? (detail.isEmpty ? "agent" : "agent " + detail) : detail
        eventLog.record(channel: channel.rawValue, event: event, decision: decision, detail: shown)
    }

    /// A navigation into the log, by host: a path or query can carry a token.
    private func recordNavigation(_ event: String, of engine: BrowserEngine, error: Error? = nil) {
        var detail = engine.url?.host ?? ""
        if let error { detail += (detail.isEmpty ? "" : " ") + "error \((error as NSError).code)" }
        eventLog.record(channel: "navigation", event: event, decision: .info, detail: detail)
    }

    /// The + follows the last tab on a top or bottom bar, where a browser's
    /// new-tab control sits. A side bar has no room after its last tab, so
    /// with the tabs down a side it joins the address row, after Reload.
    private func placeNewTabButton() {
        guard let bar = addressBar else { return }
        let edge = tabStrip.primaryEdge
        let target: Edge? = edge.isVertical ? nil : edge
        let inBar = newTabButton.superview === bar
        guard target != newTabButtonEdge || (target == nil && !inBar) else { return }
        // Off the old bar first: a bar taking its accessory away removes it
        // from whatever superview it has, which must not be the new one.
        if let old = newTabButtonEdge { tabStrip.setTrailingAccessory(nil, for: old) }
        if inBar { bar.removeView(newTabButton) }
        newTabButtonEdge = target
        if let target {
            tabStrip.setTrailingAccessory(newTabButton, for: target)
        } else {
            let index = bar.arrangedSubviews.firstIndex(of: reloadButton).map { $0 + 1 } ?? 0
            bar.insertArrangedSubview(newTabButton, at: index)
        }
        refreshBarInsets()
    }

    /// One of the pane's toolbar buttons: `label` is its symbol's
    /// accessibility description and names its identifier
    /// (`browser.<label>`, which UI tests and automation address, so it stays
    /// put); `toolTip` names what pressing it does ("Reload Page"), since
    /// every toolbar button has one.
    private func configureButton(
        _ button: NSButton, symbol: String, label: String, toolTip: String, action: Selector
    ) {
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        button.imagePosition = .imageOnly
        button.bezelStyle = .texturedRounded
        button.isBordered = true
        button.toolTip = toolTip
        button.target = self
        button.action = action
        button.setAccessibilityIdentifier("browser." + label.lowercased())
        button.setContentHuggingPriority(.required, for: .horizontal)
    }

    private func file(_ title: String, againstVisit visitID: Int64) {
        guard let history else { return }
        Task { [logger] in
            do {
                try await history.updateTitle(ofVisit: visitID, to: title)
            } catch {
                logger.error("browser history title update failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Writes the address the pane will reopen on. Once per committed
    /// navigation rather than on every change of the engine's address — a
    /// redirect chain or a fragment change reports several — and only when it
    /// differs from what is remembered, since the store is a database write.
    private func rememberAddress() {
        // Until the first commit an engine reports no page at all; the page it
        // was asked for stands in, and with neither there is nothing new to
        // say — erasing the stored address then would lose it to a relaunch.
        guard let current = engine.url ?? activeTab.requestedURL else { return }
        let address = current == Self.blankPage ? nil : current.absoluteString
        guard address != store.paneStateValue(forKey: Self.addressKey) else { return }
        store.setPaneStateValue(address, forKey: Self.addressKey)
    }

    /// The one gate every visit passes: Record history on, and the pane not
    /// in private browsing. `paneIsPrivate` is the pane's own state — the jar
    /// it was made on — never the live setting, which a pane opened before
    /// the change does not follow (`history-recording-gate`).
    static func recordsHistory(globalRecords: Bool, paneIsPrivate: Bool) -> Bool {
        globalRecords && !paneIsPrivate
    }

    /// Whether the host gave this pane anywhere to record visits; Record
    /// history's row says so when it has none.
    var hasHistoryStore: Bool { history != nil }

    /// Files the page that just finished loading in `tab`. Only pages, only
    /// when the setting says so, and never the blank page.
    private func recordVisit(in tab: BrowserTab) {
        tab.currentVisitID = nil
        tab.visitGeneration += 1
        let engine = tab.engine
        // Private browsing keeps nothing once the window closes, history
        // included, whatever the history setting says.
        guard let history,
              Self.recordsHistory(
                  globalRecords: settings.get(UserSettings.browserRecordsHistory),
                  paneIsPrivate: resolvedJar.isPrivateBrowsing
              ),
              let url = engine.url, url != Self.blankPage else { return }
        let generation = tab.visitGeneration
        let title = storedTitle(of: engine) ?? ""
        Task { [weak self, weak tab, logger] in
            do {
                let visitID = try await history.record(url, title: title, at: Date())
                guard let self, let tab, tab.visitGeneration == generation, tab.engine === engine else { return }
                tab.currentVisitID = visitID
                // A title that arrived while the row was being written found
                // no row to be filed against; file it now.
                if let later = self.storedTitle(of: engine), !later.isEmpty, later != title {
                    self.file(later, againstVisit: visitID)
                }
            } catch {
                logger.error("browser history record failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: - Actions

    @objc private func navigateToTypedAddress() {
        if let shownAddress, shownAddress.text == addressField.stringValue, shownAddress.url != Self.blankPage {
            load(shownAddress.url)
            return
        }
        // The field shows the stand-ins, so what is sent is revealed first,
        // whole words only, so an alias inside a host is not rewritten.
        let typed = pageWordFilter?.revealing(addressField.stringValue, wholeWords: true) ?? addressField.stringValue
        // Read before the address rules, which refuse an entry with spaces
        // in it, and a script usually has some.
        if let source = Self.javaScriptSource(typed: typed) {
            runTypedJavaScript(source)
            return
        }
        guard let url = Self.resolveAddress(typed) else {
            // What was typed is the user's, and may be anything; it stays out
            // of the public log.
            logger.info("browser pane refused address: \(self.addressField.stringValue, privacy: .private)")
            return
        }
        load(url)
    }

    /// The script a typed `javascript:` address carries, percent-decoded as
    /// a bookmarklet's is, and empty for an empty script; `nil` for any other
    /// entry. Every `javascript:` entry takes the script path, so none ever
    /// reaches `resolveAddress` and is loaded as a URL past the gate.
    static func javaScriptSource(typed entry: String) -> String? {
        let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
        let scheme = "javascript:"
        guard trimmed.lowercased().hasPrefix(scheme) else { return nil }
        let raw = String(trimmed.dropFirst(scheme.count))
        return (raw.removingPercentEncoding ?? raw).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A `javascript:` address typed in the address bar runs in the page in
    /// front only while Developer ▸ Allow JavaScript from Smart Search field
    /// is on and the pane's JavaScript (Behavior > Enable JavaScript) is on,
    /// as in Safari; otherwise it is refused, nothing runs and the typed text
    /// stays in the field. An empty script runs nothing and loads nothing.
    /// It runs in the page's own world, as a bookmarklet would, and the
    /// address bar keeps showing the page's address. The JavaScript check is
    /// here because `callAsyncJavaScript` is app-initiated, which WebKit's
    /// `allowsContentJavaScript` does not stop.
    private func runTypedJavaScript(_ source: String) {
        guard settings.get(UserSettings.browserAllowsJavaScriptFromAddressBar) else {
            logger.notice("browser pane refused javascript: address: Allow JavaScript from Smart Search field is off")
            return
        }
        guard settings.get(UserSettings.browserJavaScriptEnabled) else {
            logger.notice("browser pane refused javascript: address: JavaScript is off")
            return
        }
        guard !source.isEmpty else {
            logger.notice("browser pane ignored javascript: address: the script is empty")
            return
        }
        let engine = self.engine
        let logger = self.logger
        showAddress(engine.url ?? activeTab.requestedURL)
        view.window?.makeFirstResponder(engine.view)
        Task { @MainActor in
            do {
                _ = try await engine.callAsyncFunction(body: source, arguments: [:], world: .page)
                logger.notice("browser pane ran javascript: address in the page")
            } catch {
                logger.error("browser pane javascript: address failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Navigates the pane. Public so a host — a link in a note, a scripting
    /// command — can point it somewhere without going through the field.
    public func load(_ url: URL) {
        startLoad(url, in: activeTab)
        view.window?.makeFirstResponder(engine.view)
    }

    @objc private func goBack() { engine.goBack() }
    @objc private func goForward() { engine.goForward() }
    @objc private func reload() { engine.reload() }

    // MARK: - Tabs

    /// The tab `engine` renders, or `nil` for one the pane has let go of.
    private func tab(for engine: BrowserEngine) -> BrowserTab? {
        tabs.first { $0.engine === engine }
    }

    /// What a tab is called in the bar: its page's title, else its host,
    /// else what it was called when the pane was last stored, else New Tab.
    /// Shown through the tab's own site's words, so a tab behind the front
    /// one is concealed as its own page is.
    private func tabTitle(for tab: BrowserTab) -> String {
        let filter = pageWordFilter(for: tab)
        // Chromium titles a blank page with its address; that is no name.
        if let title = tab.engine.title, !title.isEmpty, title != Self.blankPage.absoluteString {
            return shown(title, through: filter)
        }
        if let url = tab.engine.url, url != Self.blankPage, let host = url.host, !host.isEmpty {
            return shown(host, through: filter)
        }
        if tab.engine.url == nil, let stored = tab.storedTitle, !stored.isEmpty {
            return shown(stored, through: filter)
        }
        return Self.newTabTitle
    }

    private func retitle(_ tab: BrowserTab) {
        tabStrip.renameTab(id: tab.id, title: tabTitle(for: tab))
    }

    /// Brings `tab` forward: the bar, the title, the drive seam and the
    /// pane's idea of the page all follow it, and a tab brought forward for
    /// the first time loads its page.
    private func activate(_ tab: BrowserTab) {
        // A popup arrives on its own, not by the user's hand: whatever they
        // are typing in the address bar is theirs to finish.
        let userIsEditingAddress = isActivatingPopup && addressField.currentEditor() != nil
        // Sampled before the swap for the case where the old page is still on
        // screen (a popup brought forward from code). A click on the strip has
        // already taken the old page out of the window by the time this runs,
        // and AppKit hands the focus to the window itself — which is why a
        // free focus also counts as the page's, below. A Chrome page keeps
        // its engine view the project window's first responder while it has
        // the keys in its own window (`ADHChromeWindowTracker`), so the same
        // two cases cover it.
        let responderWasInPage = pageHolds(viewIfLoaded?.window?.firstResponder)
        let previous = activeTab === tab ? nil : activeTab.engine
        if let previous { endSelectingItems(.tabSwitch, on: previous) }
        activeTab = tab
        engine = tab.engine
        tabObserver?.pane(self, didActivateTab: tab.engine, previous: previous)
        builtAutomation?.retarget(to: engine, console: engine.consoleLog)
        // A half-typed address was meant for the tab being left — unless the
        // tab came forward by itself (a popup), when the typing stays.
        if !userIsEditingAddress {
            if addressField.currentEditor() != nil { addressField.abortEditing() }
            showAddress(engine.url ?? tab.requestedURL ?? tab.pendingURL)
        }
        browserEngineHistoryDidChange(engine)
        closeHiddenItemsPopovers()
        updateHideItemsAvailability()
        announceTitleChange()
        if isAgentPrivacyOn { refreshAgentPrivacyStatus() }
        loadPendingPage(of: tab)
        if let window = viewIfLoaded?.window {
            let responder = window.firstResponder
            let focusIsFree = responder == nil || responder === window
            if !userIsEditingAddress, responderWasInPage || focusIsFree { window.makeFirstResponder(engine.view) }
        }
        rememberAddress()
        persistTabs()
        syncAgentViewControl()
        tab.agentViews?.rebuildNow()
        eventLog.record(channel: "pane", event: "tab", decision: .info, detail: engine.url?.host ?? "")
    }

    /// Loads the page `tab` is waiting for, once.
    private func loadPendingPage(of tab: BrowserTab) {
        guard let url = tab.pendingURL else { return }
        tab.pendingURL = nil
        startLoad(url, in: tab)
    }

    /// Loads `url` in `tab`, remembering it as the tab's page until the
    /// engine commits one of its own. Every load the tab is told to make comes
    /// through here: when that page commits, it is compared with the one the
    /// tab held (`BrowserTab.heldURL`), which its engine may never have shown.
    ///
    /// The one place a tab's engine is swapped for an extension's page and
    /// back: WebKit shows an extension's page only on an engine made from its
    /// extension's configuration, and nothing else there.
    private func startLoad(_ url: URL, in tab: BrowserTab) {
        let scope = extensionPageScope(for: url, engine: tab.engine)
        if scope != tab.engine.extensionPageScope {
            // This swap is itself a navigation: a page the old engine showed
            // is one the tab has been through, whatever its own history held.
            if let shown = tab.engine.url, shown != Self.blankPage { recordHistory(of: tab) }
            replaceEngine(of: tab, extensionPageURL: scope == nil ? nil : url)
        }
        tab.requestedURL = url
        tab.engine.load(url)
    }

    /// Records, and stores at once, that `tab` has been through more than one
    /// page: waiting for the next save would let a quit in between bring the
    /// tab back as one its page may close.
    private func recordHistory(of tab: BrowserTab) {
        guard !tab.hadHistory else { return }
        tab.hadHistory = true
        persistTabs()
    }

    /// Adds a tab for `engine`, wired, after `opener`'s tab (else at the end),
    /// and brings it forward unless `inBackground`, where it waits with its
    /// page pending until it is chosen. Returns the tab.
    @discardableResult
    private func addTab(
        engine tabEngine: BrowserEngine, after opener: BrowserTab?, pendingURL: URL?,
        inBackground: Bool = false, openedByPage: Bool = false
    ) -> BrowserTab {
        tabsOpened += 1
        let tab = BrowserTab(accessibilityKey: Self.tabKey(ordinal: tabsOpened, in: store),
                             engine: tabEngine, pendingURL: pendingURL, storedTitle: nil)
        wireEngine(of: tab)
        tabEngine.applyCookiePolicy(
            acceptsCookies: Self.acceptsCookies(settings: settings, ownsDataStore: resolvedJar.isOwnedByPane))
        onEngineMade?(tabEngine)
        let index = opener.flatMap { opener in tabs.firstIndex { $0 === opener } }.map { $0 + 1 } ?? tabs.count
        tabs.insert(tab, at: index)
        tabObserver?.pane(self, didAddTab: tabEngine)
        // The strip's tab order is the pane's: insert at the same place.
        tabStrip.insertTab(
            .init(id: tab.id, title: tabTitle(for: tab), viewController: tab.content,
                  accessibilityKey: tab.accessibilityKey),
            at: index, on: tabStrip.primaryEdge)
        if inBackground {
            persistTabs()
            return tab
        }
        // The strip may call `activate` itself from `selectTab`; the flag
        // covers both routes in.
        isActivatingPopup = openedByPage
        defer { isActivatingPopup = false }
        tabStrip.selectTab(id: tab.id, on: tabStrip.primaryEdge)
        if activeTab !== tab { activate(tab) }
        return tab
    }

    /// A new tab on the Home Page, with the address field ready to type in:
    /// the pane's own, or the engine's when it draws its own toolbar and the
    /// pane's is hidden. The plus button and File > New Tab both land here.
    @objc public func newTab(_ sender: Any?) {
        guard !isDiscarded else { return }
        let home = BrowserSettings.homePage(in: settings) ?? fallbackHomeURL
        addTab(engine: makeEngine(currentConfiguration), after: nil, pendingURL: home)
        if engine.providesOwnToolbar {
            engine.focusOwnAddressBar()
        } else {
            view.window?.makeFirstResponder(addressField)
        }
    }

    /// Opens `url` in a new tab after the one in front and brings it forward,
    /// leaving the page in front where it was: a host's page for a pane that
    /// is already showing something of the person's.
    public func openInNewTab(_ url: URL) {
        guard !isDiscarded else { return }
        addTab(engine: makeEngine(currentConfiguration), after: activeTab, pendingURL: url)
    }

    /// Every tab's engine, in bar order.
    public var tabEngines: [BrowserEngine] { tabs.map(\.engine) }

    public var tabCount: Int { tabs.count }

    /// File ▸ Close Tab: closes the tab in front, as its close button would.
    public func closeActiveTab() {
        closeTab(activeTab)
    }

    /// File ▸ Open Location: the address field, ready to type over — the
    /// pane's own, or the engine's when it draws its own toolbar.
    public func focusAddressField() {
        guard !isDiscarded else { return }
        if engine.providesOwnToolbar {
            engine.focusOwnAddressBar()
        } else {
            view.window?.makeFirstResponder(addressField)
        }
    }

    /// Whether File ▸ Save Page As has a page to save: a WebKit page with an
    /// address. Another engine's page has no web archive to write.
    public var canSavePage: Bool {
        engine is WebKitPageDriver && engine.url != nil
    }

    /// File ▸ Save Page As: the page in front as a web archive, where the
    /// person picks in a save sheet. A failure is shown on the window.
    public func savePageAs() {
        guard canSavePage, let window = view.window,
              let webView = (engine as? WebKitPageDriver)?.webView else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.webArchive]
        panel.canCreateDirectories = true
        let title = engine.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        panel.nameFieldStringValue = title.isEmpty ? (engine.url?.host() ?? "Page") : title
        Task { @MainActor in
            guard await panel.beginSheetModal(for: window) == .OK, let destination = panel.url else { return }
            do {
                let data: Data = try await withCheckedThrowingContinuation { continuation in
                    webView.createWebArchiveData { continuation.resume(with: $0) }
                }
                try await Task.detached { try data.write(to: destination, options: .atomic) }.value
            } catch {
                _ = await NSAlert(error: error).beginSheetModal(for: window)
            }
        }
    }

    /// The address of the last web tab closed in any browser pane, for
    /// File ▸ Reopen Tab. Never set by a private pane, and in memory only.
    public private(set) static var lastClosedURL: URL?

    /// Hands Reopen Tab the last closed address once, so a second Reopen Tab
    /// does not bring the same page back again.
    public static func takeLastClosedURL() -> URL? {
        defer { lastClosedURL = nil }
        return lastClosedURL
    }

    /// Opens a tab on `url` (a blank page for nil) after the one in front,
    /// in front unless `inBackground`, and returns its engine: what a web
    /// extension's `tabs.create` gets back. `closableByPage` is a tab a
    /// script opened (an extension's `tabs.create` or `windows.create`),
    /// whose page may close it with `window.close()`, as a page's popup may.
    @discardableResult
    public func openTab(_ url: URL?, inBackground: Bool, closableByPage: Bool = false) -> BrowserEngine? {
        guard !isDiscarded else { return nil }
        let tab = addTab(engine: makeEngine(currentConfiguration), after: activeTab,
                         pendingURL: url ?? Self.blankPage, inBackground: inBackground)
        if closableByPage { tab.openedByScript = true }
        return tab.engine
    }

    /// Brings the tab `engine` renders forward, through the strip, as a
    /// click on it would.
    public func activateTab(engine tabEngine: BrowserEngine) {
        guard let tab = tab(for: tabEngine) else { return }
        tabStrip.selectTab(id: tab.id, on: tabStrip.primaryEdge)
        if activeTab !== tab { activate(tab) }
    }

    /// The page the tab `engine` renders is on its way to: the one it waits
    /// to load until it is brought forward, or the one it was told to load
    /// and has not committed yet. Nil once the engine has a page of its own.
    public func pendingURL(ofTab tabEngine: BrowserEngine) -> URL? {
        guard let tab = tab(for: tabEngine) else { return nil }
        if let pending = tab.pendingURL { return pending }
        return tabEngine.url == nil ? tab.requestedURL : nil
    }

    /// Closes the tab `engine` renders, as its close button would; the last
    /// tab goes back to a blank page.
    public func closeTab(engine tabEngine: BrowserEngine) {
        guard let tab = tab(for: tabEngine) else { return }
        closeTab(tab)
    }

    /// Puts `accessory` at the end of the installed-buttons bar, after the
    /// pane's own buttons: a Safari pane's extension buttons.
    public func addToolbarAccessory(_ accessory: NSView) {
        loadViewIfNeeded()
        installedBar.addView(accessory, in: .leading)
    }

    /// Closes `tab`. The last tab is never closed: it goes back to a blank
    /// page instead, as the Document pane's last tab empties rather than
    /// going away. `pageClosedItself` is a page's `window.close()`, whose
    /// engine is finished and is replaced rather than reused.
    private func closeTab(_ tab: BrowserTab, pageClosedItself: Bool = false) {
        guard tabs.contains(where: { $0 === tab }) else { return }
        endSelectingItems(.close, on: tab.engine)
        guard tabs.count > 1 else {
            if pageClosedItself { replaceEngine(of: tab) }
            // A blank tab of the pane's own now: a page loaded in it may
            // close it only by the one-page rule (`pageMayClose`). What was
            // remembered of its history is dropped; a reused engine that can
            // still go back to the old pages goes on counting as navigated.
            tab.becomePanesOwn()
            tab.heldURL = nil
            tab.storedTitle = nil
            tab.pendingURL = nil
            startLoad(Self.blankPage, in: tab)
            // After the load, whose engine swap off an extension page would
            // otherwise count that page as one the blank tab went through.
            tab.hadHistory = false
            retitle(tab)
            persistTabs()
            return
        }
        // A window that came from a page hands the focus back to that page,
        // the way a closed browser window returns to the one that opened it.
        // Selected before the removal, so the strip never brings the right
        // neighbour forward on the way — activating it would load its pending
        // page and move the pane's address to it for nothing.
        if tab === activeTab, let opener = tab.opener, opener !== tab, tabs.contains(where: { $0 === opener }) {
            tabStrip.selectTab(id: opener.id, on: tabStrip.primaryEdge)
        }
        tabObserver?.pane(self, willCloseTab: tab.engine)
        if !settings.get(UserSettings.browserPrivateBrowsing),
           let address = [tab.engine.url, tab.requestedURL].lazy.compactMap({ $0 })
               .first(where: { $0 != Self.blankPage }) {
            Self.lastClosedURL = address
        }
        // Out of the list first, so any neighbour the strip brings forward is
        // activated with this one already gone.
        tabs.removeAll { $0 === tab }
        tab.agentViews?.cancelPending()
        tab.engine.delegate = nil
        tab.engine.teardown()
        tabStrip.removeTab(id: tab.id)
        persistTabs()
    }

    /// A fresh engine in `tab`, made and wired as every other is; for an
    /// extension's page when `extensionPageURL` names one.
    private func replaceEngine(of tab: BrowserTab, extensionPageURL: URL? = nil) {
        let old = tab.engine
        endSelectingItems(.close, on: old)
        tab.engine.delegate = nil
        tab.engine.teardown()
        tab.engine.view.removeFromSuperview()
        let made = makeEngine(configuration(consoleLog: BrowserConsoleLog(), extensionPageURL: extensionPageURL))
        tab.engine = made
        tabObserver?.pane(self, didReplaceTab: old, with: made)
        tab.resetVisit()
        wireEngine(of: tab)
        made.applyCookiePolicy(
            acceptsCookies: Self.acceptsCookies(settings: settings, ownsDataStore: resolvedJar.isOwnedByPane))
        onEngineMade?(made)
        tab.content.show(made.view)
        tab.agentViews?.setNeedsRefresh()
        if tab === activeTab {
            engine = made
            builtAutomation?.retarget(to: made, console: made.consoleLog)
        }
    }

    /// What a tab's strip button is addressed by (`tab-bar.select.<key>`,
    /// applescript-read-write 1.9). A pane whose store keeps its tabs names
    /// each by the id stored with it (`nil` here: the strip uses the id); a
    /// pane whose store keeps nothing (a web browser window's) has no stored
    /// identity, so its tabs are named by their order of opening,
    /// `browser-tab.1`, `browser-tab.2`, which a closed tab's number never
    /// returns to, so the keys stay unique in the pane.
    static func tabKey(ordinal: Int, in store: PaneStateStore) -> String? {
        store.keepsStateAcrossLaunches ? nil : "browser-tab.\(ordinal)"
    }

    /// Writes the tab list, when it differs from what was last written.
    private func persistTabs() {
        let stored = StoredBrowserTabs(
            tabs: tabs.map { tab in
                let url = [tab.engine.url, tab.requestedURL, tab.pendingURL].lazy
                    .compactMap { $0 }.first { $0 != Self.blankPage }?.absoluteString
                let title = storedTitle(of: tab.engine).flatMap { $0.isEmpty ? nil : $0 } ?? tab.storedTitle
                return StoredBrowserTab(
                    url: url, title: title, id: tab.id,
                    hadHistory: tab.hasHistory || tab.isAnotherPage(url.flatMap(URL.init(string:))))
            },
            selectedIndex: tabs.firstIndex { $0 === activeTab } ?? 0
        )
        guard let data = try? JSONEncoder().encode(stored),
              let json = String(data: data, encoding: .utf8), json != lastStoredTabs else { return }
        lastStoredTabs = json
        store.setPaneStateValue(json, forKey: Self.tabsKey)
    }

    static func readStoredTabs(from store: PaneStateStore) -> StoredBrowserTabs {
        guard let json = store.paneStateValue(forKey: tabsKey), let data = json.data(using: .utf8),
              let stored = try? JSONDecoder().decode(StoredBrowserTabs.self, from: data) else {
            return StoredBrowserTabs(tabs: [], selectedIndex: 0)
        }
        return stored
    }

    // MARK: - Downloads

    /// A file name that does not collide with one already in `directory`:
    /// `name.ext`, then `name 2.ext`, `name 3.ext` — `UniqueName`'s count,
    /// the one every "New Project" and renamed record uses (`dry`).
    static func uniqueDestination(for suggestedName: String, in directory: URL) -> URL {
        let name = suggestedName.isEmpty ? "download" : suggestedName
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        let taken = ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
            .filter { ($0 as NSString).pathExtension == ext }
            .map { ($0 as NSString).deletingPathExtension }
        let stem = UniqueName.next(base: base, taken: taken)
        return directory.appendingPathComponent(ext.isEmpty ? stem : "\(stem).\(ext)")
    }
}

// MARK: - Engine delegate

extension WebBrowserPaneViewController: BrowserEngineDelegate {

    /// Every engine callback names its engine; a tab behind the one in front
    /// keeps its own title, visits and stored address up to date, and only
    /// the front tab's engine moves the bar, the pane's title and the jar.
    private func isFront(_ engine: BrowserEngine) -> Bool { engine === self.engine }

    public func browserEngineTitleDidChange(_ engine: BrowserEngine) {
        guard let tab = tab(for: engine) else { return }
        retitle(tab)
        tabObserver?.pane(self, tabDidChange: engine)
        if let visitID = tab.currentVisitID, let title = storedTitle(of: engine), !title.isEmpty {
            file(title, againstVisit: visitID)
        }
        guard isFront(engine) else { return }
        announceTitleChange()
        updateJarLabel(finished: false)
    }

    public func browserEngineAddressDidChange(_ engine: BrowserEngine) {
        if tab(for: engine) != nil { tabObserver?.pane(self, tabDidChange: engine) }
        // The page's words are not set here: the address moves before a
        // navigation commits (a reload then would cancel it) and on a
        // same-document change (`pushState`), which keeps its document and
        // the words it was drawn through. The commit sets them.
        if isFront(engine) { updateHideItemsAvailability() }
        settle(engine)
        guard isFront(engine), let url = engine.url else { return }
        // Text the user typed is theirs; overwriting it mid-keystroke because
        // a redirect landed would throw away what they typed.
        if !addressFieldHoldsTheUsersText { showAddress(url) }
        announceTitleChange()
    }

    /// With nothing loading, the page `engine` names is the one it shows, at
    /// the address it has given itself: the tab holds that page, and a load
    /// that ended without committing (failed, refused, stopped, a download) is
    /// no longer one the tab is making. While the engine shows no page the
    /// request stays, since it is all the tab has.
    ///
    /// WebKit also reports this of a load that a newer one replaced, after
    /// the newer one was asked for. The newer page still counts: it joins this
    /// one in the engine's own history, and until then its address differs
    /// from the held page's.
    private func settle(_ engine: BrowserEngine) {
        guard !engine.isLoading, let tab = tab(for: engine), let url = engine.url, url != Self.blankPage else { return }
        tab.hold(url)
        tab.requestedURL = nil
    }

    public func browserEngineHistoryDidChange(_ engine: BrowserEngine) {
        if let tab = tab(for: engine), tab.hasHistory { recordHistory(of: tab) }
        guard isFront(engine) else { return }
        backButton.isEnabled = engine.canGoBack
        forwardButton.isEnabled = engine.canGoForward
    }

    /// The visit on record is the page being left. An engine publishes the
    /// new page's title before the load finishes and files its visit, so a
    /// title that lands while a load is in flight would otherwise be written
    /// onto the previous page's row.
    public func browserEngineDidStartNavigation(_ engine: BrowserEngine) {
        tab(for: engine)?.currentVisitID = nil
        if tab(for: engine) != nil { tabObserver?.pane(self, tabDidChange: engine) }
        if isFront(engine) { refusalNotice.isHidden = true }
        recordNavigation("start", of: engine)
    }

    public func browserEngineDidCommitNavigation(_ engine: BrowserEngine) {
        recordNavigation("commit", of: engine)
        endSelectingItems(.navigation, on: engine)
        // The committed address can match other words' sites. The engine
        // prepared them before the document started, so this reloads only
        // when that answer was missed (a redirect it was not asked about).
        if tab(for: engine) != nil, isAgentPrivacyOn { engine.setPageWordFilter(pageWordFilter(for: engine)) }
        if let tab = tab(for: engine) {
            tab.storedTitle = nil
            // Without another page asked for, this one is the held page's own
            // doing (a redirect, `location.replace`) or in the engine's history.
            // A tab back on its page after a download was told to load nothing
            // since, so a page that still comes was asked for before that.
            let isSentElsewhere = tab.isBackOnHeldPage || tab.isAnotherPage(tab.requestedURL)
            if isSentElsewhere, tab.isAnotherPage(engine.url) { recordHistory(of: tab) }
            tab.hold(engine.url)
            tab.committedURL = engine.url
            // The engine names its own page from here on.
            tab.requestedURL = nil
            retitle(tab)
        }
        persistTabs()
        // Every tab's console starts over with its page, front or not.
        engine.consoleLog.clear()
        guard isFront(engine) else { return }
        // A hidden-items popover lists and switches the site it opened on;
        // the new page's site may be another.
        closeHiddenItemsPopovers()
        updateHideItemsAvailability()
        // The front page's site decides which words apply, and so whether
        // they can be (`conflicting`).
        if isAgentPrivacyOn { refreshAgentPrivacyStatus() }
        rememberAddress()
        jarLabelGate.navigationDidCommit()
    }

    public func browserEngine(_ engine: BrowserEngine, pageWordFilterFor url: URL?) -> TextSubstitutionFilter? {
        // Any engine this pane is the delegate of, a popup not yet in a tab
        // included: its first page is drawn through the pane's words too.
        pageWordFilter(at: url)
    }

    public func browserEngineDidFinishNavigation(_ engine: BrowserEngine) {
        if let tab = tab(for: engine) {
            recordVisit(in: tab)
            tabObserver?.pane(self, tabDidChange: engine)
        }
        recordNavigation("finish", of: engine)
        persistTabs()
        guard isFront(engine) else { return }
        updateJarLabel(finished: true)
        refreshAgentViews()
    }

    public func browserEngine(_ engine: BrowserEngine, didFailNavigationWith error: Error) {
        if isFront(engine), (error as NSError).domain == ChromeNavigationPolicy.errorDomain {
            refusalNotice.stringValue = error.localizedDescription
            refusalNotice.isHidden = false
        }
        recordNavigation("fail", of: engine, error: error)
    }

    /// The page opened a window. It becomes a tab beside its opener's,
    /// brought forward at once — synchronously, because a Chromium popup's
    /// browser is created into the tab's view as soon as this returns — and
    /// its engine stays tied to the opener, which is what lets a sign-in or
    /// 2FA window post its answer back through `window.opener`.
    public func browserEngine(_ engine: BrowserEngine, didOpenPopup popup: BrowserEngine) -> Bool {
        guard !isDiscarded, let opener = tab(for: engine) else { return false }
        let tab = addTab(engine: popup, after: opener, pendingURL: nil, openedByPage: true)
        tab.opener = opener
        tab.openedByPage = true
        eventLog.record(channel: "navigation", event: "popup", decision: .info, detail: engine.url?.host ?? "")
        return true
    }

    /// A link the person opened in a new tab or window: a tab of its own
    /// beside the page's, on the pane's jar and privacy like the plus
    /// button's, with no opener (Chrome gives the page none).
    /// A page in `engine`'s tab went to or from a web extension's page; the
    /// tab gets an engine that can show it.
    public func browserEngine(_ engine: BrowserEngine, needsEngineFor url: URL) -> Bool {
        guard !isDiscarded, let tab = tab(for: engine) else { return false }
        startLoad(url, in: tab)
        return true
    }

    public func browserEngine(_ engine: BrowserEngine, didRequestTabFor url: URL, inBackground: Bool) -> Bool {
        guard !isDiscarded, let opener = tab(for: engine) else { return false }
        addTab(engine: makeEngine(currentConfiguration), after: opener, pendingURL: url, inBackground: inBackground)
        eventLog.record(channel: "navigation", event: "new-tab", decision: .info, detail: url.host ?? "")
        return true
    }

    /// The page closed its own window — a sign-in or 2FA window that has
    /// answered — so its tab goes, and the opener's tab is in front again
    /// when it is the neighbour. Only a tab its page may close goes
    /// (`pageMayClose`: a script opened it, or its history holds one page); a
    /// tab the person navigated through several pages is theirs to close, and
    /// its page asking is refused, as a browser refuses `window.close()` from
    /// a window that is not script-closable. WebKit only
    /// stops a refused page, which stays usable; Chromium has already
    /// destroyed it, so the tab gets a new engine on the page it showed.
    public func browserEngineDidRequestClose(_ engine: BrowserEngine) {
        guard let tab = tab(for: engine) else { return }
        let host = engine.url?.host ?? ""
        guard Self.pageMayClose(tab) else {
            eventLog.record(channel: "navigation", event: "close-refused", decision: .withheld, detail: host)
            if engine.isClosedByPage { revive(tab) }
            return
        }
        eventLog.record(channel: "navigation", event: "close", decision: .info, detail: host)
        closeTab(tab, pageClosedItself: true)
    }

    /// Whether `tab`'s page may close it, by the HTML rule for a
    /// script-closable window: one a script opened (a page's popup, an
    /// extension's `tabs.create`), or a top-level tab whose session history
    /// holds, and has always held, the one page (`hadHistory`: an engine
    /// swap or a relaunch empties the history, and a page the tab held may
    /// never load in the new engine), which is what a page an
    /// extension or another app opened in a tab of its own (Dashlane's
    /// "Close this tab") looks like. A tab the person navigated through more
    /// than one page stays.
    private static func pageMayClose(_ tab: BrowserTab) -> Bool {
        tab.openedByPage || tab.openedByScript || !tab.hasHistory
    }

    /// Puts a working engine back in `tab` after its page closed itself out
    /// from under a close the pane refused, on the page it was showing.
    private func revive(_ tab: BrowserTab) {
        let address = [tab.engine.url, tab.requestedURL].lazy.compactMap { $0 }.first { $0 != Self.blankPage }
        replaceEngine(of: tab)
        startLoad(address ?? Self.blankPage, in: tab)
        persistTabs()
    }

    public func browserEngine(_ engine: BrowserEngine, download event: String, host: String) {
        eventLog.record(channel: "download", event: event, decision: .info, detail: host)
        if event == "start" { navigationBecameDownload(in: engine) }
    }

    /// The load `engine`'s tab asked for turned out to be a file, not a page,
    /// so it never commits and the engine stays on the page it showed. The
    /// requested address must not outlive that: left in place, it is what the
    /// tab list and the pane's address store, and a relaunch would reopen the
    /// tab on the download — fetching the file again — instead of its page.
    /// Called once for each download: when WebKit reports its start, and when
    /// Chromium, which reports none, asks where to save it. Not when WebKit
    /// asks that too, by when the tab may be loading another page.
    private func navigationBecameDownload(in engine: BrowserEngine) {
        guard let tab = tab(for: engine), let requested = tab.requestedURL, !tab.isBackOnHeldPage else { return }
        // Where the tab is now. What its engine committed says so, not the
        // engine's address, which in WebKit still names the file here. An engine
        // that has shown nothing leaves the tab on the page it holds, unless
        // that page's own address is the download.
        let isOnHeldPage = tab.committedURL.map { $0 != Self.blankPage } ?? tab.isAnotherPage(requested)
        let page = isOnHeldPage ? tab.heldURL : nil
        tab.requestedURL = nil
        if tab.committedURL == nil, let page { tab.goBack(toHeld: page) }
        // A tab left with no address has to have on record that it held one.
        if tab.heldURL != nil, page == nil { recordHistory(of: tab) }
        persistTabs()
        // Nor must the pane's address name the download, however it is spelled
        // there. With no page held, another address there is the pane's own.
        guard isFront(engine), tab.heldURL != nil
                || store.paneStateValue(forKey: Self.addressKey) == requested.absoluteString else { return }
        store.setPaneStateValue(page?.absoluteString, forKey: Self.addressKey)
    }

    /// A dialog raised while a model acts is the model's to hear about, and it
    /// is always dismissed: a panel would block the pane under a hand that is
    /// not the user's. Outside an action the same dismissal applies, since the
    /// pane shows no dialogs of its own; the answer is just not reported.
    public func browserEngine(_ engine: BrowserEngine, didRaise dialog: BrowserDialog) {
        // The message is the page's words and stays out of the log. Only the
        // tab in front is the one the agent is driving: a background tab's
        // dialog is dismissed all the same, but reported against the front
        // tab's action it would be blamed on a page that never raised it.
        let reported = isFront(engine) && builtAutomation?.isActionInFlight == true
        eventLog.record(
            channel: "dialog", event: dialog.kind.rawValue, decision: .info,
            detail: reported ? "dismissed, reported to the agent" : "dismissed")
        guard reported else { return }
        automation.dialogRaised(kind: dialog.kind, message: dialog.message)
    }

    /// Hands the engine's download to the download manager, which owns it
    /// from here on: the destination is this pane's choice while the pane is
    /// there, and the Download Folder setting's once it is gone (a popup tab
    /// that became the download and closed); it is recorded in
    /// ``downloadHistory`` when the host gave one.
    public func browserEngine(_ engine: BrowserEngine, didStartDownload transfer: BrowserDownloadTransfer) -> Bool {
        let settings = self.settings
        downloadManager.adopt(
            transfer, history: downloadHistory,
            destination: { [weak self] name in
                if let self {
                    return await self.downloadDestination(named: name)
                }
                return Self.folderDestination(named: name, settings: settings)
            },
            onEnd: { [weak self] entry in
                let event = entry.state == .finished ? "finish" : entry.state == .failed ? "fail" : "cancel"
                self?.eventLog.record(
                    channel: "download", event: event, decision: .info, detail: entry.sourceURL?.host ?? "")
            })
        return true
    }

    /// Chromium's route: CEF writes the file itself, outside the download
    /// manager, and refuses, or renames around, a file already there. So a
    /// file the user agreed to replace goes first here, and if it will not go
    /// the download is refused rather than failing after the transfer. (The
    /// manager's route keeps that file until the new one has arrived.)
    public func browserEngine(_ engine: BrowserEngine, destinationForDownloadNamed name: String) async -> URL? {
        navigationBecameDownload(in: engine)
        guard let chosen = await downloadDestination(named: name) else { return nil }
        if FileManager.default.fileExists(atPath: chosen.path) {
            do {
                try FileManager.default.removeItem(at: chosen)
            } catch {
                logger.error(
                    "browser download could not replace the file: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }
        return chosen
    }

    /// Where a download named `name` is saved: asked on the pane's window
    /// when the settings say to ask, otherwise a fresh name in the Download
    /// Folder. `nil` refuses it.
    private func downloadDestination(named name: String) async -> URL? {
        if settings.get(UserSettings.browserAsksDownloadLocation) {
            // Asking needs a window to ask on. A pane with none is not a
            // reason to save somewhere the user was never shown
            // (`explicit-over-implicit`): refuse the download instead.
            guard let window = view.window else {
                logger.error("browser download refused: asked to choose a location with no window to ask on")
                return nil
            }
            let panel = NSSavePanel()
            panel.nameFieldStringValue = name
            panel.directoryURL = BrowserSettings.downloadDirectory(in: settings)
            panel.canCreateDirectories = true
            let response = await panel.beginSheetModal(for: window)
            guard response == .OK, let chosen = panel.url else { return nil }
            // Replace was answered on the sheet, and the file already there
            // is left in place: the download manager writes beside it and
            // replaces it only once the new file has arrived, so a download
            // that fails or is canceled loses nothing. (Chromium's route,
            // which bypasses the manager, clears it in its own method.)
            return chosen
        }
        return Self.folderDestination(named: name, settings: settings)
    }

    /// A fresh name for `name` in the Download Folder, which is made if
    /// missing; `nil` when it cannot be. With nowhere to ask (the pane is
    /// gone) a download that would have been asked about is refused, as one
    /// asked about with no window is.
    static func folderDestination(named name: String, settings: SettingsStore) -> URL? {
        guard !settings.get(UserSettings.browserAsksDownloadLocation) else { return nil }
        let directory = BrowserSettings.downloadDirectory(in: settings)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            logger.error("browser download folder unavailable: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        return uniqueDestination(for: name, in: directory)
    }

    /// Camera and microphone, decided by the Media setting: granted or refused
    /// outright, or asked about — on the pane's window, naming the site, so
    /// the answer is given to the page that asked and nothing else.
    ///
    /// Only the tab in front is asked about. The sheet covers whatever page is
    /// showing, so a background tab's question would appear over another
    /// site and an Allow would grant a page the user cannot see; it is refused
    /// instead, as a background tab's dialog is dismissed. The page can ask
    /// again once its tab is in front.
    public func browserEngine(
        _ engine: BrowserEngine, allowsMediaCaptureFor host: String, device: String
    ) async -> Bool? {
        eventLog.record(channel: "permission", event: "request", decision: .info, detail: "\(host) \(device)")
        let decision = await decideMediaCapture(host: host, device: device, askingFrom: engine)
        let answer = switch decision {
        case true?: "granted"
        case false?: "denied"
        case nil: "left to the engine"
        }
        eventLog.record(
            channel: "permission", event: "decision", decision: .info, detail: "\(host) \(device) \(answer)"
        )
        return decision
    }

    private func decideMediaCapture(host: String, device: String, askingFrom engine: BrowserEngine) async -> Bool? {
        switch settings.get(UserSettings.browserMediaCapture) {
        case .allow: return true
        case .deny: return false
        case .ask: break
        }
        guard isFront(engine) else { return false }
        guard let window = view.window else { return nil }
        let alert = NSAlert()
        alert.messageText = "\(host) wants to use your \(device)."
        alert.informativeText = "Browser settings decide whether sites ask, are always allowed, or never are."
        alert.addButton(withTitle: "Allow")
        alert.addButton(withTitle: "Don’t Allow")
        let response = await alert.beginSheetModal(for: window)
        return response == .alertFirstButtonReturn
    }
}

// MARK: - Pane capabilities

extension WebBrowserPaneViewController: PaneTitleProviding {

    /// The page's title; its host while the title is still blank; the
    /// engine's name for a pane that is on nothing yet.
    public var paneTitle: String {
        if let title = engine.title, !title.isEmpty, title != Self.blankPage.absoluteString { return shown(title) }
        if let host = engine.url?.host, !host.isEmpty { return shown(host) }
        return engineKind.displayName
    }

    /// The page's site — its host without `www.` — as the pane's chrome
    /// shows it, through the privacy words like the title; `nil` while the
    /// pane is on no host. A window that names the pane by its site takes
    /// it from here, so the words are concealed there too.
    public var paneSiteTitle: String? {
        guard let host = engine.url?.host, !host.isEmpty else { return nil }
        return shown(host.hasPrefix("www.") ? String(host.dropFirst(4)) : host)
    }
}

extension WebBrowserPaneViewController: PaneIconProviding {

    /// The browser the pane is: Safari's icon or Chrome's.
    public var paneIcon: NSImage? { engineKind.icon }
}

extension WebBrowserPaneViewController: PaneAccessoryProviding {

    /// The Agent Privacy indicator beside the gear, while the switch is on:
    /// the one sign on the pane itself that models see it through the
    /// privacy words, or, when the words cannot be applied, that the pane is
    /// closed to models instead. Nothing at all while it is off.
    public func makePaneAccessoryViews() -> [NSView] {
        let title: String
        switch agentPrivacy() {
        case .off: return []
        case .enabled: title = "Agent Privacy is on: models see this pane through the privacy words"
        case .unavailable: title = BrowserAgentPrivacy.unavailableRefusal
        case .conflicting: title = BrowserAgentPrivacy.conflictingRefusal
        }
        let image = NSImage(systemSymbolName: "eye.slash", accessibilityDescription: title) ?? NSImage()
        let indicator = NSImageView(
            image: image.withSymbolConfiguration(.init(pointSize: 12, weight: .regular)) ?? image)
        indicator.contentTintColor = .secondaryLabelColor
        indicator.toolTip = title
        indicator.setAccessibilityLabel(title)
        indicator.accessibilityID("browser.agentPrivacy.indicator")
        return [indicator]
    }
}

// MARK: - Pause Events

extension WebBrowserPaneViewController {

    /// Pauses or unpauses the page's events (spec section 7).
    ///
    /// Pausing first makes the page the window's first responder, so the
    /// page holds focus at the moment it is frozen. That also ends an edit in
    /// the address field without navigating, because the field's cell does
    /// not send its action on end editing. Then the gate closes every user
    /// channel, the activation shield goes up (on the live page too), and the
    /// privacy button turns red, with the strip's Events item saying Paused.
    /// Unpausing hands the gate and the shield back to the settings and the
    /// button its usual tint; first responder stays where it is.
    public func setEventsPaused(_ paused: Bool) {
        guard paused != isEventsPaused else { return }
        if paused { viewIfLoaded?.window?.makeFirstResponder(engine.view) }
        isEventsPaused = paused
        refreshInputGate()
        refreshActivationShield()
        refreshAddressRowControls()
        eventLog.record(channel: "pane", event: paused ? "pause" : "unpause", decision: .info)
    }
}

// MARK: - Gear menu

extension WebBrowserPaneViewController: PaneMenuProviding {

    /// After the framework's Move: Pause Events (checked while paused),
    /// Settings…, and in debug builds Show Browser Log (spec section 11).
    /// Asked on every click, so the checkmark is always the current state.
    public func makePaneMenuItems() -> [NSMenuItem] {
        let pause = NSMenuItem(title: "Pause Events", action: #selector(togglePauseEvents), keyEquivalent: "")
        pause.target = self
        pause.state = isEventsPaused ? .on : .off
        pause.accessibilityID("pane.options.browser.pause")

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(showPaneSettings), keyEquivalent: "")
        settingsItem.target = self
        settingsItem.accessibilityID("pane.options.browser.settings")

        var items = [pause, settingsItem]
        #if DEBUG
        let log = NSMenuItem(title: "Show Browser Log", action: #selector(showBrowserLog), keyEquivalent: "")
        log.target = self
        log.accessibilityID("pane.options.browser.log")
        items.append(log)
        #endif
        return items
    }

    @objc func togglePauseEvents() {
        setEventsPaused(!isEventsPaused)
    }

    /// Whether the settings an engine fixes at construction now resolve to
    /// anything other than `snapshot`.
    func needsRebuild(after snapshot: [String: String]) -> Bool {
        BrowserSettings.constructionSnapshot(in: settings) != snapshot
    }

    /// Whether `settings` — the values the pane's settings show — put this
    /// pane on a store no other pane uses: private browsing, or a pane jar
    /// the registry can make. Answers for the jar the settings now show, not
    /// the one the engine was built on, so the Accept cookies row is never
    /// offered as an override that would not apply after the close.
    func wouldOwnDataStore(under settings: SettingsStore) -> Bool {
        if settings.get(UserSettings.browserPrivateBrowsing) { return true }
        guard settings.get(UserSettings.browserPrivacyStorageJar) == .pane,
              let jars = paneContext.jars else { return false }
        return jars.canIsolate(.pane, context: paneContext)
    }

    /// The WebKit store holding the site data of the jar `settings` — the
    /// values the pane's settings show — now name, so Manage Site Data… acts
    /// on the jar Storage says rather than the one the sheet opened on. While
    /// the settings still name the jar the engine was built on, that store;
    /// otherwise the store the next rebuild would put the pane on: the
    /// pane's in-memory session for private browsing or a jar that would
    /// fail closed, WebKit's default for the global jar, and a made jar's
    /// own store. Never makes a jar's row: a worktree or pane jar not made
    /// yet holds nothing, so it is an empty in-memory store.
    func siteDataStore(under settings: SettingsStore) -> WKWebsiteDataStore {
        if namesBuiltJar(under: settings) { return resolvedJar.webKitDataStore }
        if settings.get(UserSettings.browserPrivateBrowsing) { return ephemeralSession.webKitDataStore }
        let wanted = settings.get(UserSettings.browserPrivacyStorageJar)
        guard wanted != .global, let jars = paneContext.jars else { return .default() }
        if let jarID = jars.jarID(for: wanted, context: paneContext) {
            return WKWebsiteDataStore(forIdentifier: jarID)
        }
        return jars.canIsolate(wanted, context: paneContext) ? .nonPersistent() : ephemeralSession.webKitDataStore
    }

    /// Whether `settings` still name the jar the current engine was built
    /// on: private browsing for a private pane, otherwise the same Storage
    /// jar (a jar that failed closed included, since a rebuild would fail
    /// the same way onto the same in-memory session).
    func namesBuiltJar(under settings: SettingsStore) -> Bool {
        if settings.get(UserSettings.browserPrivateBrowsing) { return resolvedJar.isPrivateBrowsing }
        return resolvedJar.jar == settings.get(UserSettings.browserPrivacyStorageJar)
    }

    /// What the jar `settings` now name is called, for the Site Data window's
    /// title and its Remove All… confirmation.
    static func siteDataJarName(under settings: SettingsStore) -> String {
        if settings.get(UserSettings.browserPrivateBrowsing) { return "Private browsing, this pane only" }
        return settings.get(UserSettings.browserPrivacyStorageJar).label
    }

    /// The pane's settings, ready to present: their construction-time
    /// values are recorded now, unless another settings session already
    /// recorded them, and the last close rebuilds the engine for whatever of
    /// them changed while any was up (spec section 3). `nil` for a
    /// pane with no settings layer of its own. Internal so a test can drive
    /// open and close without a window.
    func makePaneSettingsController() -> BrowserPaneSettingsViewController? {
        guard let controller = BrowserPaneSettingsViewController(pane: self, history: history) else {
            logger.info("browser pane settings requested, but the pane has no settings layer of its own")
            return nil
        }
        if openSettingsSessions == 0 {
            settingsSnapshot = BrowserSettings.constructionSnapshot(in: settings)
        }
        openSettingsSessions += 1
        controller.onClose = { [weak self] in self?.paneSettingsDidClose() }
        return controller
    }

    /// A settings session has gone. When it was the last one open, rebuild
    /// if a construction-time value differs from what it was when the first
    /// opened.
    private func paneSettingsDidClose() {
        openSettingsSessions = max(0, openSettingsSessions - 1)
        guard openSettingsSessions == 0, let snapshot = settingsSnapshot else { return }
        settingsSnapshot = nil
        guard !isDiscarded else { return }
        if needsRebuild(after: snapshot) { rebuildEngine() }
    }

    @objc func showPaneSettings() {
        BrowserPaneSettingsWindowController.show(for: self) { makePaneSettingsController() }
    }

    /// The host's log presenter, else the default: beside the pane in its
    /// project window.
    @objc func showBrowserLog() {
        (onShowBrowserLog ?? BrowserLogPaneViewController.show(for:))(self)
    }
}

extension WebBrowserPaneViewController: PaneMinimizedRepresenting {
    public var paneMinimizedSymbolName: String { minimizedSymbol }
    public var paneMinimizedTooltip: String { paneTitle }
}

extension WebBrowserPaneViewController: PaneContentTeardown {

    /// Lets go of the engine: a navigation or a transfer that completes into
    /// a discarded pane would otherwise call back into it. The jar is
    /// released, so the reconciler may collect it once the layout no longer
    /// holds the pane. The pane's settings window closes with it.
    public func paneContentWillBeDiscarded() {
        endSelectingItems(.close)
        selectingMode = nil
        closeHiddenItemsPopovers()
        firstResponderObservation = nil
        cancellables.removeAll()
        windowObservers.forEach { NotificationCenter.default.removeObserver($0) }
        windowObservers = []
        pageWindowObservers.forEach { NotificationCenter.default.removeObserver($0) }
        pageWindowObservers = []
        tabObserver?.paneWillBeDiscarded(self)
        for tab in tabs {
            tab.engine.delegate = nil
            tab.engine.teardown()
        }
        paneContext.jars?.endUse(by: self)
        // A log pane following this one lets it go on the change this sends:
        // its list empties and its title drops this pane's name.
        isDiscarded = true
        eventLog.clear()
        // After `isDiscarded`, so the settings' close rebuilds nothing.
        BrowserPaneSettingsWindowController.close(for: self)
    }
}

// MARK: - Tab strip

extension WebBrowserPaneViewController: MultiTabbedViewControllerDelegate {

    public func multiTabbedViewControllerNeedsNewTab(_ controller: MultiTabbedViewController) {
        newTab(controller)
    }

    /// The one funnel every change of the tab in front goes through: a
    /// click, a close's neighbour, a popup brought forward.
    public func multiTabbedViewController(
        _ controller: MultiTabbedViewController, activeTabDidChange id: UUID?, on edge: Edge?
    ) {
        guard !isInstallingTabs, let id, let tab = tabs.first(where: { $0.id == id }), tab !== activeTab else { return }
        activate(tab)
    }

    public func multiTabbedViewController(
        _ controller: MultiTabbedViewController, didRequestCloseTab id: UUID, on edge: Edge
    ) {
        guard let tab = tabs.first(where: { $0.id == id }) else { return }
        closeTab(tab)
    }

    /// The tabs moved to another edge (the tab positions changed); the + goes
    /// with them.
    public func multiTabbedViewController(
        _ controller: MultiTabbedViewController, primaryEdgeDidChange edge: Edge, from oldEdge: Edge
    ) {
        placeNewTabButton()
    }

    /// The bar has already moved the tab; the pane's list follows it.
    public func multiTabbedViewController(
        _ controller: MultiTabbedViewController, didReorderTab id: UUID, to index: Int, on edge: Edge
    ) {
        guard let from = tabs.firstIndex(where: { $0.id == id }) else { return }
        let tab = tabs.remove(at: from)
        tabs.insert(tab, at: min(max(index, 0), tabs.count))
        persistTabs()
    }
}

// MARK: - Tab model

// MARK: - Agent views

extension WebBrowserPaneViewController {

    /// The front tab's agent view mode.
    var agentViewMode: BrowserAgentViewMode { activeTab.agentViews?.mode ?? .website }

    /// The front tab's agent views, `nil` until the tab first leaves Website.
    var activeAgentViews: BrowserAgentViews? { activeTab.agentViews }

    @objc fileprivate func agentViewControlChanged(_ sender: NSSegmentedControl) {
        setAgentViewMode(.mode(atSegment: sender.selectedSegment))
    }

    /// Shows the front tab as `mode`. The page under an agent view is left
    /// as it is; the focus follows the view that is shown.
    func setAgentViewMode(_ mode: BrowserAgentViewMode) {
        let tab = activeTab
        guard mode != .website || tab.agentViews != nil else { return syncAgentViewControl() }
        let views = agentViews(of: tab)
        let window = viewIfLoaded?.window
        let responder = window?.firstResponder
        let focusWasInPage = pageHolds(responder)
        let focusWasInOverlay = views.contentView.map { overlay in
            (responder as? NSView)?.isDescendant(of: overlay) ?? false
        } ?? false
        // Selecting is tied to the view it began on (`navigation-ends-selecting`).
        if mode != views.mode { endSelectingItems(.viewSwitch, on: tab.engine) }
        views.setMode(mode)
        tab.content.showOverlay(views.contentView)
        syncAgentViewControl()
        guard let window else { return }
        if let overlay = views.contentView {
            if focusWasInPage || focusWasInOverlay { window.makeFirstResponder(focusTarget(in: overlay, of: views)) }
        } else if focusWasInOverlay {
            window.makeFirstResponder(tab.engine.view)
        }
    }

    private func focusTarget(in overlay: NSView, of views: BrowserAgentViews) -> NSView {
        views.mode == .agentSource ? views.source.textView : overlay
    }

    /// The control showing the front tab's mode.
    private func syncAgentViewControl() {
        agentViewControl.selectedSegment = agentViewMode.segment
    }

    /// Asks the front tab's agent views, if it shows one, to rebuild.
    private func refreshAgentViews() {
        activeTab.agentViews?.setNeedsRefresh()
    }

    /// `tab`'s agent views, made on first use. Each read builds its source
    /// as the browser tools do (`AgentPageSource.reading`), on the tab's own
    /// engine and the privacy of the tab's own page, keeping the agent's refs.
    private func agentViews(of tab: BrowserTab) -> BrowserAgentViews {
        if let views = tab.agentViews { return views }
        let views = BrowserAgentViews { [weak self, weak tab] in
            guard let self, let tab else { return AgentPage.unavailable("the tab has closed", url: nil) }
            let source = await self.agentPageSource(engine: tab.engine)
            return await source.read(options: BrowserSnapshotOptions(), keepingRefs: true).page
        }
        let preview = views.preview
        preview.webView.contextMenuItems = { [weak self, weak preview] menu, point in
            guard let self, let preview else { return [] }
            return self.contextMenuItems(menu, at: point, in: preview.webView, preview: preview)
        }
        tab.agentViews = views
        return views
    }

    /// The source the agent views read `engine`'s page through: the agent
    /// list, the privacy of that page, and the pane's `agentHidesImages`,
    /// the same value the tools receive on the pane's handle. The store is
    /// awaited, never blocked on: a tab restored in an agent view reads
    /// while the launch open may still run.
    func agentPageSource(engine tabEngine: BrowserEngine) async -> AgentPageSource {
        AgentPageSource.reading(
            tabEngine, hiddenItems: await BrowserHiddenItemsStore.currentStore(),
            privacy: agentPrivacy(at: Self.privacyWordsURL(tabEngine.url)), hideImages: agentHidesImages)
    }
}

/// One tab of a browser pane: the engine drawing it and what the pane keeps
/// per page. A class, so a rebuilt engine is swapped in place and every
/// reference to the tab still names it.
@MainActor
private final class BrowserTab {
    /// Stored with the tab and restored with it, so the tab strip's
    /// `tab-bar.select.<id>` and `tab-bar.close.<id>` name the same tab on
    /// every launch.
    let id: UUID
    /// The strip's key for the tab when it is not the id (`tabKey`).
    let accessibilityKey: String?
    var engine: BrowserEngine {
        // A new engine starts with an empty history; what the old one held
        // still counts for `pageMayClose`.
        willSet {
            if hasHistory { hadHistory = true }
            committedURL = nil
        }
    }
    /// The last address the current engine committed, the blank page included;
    /// nil until it has shown one. `engine.url` can't say that: WebKit names a
    /// load's address before it commits.
    var committedURL: URL?
    /// Whether the tab has been seen to go through more than one page: an
    /// engine of its held more than one, it swapped engines to go to or from
    /// an extension page while showing a page (`startLoad`), it was told to
    /// load another page than the one it held and did (`heldURL`), or it was
    /// stored so by an earlier launch (`StoredBrowserTab.hadHistory`). The person
    /// navigated this tab, so its page may not close it for having one page
    /// in its new engine's history.
    var hadHistory: Bool
    /// `hadHistory`, or what the current engine's history says now.
    var hasHistory: Bool { hadHistory || engine.canGoBack || engine.canGoForward }
    /// What the tab shows under the bar; holds whichever engine is current.
    let content = BrowserTabContentViewController()
    /// The page to load when the tab is first brought forward.
    var pendingURL: URL?
    /// The page the tab was last told to load, until its engine commits a
    /// page or the load ends with the engine still on the one it showed: an
    /// engine reports no URL before its first page, and the pane's address
    /// and stored tabs must not read that gap as "no page". A load that became
    /// a download leaves the held page here (`goBack(toHeld:)`).
    var requestedURL: URL? { didSet { isBackOnHeldPage = false } }
    /// Whether `requestedURL` is no load, but the held page standing in for one
    /// that became a download before the engine had shown a page.
    private(set) var isBackOnHeldPage = false

    func goBack(toHeld page: URL) {
        requestedURL = page
        isBackOnHeldPage = true
    }
    /// The page the tab holds: the last one an engine of its committed, or
    /// the one it was restored with. Kept across engine swaps, because a new
    /// engine's history does not have it: another page loaded before it comes
    /// back would be alone there, but not in the tab.
    ///
    /// An address that never committed (a mistyped one, a download) is not a
    /// page the tab held, so a new tab may go from one to the right address
    /// and still have always held the one page. A restored address counts as
    /// held whether or not it loaded before, since the store cannot say.
    var heldURL: URL?

    /// Notes the page an engine shows; a blank one is no page.
    func hold(_ url: URL?) {
        guard let url, url != WebBrowserPaneViewController.blankPage else { return }
        heldURL = url
    }

    /// Whether `url` is another page than the one the tab holds; false when
    /// either is none.
    func isAnotherPage(_ url: URL?) -> Bool {
        guard let heldURL, let url else { return false }
        return !Self.isSamePage(url, heldURL)
    }

    /// Watches for its engine's loads ending; goes with the engine it is for.
    var loadEnds: AnyCancellable?

    /// The same address, however it is spelled: `https://A.example` as typed
    /// is `https://a.example/` as an engine reports it.
    private static func isSamePage(_ lhs: URL, _ rhs: URL) -> Bool {
        func spelled(_ url: URL) -> String {
            guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: true), let host = parts.host,
                  !host.isEmpty else { return url.absoluteString }
            parts.scheme = parts.scheme?.lowercased()
            parts.host = host.lowercased()
            if parts.path.isEmpty { parts.path = "/" }
            return parts.string ?? url.absoluteString
        }
        return spelled(lhs) == spelled(rhs)
    }

    /// The title it was stored under, shown until its page loads.
    var storedTitle: String?
    /// The tab whose page opened this one, which comes forward again when
    /// this one's page closes itself.
    weak var opener: BrowserTab?
    /// The tab's Agent preview and Agent source, made the first time it
    /// leaves Website; `nil` is Website.
    var agentViews: BrowserAgentViews?
    /// Whether a page opened this tab, which is what lets its page close it
    /// again; kept apart from `opener`, which lets go when the opener's tab
    /// closes first.
    var openedByPage = false
    /// Whether a script outside the page opened this tab (an extension's
    /// `tabs.create`), which also lets its page close it; unlike
    /// `openedByPage` it gives the tab no opener to return to.
    var openedByScript = false

    /// Forgets that a page or a script opened the tab, once it is the
    /// pane's own (a blank last tab, or a new engine loading the page
    /// itself): from then on its page may close it only while its history
    /// holds the one page.
    func becomePanesOwn() {
        openedByPage = false
        openedByScript = false
    }
    /// The history row for the page on screen, so a title that arrives after
    /// the load is filed against it rather than lost.
    var currentVisitID: Int64?
    /// Counts page loads, so a visit row that comes back from the file after
    /// the tab has moved on to the next page is not filed as the current one.
    var visitGeneration = 0

    init(id: UUID = UUID(), accessibilityKey: String?, engine: BrowserEngine, pendingURL: URL?,
         storedTitle: String?, hadHistory: Bool = false, heldURL: URL? = nil) {
        self.id = id
        self.hadHistory = hadHistory
        self.heldURL = heldURL
        self.accessibilityKey = accessibilityKey
        self.engine = engine
        self.pendingURL = pendingURL
        self.storedTitle = storedTitle
        content.show(engine.view)
    }

    func resetVisit() {
        currentVisitID = nil
        visitGeneration += 1
    }
}

/// The page area of one tab: the engine's view, held still while a shelf
/// slides beside the pane — the page paints behind its frame, so resized on
/// every frame it trails the edge.
@MainActor
private final class BrowserTabContentViewController: NSViewController {
    private var pageView: NSView?
    private var holder: NSView?
    /// An agent view shown over the page. The page's holder is hidden, not
    /// removed, so the page keeps its state and Website restores it as it
    /// was (`website-mode-restores-page`).
    private var overlay: NSView?

    override func loadView() {
        view = NSView()
        if let pageView { install(pageView) }
        installOverlay()
    }

    /// Shows `newOverlay` over the page, or the page again for `nil`.
    func showOverlay(_ newOverlay: NSView?) {
        guard newOverlay !== overlay else { return }
        overlay?.removeFromSuperview()
        overlay = newOverlay
        guard isViewLoaded else { return }
        installOverlay()
    }

    private func installOverlay() {
        holder?.isHidden = overlay != nil
        guard let overlay else { return }
        overlay.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(overlay)
        NSLayoutConstraint.activate([
            overlay.topAnchor.constraint(equalTo: view.topAnchor),
            overlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            overlay.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    /// Shows `page`, in place of whatever engine view was there.
    func show(_ page: NSView) {
        pageView = page
        guard isViewLoaded else { return }
        install(page)
    }

    private func install(_ page: NSView) {
        holder?.removeFromSuperview()
        let frameHolder = FrameHoldingView(content: page, leadsWidthChanges: true)
        frameHolder.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(frameHolder)
        NSLayoutConstraint.activate([
            frameHolder.topAnchor.constraint(equalTo: view.topAnchor),
            frameHolder.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            frameHolder.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            frameHolder.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        holder = frameHolder
        // A new engine under an agent view stays under it.
        frameHolder.isHidden = overlay != nil
    }
}

/// The tab list as the pane stores it under `tabs`.
struct StoredBrowserTabs: Codable, Equatable {
    var tabs: [StoredBrowserTab]
    var selectedIndex: Int
}

struct StoredBrowserTab: Codable, Equatable {
    /// `nil` for a blank page.
    var url: String?
    var title: String?
    /// The tab's id, which its accessibility identifiers carry; `nil` in a
    /// list stored before tabs kept theirs, and such a tab gets a new one.
    var id: UUID?
    /// Whether the tab had been through more than one page, which keeps its
    /// page from closing it after a relaunch too, when its engine's history
    /// starts empty; `nil` in a list stored before tabs kept it.
    var hadHistory: Bool?

    /// `hadHistory`, taking a tab stored without it as navigated: nothing
    /// says it was not, and a page must not close a tab the person may have
    /// browsed through. A tab that had only its one page then has to be
    /// closed by hand, which loses nothing.
    var mayHaveHadHistory: Bool { hadHistory ?? true }
}

/// What `WebBrowserPaneViewController.tabObserver` is told: each change to
/// the pane's tabs, by engine, as it happens.
@MainActor
protocol BrowserPaneTabObserver: AnyObject {
    /// A tab was added to the list, before it is brought forward.
    func pane(_ pane: WebBrowserPaneViewController, didAddTab engine: BrowserEngine)
    /// A tab is about to leave the list.
    func pane(_ pane: WebBrowserPaneViewController, willCloseTab engine: BrowserEngine)
    /// The tab in front changed; `previous` is nil the first time.
    func pane(_ pane: WebBrowserPaneViewController, didActivateTab engine: BrowserEngine, previous: BrowserEngine?)
    /// A tab got a new engine (a jar change, a page that closed itself).
    func pane(_ pane: WebBrowserPaneViewController, didReplaceTab old: BrowserEngine, with new: BrowserEngine)
    /// A tab's title, address or loading state changed.
    func pane(_ pane: WebBrowserPaneViewController, tabDidChange engine: BrowserEngine)
    /// The pane is going away with every tab in it.
    func paneWillBeDiscarded(_ pane: WebBrowserPaneViewController)
}

// MARK: - Tabs by id (scripting)

/// The pane's tabs named by their stored ids, the same UUIDs the strip's
/// `tab-bar.select.<id>` uses: what AppleScript's `browser tab` holds on to,
/// since an engine is replaced when a page closes itself and a tab's index
/// moves as tabs open and close.
extension WebBrowserPaneViewController {

    /// Every tab's id, in bar order.
    public var tabIDs: [UUID] { tabs.map(\.id) }

    /// The id of the tab in front.
    public var activeTabID: UUID { activeTab.id }

    /// The engine the tab `id` shows, or nil for a tab the pane has closed.
    public func engine(forTab id: UUID) -> BrowserEngine? {
        tabs.first { $0.id == id }?.engine
    }

    /// The page the tab `id` shows or is about to: its engine's, else the
    /// one it was last told to load, else the one waiting for it to come
    /// forward. Nil for an unknown tab, or a tab with no page at all.
    public func url(ofTab id: UUID) -> URL? {
        guard let tab = tabs.first(where: { $0.id == id }) else { return nil }
        return tab.engine.url ?? tab.requestedURL ?? tab.pendingURL
    }

    /// The tab's name in the bar, concealed as the bar conceals it.
    public func title(ofTab id: UUID) -> String? {
        guard let tab = tabs.first(where: { $0.id == id }) else { return nil }
        return tabTitle(for: tab)
    }

    /// Brings the tab `id` forward, as a click on it would. False when the
    /// pane has no such tab.
    @discardableResult
    public func activateTab(id: UUID) -> Bool {
        guard let tab = tabs.first(where: { $0.id == id }) else { return false }
        tabStrip.selectTab(id: tab.id, on: tabStrip.primaryEdge)
        if activeTab !== tab { activate(tab) }
        return true
    }

    /// Closes the tab `id`, as its close button would; the last tab goes back
    /// to a blank page. False when the pane has no such tab.
    @discardableResult
    public func closeTab(id: UUID) -> Bool {
        guard let tab = tabs.first(where: { $0.id == id }) else { return false }
        closeTab(tab)
        return true
    }

    /// Loads `url` in the tab `engine` renders, for a caller that knows the
    /// tab by its engine (an extension's `tabs.update`). A tab still waiting
    /// to come forward loads now, in place of the page it waited for.
    public func load(_ url: URL, inTab tabEngine: BrowserEngine) {
        guard let tab = tab(for: tabEngine) else { return }
        tab.pendingURL = nil
        startLoad(url, in: tab)
    }

    /// Loads `url` in the tab `id`, in front or not, without moving the
    /// keyboard focus. A tab still waiting to come forward loads now. False
    /// when the pane has no such tab.
    @discardableResult
    public func load(_ url: URL, inTab id: UUID) -> Bool {
        guard let tab = tabs.first(where: { $0.id == id }) else { return false }
        tab.pendingURL = nil
        startLoad(url, in: tab)
        if tab === activeTab { showAddress(url) }
        return true
    }

    /// The id of the tab whose engine is `engine`.
    public func tabID(for engine: BrowserEngine) -> UUID? {
        tab(for: engine)?.id
    }

    /// Whether this pane's pages are private: nothing it loads is filed in
    /// the history, and scripting answers no history for it.
    public var isPrivateBrowsing: Bool { resolvedJar.isPrivateBrowsing }
}
