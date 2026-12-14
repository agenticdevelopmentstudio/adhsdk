import AppKit
import Combine

import AgenticDeveloperHubSDKUI
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreUI
import AgenticDeveloperHubSDKCoreMacOS

/// The toolbar's item identifiers. Private to this file, exactly as
/// `NotesWindowToolbar` keeps its own: nothing outside names them in code, and
/// the UI suite reaches these controls by the string value.
private extension NSToolbarItem.Identifier {
    static let projectSearch = NSToolbarItem.Identifier("project.toolbar.search")
    static let projectHelp = NSToolbarItem.Identifier("project.toolbar.help")
}

/// The shelf toggle beside the traffic lights. Module-wide rather than private
/// like the rest: the empty project window carries the same toggle, and the
/// UI suite finds it by this one string in either.
extension NSToolbarItem.Identifier {
    static let projectToggleShelf = NSToolbarItem.Identifier("project.toolbar.toggle-shelf")
    /// Tracks the shelf's divider, so the toggle stays over the shelf and the
    /// window title starts over the project — Xcode's navigator.
    static let projectShelfSeparator = NSToolbarItem.Identifier("project.toolbar.shelf-separator")
    /// The window's title, after the separator: left-justified over the
    /// project, as Xcode puts its scheme and title, not over the shelf.
    static let projectTitle = NSToolbarItem.Identifier("project.toolbar.title")
}

extension WindowToolbarItem {
    /// The leading end of a project window's toolbar: the shelf toggle, over
    /// the shelf, the separator that tracks the shelf's divider, and the
    /// window's title over the project. The window hides AppKit's own title,
    /// which stays beside the traffic lights whatever the toolbar says. Shared
    /// by the project window and the empty one, which must look the same
    /// (`dry`).
    @MainActor
    static func projectShelfItems(
        toggleAction: Selector,
        splitView: @escaping @MainActor () -> NSSplitView?
    ) -> [WindowToolbarItem] {
        [
            .button(
                identifier: .projectToggleShelf,
                symbol: "sidebar.left",
                label: "Projects",
                action: toggleAction),
            .trackingSeparator(identifier: .projectShelfSeparator, splitView: splitView, dividerIndex: 0),
            .windowTitle(identifier: .projectTitle)
        ]
    }
}

/// What a project remembers about its window, under `project_setting`.
///
/// Namespaced by hand rather than by a wrapper: unlike pane state, these keys
/// are not shared with anything a pane writes, so the prefix is documentation
/// rather than a collision guard.
private enum ProjectWindowSetting {
    static let drawerOpen = "drawer.open"
    static let drawerTab = "drawer.tab"
    static let drawerWidth = "drawer.width"
}

/// A project's window. Its geometry persists per project, under a window id
/// built from the repo id: two projects open side by side are two windows the
/// user has placed differently, and one id for both would mean each remembers
/// only where the other was closed. (`WindowRegistry` also assumes one live
/// controller per id, which a shared id quietly broke.) Content layout — the
/// per-tab nested split tree, tab arrangement, active tab — lives in the
/// project database, keyed by the same repo id.
///
/// The window's content view is a generic `MultiTabbedViewController` from the
/// toolkit. Each tab hosts its own `ComposableTabsViewController` rooted at
/// the layout tree persisted for that tab.
///
/// The tab count is global across edges: one project-level "tab" is a
/// group with one member tab per enabled edge, all sharing a title.
/// Creating a tab creates a member on every enabled edge, closing any
/// member closes its whole group, and a newly enabled edge is topped up
/// to one member per group.
@MainActor
public final class ComposableTabsWindowController: WindowController<NSViewController>, NSMenuItemValidation {

    /// The window-id prefix, and the id every project window used before
    /// geometry became per-project. Kept as the prefix so a stored frame is
    /// recognisably a project window's in `UserDefaults`.
    public static let windowIDPrefix = "projectWindow"

    /// The window id for one project. Deleting the project is what deletes the
    /// frame — see `WindowFrameManager.clearSavedState(for:)`.
    public static func windowID(for repoID: UUID) -> String {
        "\(windowIDPrefix).\(repoID.uuidString)"
    }

    private struct TabGroup {
        let id: UUID
        var title: String
        var members: [Edge: UUID]
        /// Shared by every member tab in the group — see
        /// `ComposableTabsViewController.workingDirectory`.
        let workingDirectory: URL
    }

    public let project: ProjectWorkspace
    private let tabbed: MultiTabbedViewController

    /// Supplies what each tab shows in the edge bar. The project controller
    /// (a later task) sets this; a window with none falls back to a plain
    /// title button — see `tabItem(for:on:)`.
    public weak var tabItemDataSource: ComposableTabsTabItemDataSource?

    /// The window's content: the tabs, with the footer under them. Held so the
    /// footer can be reached without walking `window?.contentViewController`,
    /// which is nil until the window loads.
    private let content: WindowFooterContentViewController

    /// The footer host, for a test that has to reach the tabs through it.
    var footerContent: WindowFooterContentViewController { content }

    /// What the window actually shows: the project shelf, when there is one,
    /// beside `content`.
    private let windowContent: ProjectWindowSplitViewController

    /// The project shelf — the project browser and the window's active
    /// projects — or `nil` for a window whose host has no projects to list.
    /// Whoever made the window wires its callbacks; the window only shows it,
    /// hides it and points it at itself.
    public let shelf: ProjectShelfViewController?

    /// A frame to open at instead of the saved one, set before the window is
    /// first shown: a project chosen from another window's shelf takes that
    /// window's place, and has to come up exactly where it was.
    public var inheritedFrame: NSRect?

    /// Stored, never a local in `configureWindow`: `NSToolbar.delegate` is
    /// `weak`, so a delegate with no other owner is deallocated the instant
    /// configuration returns, leaving a toolbar with no items and no error.
    ///
    /// `lazy` so the whole wiring is one initialiser call: a `let` cannot name
    /// `self` before `super.init`, which is what pushed target, search delegate
    /// and availability onto three separate later assignments. It is first
    /// forced during `init` itself — `installInitialTabs()` reaches it through
    /// the `activeTabDidChange` refresh, and the tail of `init` asks again —
    /// which is after `super.init`, and being after `super.init` is all `lazy`
    /// needs.
    ///
    /// Internal rather than private because a custom-view item only exists once
    /// the delegate has been asked for it, and a test with no window on screen
    /// has to do the asking itself.
    lazy var toolbarDelegate = WindowToolbarBuilder.Delegate(
        items: shelfToolbarItems + extraToolbarItems + [
            .flexibleSpace,
            .search(identifier: .projectSearch, placeholder: "Search"),
            .button(
                identifier: .projectHelp,
                symbol: "questionmark.circle",
                label: "Help",
                action: #selector(ComposableTabsWindowController.toggleHelp))
        ],
        target: self,
        searchDelegate: self,
        onSearchFieldCreated: { [weak self] field in
            self?.applySearchAvailability(to: field)
        }
    )

    /// The window's own toolbar items, after the shelf's and before the
    /// flexible space; each a `.targetedButton` aimed at whatever answers it.
    private let extraToolbarItems: [WindowToolbarItem]

    /// The titlebar search field, once the toolbar has built it.
    public var searchField: NSSearchField? { toolbarDelegate.searchField }

    /// The window's help, behind the protocol that keeps `NSDrawer`'s
    /// deprecation out of the chrome that asks for it: the toolbar descriptor,
    /// its `#selector` and the glyph refresh all talk to `HelpPresenting`,
    /// whose requirements carry no annotation. Built in `configureWindow(_:)`,
    /// because a drawer needs a window that exists.
    private var helpPresenter: (any HelpPresenting)?

    /// The same object as `helpPresenter`, at the type that has a drawer on it.
    ///
    /// Two references rather than a downcast: the window builds the presenter
    /// itself and knows the concrete type at that moment, so `helpDrawer` can
    /// say what it means instead of asking `as?` a question that would answer
    /// `nil` — silently, and wrongly — if a second `HelpPresenting` were ever
    /// installed here. The existential still earns its keep: everything the
    /// window *does* with help goes through it, which is what keeps the
    /// deprecation off `toggleHelp()` and its `#selector`.
    @available(macOS, deprecated: 10.13)
    private var projectHelpDrawer: ProjectHelpDrawerController?

    /// The pane the search field is currently pointed at, so a redundant
    /// refresh does not throw away what the user has typed.
    private var searchTargetNodeID: UUID?

    /// The strip across the bottom. Public because the UI suite and the
    /// scripting bridge both address it, and neither should have to know it
    /// arrived by composition.
    public var footer: WindowFooterBar { content.footer }

    /// Project-level tabs, in creation order.
    private var tabGroups: [TabGroup] = []

    /// The path of the directory the window is working in, drawn at the
    /// leading edge of the footer: `~ › Development › app`. It is chrome, not
    /// a pane strip, so it has no border of its own.
    private lazy var titleBreadcrumb: BreadcrumbView = {
        let crumbs = BreadcrumbView(rootURL: project.directoryURL, style: .homeRelative)
        crumbs.translatesAutoresizingMaskIntoConstraints = false
        crumbs.heightAnchor.constraint(equalToConstant: 18).isActive = true
        crumbs.setAccessibilityIdentifier("project.title.breadcrumb")
        crumbs.accessibilityScope = "project"
        crumbs.onSelect = { [weak self] url in self?.openFromTitleBreadcrumb(url) }
        return crumbs
    }()

    /// The directory the branch in the title was last read for, so a refresh
    /// that changes nothing does not run git again.
    private var titleDirectory: URL?

    /// The branch last read for each directory the title has named, so the
    /// title is drawn whole at once rather than as the name alone and then the
    /// name and branch a moment later. `.some(nil)` is a directory outside any
    /// repository.
    private var branchNames: [URL: String?] = [:]

    /// Set for the duration of `reloadTabs()`'s removal loop. `removeTab`
    /// fires `didSelectTab` for whichever member it activates next, and none
    /// of that callback's duties are meaningful mid-loop: `persistAllTabs()`
    /// would write the shrinking tab set the loop hasn't finished removing,
    /// overwriting the stored tabs `installInitialTabs()` is about to read
    /// back; `restoreFocusedLeafForActiveTab()` would schedule a first
    /// responder on a split controller the loop discards two statements
    /// later; and `refreshActivePaneChrome()` would recompute against tabs
    /// that are half gone. So the callback is suppressed wholesale, and
    /// `persistAllTabs()` checks the flag again for the paths that reach it
    /// by other routes.
    private var isReloadingTabs = false

    /// Live mapping from a tab's UUID to the tab's root `ComposableTabsViewController`.
    /// Used by the layout-change callback to rebuild a tab's `TabRecord`
    /// when the user splits / closes panes inside a tab.
    private var splitControllersByTabID: [UUID: ComposableTabsViewController] = [:]

    /// Last focused leaf nodeID per tab — written through every time the
    /// window's first responder changes inside the active tab. Persisted
    /// alongside the layout tree on the next save.
    private var focusedLeafByTabID: [UUID: UUID] = [:]

    private var firstResponderObserver: NSObjectProtocol?
    private var pendingFocusPersist: DispatchWorkItem?

    /// Up from the initializer until the project controller's first reconcile
    /// has settled (`reconcileDidSettle()`), for a window that has one; never
    /// up for a window with no reconcile behind it (a File Browser, Document
    /// or Git window, every layout test), where this window is the only writer
    /// of its rows and its first debounced write is the one that stores them.
    ///
    /// While it is up the two debounced writers — the focused leaf and the
    /// divider thicknesses — are held rather than run: the live tab set is
    /// the placeholder the window was built with, and a write of it that lands
    /// before the reconcile's (a scan that outlasts the debounce) is kept by
    /// the reconcile as the main checkout's tab for good. What was held is
    /// written when the reconcile settles without writing, and dropped when it
    /// writes (`cancelPendingTabPersist()`), since the window then rebuilds.
    private var awaitsFirstReconcile: Bool

    /// A focus persist that fired while `awaitsFirstReconcile` was up.
    private var hasHeldFocusPersist = false
    private static let focusPersistDelay: DispatchTimeInterval = .milliseconds(250)

    /// Latched by `windowWillClose(_:)`. A window on its way out still lays
    /// out — the split views settle, their debounced thickness persist fires,
    /// and the responder chain comes apart — and each of those reaches
    /// `persistAllTabs()`, which would write the dying window's tab set over
    /// whatever the project has written since. Nothing of value is lost by
    /// refusing. Every *structural* change — split, close, add, remove,
    /// reorder, select, edge toggle — is written synchronously as it happens,
    /// by `persistTreeToDocument()`. Only two writers are debounced: divider
    /// thicknesses (300 ms) and the focused leaf (250 ms), and
    /// `windowWillClose` settles both before raising this flag — the
    /// thicknesses by flushing them, the focus by dropping it. The asymmetry
    /// is what each one is: a divider is a position the user put there by
    /// hand and expects to find again, while the focused leaf is a
    /// first-responder position that the next open re-derives anyway.
    ///
    /// The flush is itself conditional, and for the same reason this flag
    /// exists: see `windowWillClose(_:)`.
    ///
    /// Deliberately one-way, and deliberately not `isReloadingTabs`: that flag
    /// is raised and lowered around one loop precisely so the top-up persist in
    /// `installInitialTabs()` still runs. This one never comes down, because
    /// the window never comes back.
    private var isClosing = false

    /// Raised while one tab's arrangement is being put on the others.
    ///
    /// Both ways a tab wears the arrangement end in a layout change of its own
    /// — `rebuild(from:)` finishes by persisting the tree, and moving a divider
    /// makes the split view post a resize that the debounce turns into another
    /// change — so every tab the mirror touches calls the callback back. The
    /// flag stops the mirror recurring into itself and suppresses the per-tab
    /// writes; the tab the user actually touched writes once, for all of them,
    /// when the mirror is done.
    private var isMirroringArrangement = false

    /// True while `adopt(_:)` puts another window's configuration on this one:
    /// every tab reshaped would otherwise write a
    /// half-adopted project. `adopt` writes once, when it is done.
    private var isAdoptingConfiguration = false

    private var titlebarAccessory: NSTitlebarAccessoryViewController?
    private let arrangeButton = ArrangeModeTitlebarButton(accessibilityID: "project-window.arrange-button")
    private var cancellables = Set<AnyCancellable>()

    /// Keeps the room around the panes following the setting while the window
    /// is open, so the Spacing panel previews on the window behind its sheet.
    private var spacingObservers: [UserSettingObserver<Int>] = []

    /// Whether the user picked this project's Tab Bars. Until they do, the
    /// window follows the app-wide tab positions (`UserSettings.tabsPositions`)
    /// live and persists no edges; once they do, their choice is stored and
    /// the window stops following.
    private var hasExplicitEdgeChoice = false

    /// Re-applies the app-wide tab positions while there is no explicit choice.
    private var tabPositionsObserver: UserSettingObserver<TabPositions>?

    /// The tree holding its panes' shares while the shelf moves, if any. See
    /// `ComposableTabsViewController.holdThicknessFractions()`.
    private weak var sharesHeldBy: ComposableTabsViewController?

    /// Keeps the plane behind the panes following the theme.
    private var backdropObserver: ThemePaletteObserver?

    /// Keeps the `?` glyph following the theme. Made when the toolbar has
    /// actually built the button, and re-made whenever it builds a new one —
    /// see `refreshHelpButtonAppearance()`.
    private var helpThemeObserver: ThemePaletteObserver?

    /// The button `helpThemeObserver` is hosted on, which is whichever one the
    /// toolbar delegate last built. Weak because the delegate owns its buttons;
    /// a rebuilt toolbar simply leaves this `nil` until the next refresh.
    private weak var helpButton: NSButton?

    /// - Parameter tabItemDataSource: Assigned **before** the initial tabs are
    ///   installed, which is the only moment it can matter: `installInitialTabs()`
    ///   runs inside this initializer, and a data source set afterwards arrives
    ///   too late to be asked for a single tab item — every tab falls back to
    ///   `.title(record.title)` and the whole tree has to be thrown away and
    ///   rebuilt to correct it. Defaulted, because a window with no project
    ///   controller behind it (every layout test, the demo app) genuinely has
    ///   none.
    /// - Parameter shelf: The project shelf, wired by the caller. With none,
    ///   the window has no shelf and no toggle for one.
    /// - Parameter showsTabBars: false for a window with one fixed
    ///   arrangement and no top-level tabs to switch (the File Browser window).
    /// - Parameter showsPaneChrome: false for a window that is one pane and
    ///   nothing else (a Document window): no pane title bar, no pane outline
    ///   or active-pane border, and no frame spacing around the pane.
    /// - Parameter showsFooter: false for a window with no footer bar (a
    ///   Document window, for now).
    /// - Parameter extraToolbarItems: the window's own items, placed after the
    ///   shelf's and before the flexible space (the Git window's verbs).
    /// - Parameter awaitsFirstReconcile: true for a project window whose
    ///   project controller has yet to run its first reconcile; the caller
    ///   then owes `reconcileDidSettle()`. See `awaitsFirstReconcile`.
    public init(
        project: ProjectWorkspace,
        tabItemDataSource: ComposableTabsTabItemDataSource? = nil,
        shelf: ProjectShelfViewController? = nil,
        showsTabBars: Bool = true,
        showsPaneChrome: Bool = true,
        showsFooter: Bool = true,
        extraToolbarItems: [WindowToolbarItem] = [],
        awaitsFirstReconcile: Bool = false
    ) {
        self.project = project
        self.awaitsFirstReconcile = awaitsFirstReconcile
        self.shelf = shelf
        self.showsPaneChrome = showsPaneChrome
        self.extraToolbarItems = extraToolbarItems
        // Locals first: a stored property cannot be read back before
        // `super.init`, and the host needs the tab controller to wrap.
        let tabbed = MultiTabbedViewController()
        tabbed.showsTabBars = showsTabBars
        tabbed.showsCenterOutline = showsPaneChrome
        let content = WindowFooterContentViewController(
            contentViewController: tabbed,
            accessibilityPrefix: "project.footer",
            showsFooter: showsFooter
        )
        let windowContent = ProjectWindowSplitViewController(content: content, shelf: shelf)
        self.tabbed = tabbed
        self.content = content
        self.windowContent = windowContent
        super.init(windowID: Self.windowID(for: project.id), contentViewController: windowContent)

        self.windowSpec = WindowSpec(
            defaultSize: NSSize(width: 800, height: 500),
            minSize: NSSize(width: 400, height: 300),
            defaultPosition: .center,
            persistsFrame: true
        )
        self.windowTitle = project.displayName
        self.windowTitleSymbolName = project.repo.kind.isDocument ? "doc" : "folder"
        // Full-size content: the panes' backdrop runs up behind a clear
        // titlebar, as Settings' does — see `configureWindow(_:)`.
        self.windowStyleMask = [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView]
        self.minSize = NSSize(width: 400, height: 300)

        tabbed.delegate = self
        Self.applyPaneSpacing(frameSpacing, to: tabbed)
        backdropObserver = ThemePaletteObserver(host: tabbed.view) { [weak self] palette in
            self?.tabbed.centerBackgroundColor = NSColor(palette.projectPaneBackdrop)
            self?.tabbed.centerOutlineColor = NSColor(palette.projectPaneOutline)
            // The window's own background too: it is what shows in the instant
            // before the content draws, and through the titlebar during a
            // live resize.
            self?.window?.backgroundColor = NSColor(palette.projectPaneBackdrop)
            self?.refreshShelfToggleAppearance()
        }
        windowContent.onShelfVisibilityChange = { [weak self] in
            self?.refreshShelfToggleAppearance()
        }
        // The shelf's room comes out of every pane in proportion to its width,
        // not out of whichever pane holds its width least: the shares are read
        // before the move and held until it is over. Released on the tree that
        // took them, which is not the active one if the tab changed meanwhile.
        windowContent.onShelfWillMove = { [weak self] in
            guard let self, let split = activeSplit else { return }
            if sharesHeldBy !== split { sharesHeldBy?.releaseThicknessFractions() }
            sharesHeldBy = split
            split.holdThicknessFractions()
        }
        windowContent.onShelfDidMove = { [weak self] in
            self?.sharesHeldBy?.releaseThicknessFractions()
            self?.sharesHeldBy = nil
        }
        spacingObservers = PaneSpacing.edgeSettings.values.map { setting in
            UserSettingObserver(setting) { [weak self] _ in
                guard let self else { return }
                Self.applyPaneSpacing(frameSpacing, to: tabbed)
            }
        }
        self.tabItemDataSource = tabItemDataSource
        installInitialTabs()
        tabPositionsObserver = UserSettingObserver(UserSettings.tabsPositions) { [weak self] _ in
            self?.followGlobalTabPositions()
        }

        // The pane the user is working in is tracked once for the whole app;
        // this window only cares when the change is its own.
        NotificationCenter.default.publisher(for: ComposableTabsActivePane.didChangeNotification)
            .sink { [weak self] notification in
                // Unwrap before comparing: a notification with no window and a
                // controller whose window is still nil would otherwise match
                // as `nil === nil`, and every such post would refresh this
                // window. Same shape as `ComposableTabsActivePane`'s observer.
                guard let self, let changed = notification.object as? NSWindow,
                      changed === self.window else { return }
                self.refreshActivePaneChrome()
            }
            .store(in: &cancellables)

        refreshActivePaneChrome()
    }

    /// Whether this window's panes wear their chrome — see `init`.
    private let showsPaneChrome: Bool

    /// The room left around the panes: the user's frame spacing, or none for
    /// a window whose one pane runs to its edges.
    private var frameSpacing: NSEdgeInsets {
        showsPaneChrome ? PaneSpacing.contentInsets : NSEdgeInsetsZero
    }

    /// A tree root built for this window, stripped of pane chrome when the
    /// window shows none. Both properties stamp down the subtree.
    private func applyPaneChrome(to root: ComposableTabsViewController) {
        guard !showsPaneChrome else { return }
        root.showsPaneTitleBars = false
        root.showsPaneOutlines = false
    }

    /// The file a Document window is showing, set by whoever follows its
    /// Document pane's focus. The window's title is this file's name; `nil`
    /// falls back to the project's display name.
    public var titleDocumentURL: URL? {
        didSet {
            guard titleDocumentURL != oldValue else { return }
            titleDirectory = nil
            refreshTitle()
        }
    }

    /// Hands the window's spacing to the tabs: the room around the panes, and
    /// where a side bar's first tab begins.
    ///
    /// Both come from the same insets, so they are applied together — a top
    /// spacing that moved the panes down without moving the tabs with them
    /// would break the alignment the tab is there to show.
    /// `MultiTabbedViewController` is generic and knows nothing about pane
    /// chrome, so the arithmetic belongs here, where the spacing and the
    /// pane's own title bar are both in view.
    static func applyPaneSpacing(_ insets: NSEdgeInsets, to tabbed: MultiTabbedViewController) {
        tabbed.contentInsets = insets
        let firstTabTop = insets.top + ComposableTabsPaneViewController.titleBarBottom
        tabbed.setTabStartInset(firstTabTop, for: .left)
        tabbed.setTabStartInset(firstTabTop, for: .right)
    }

    isolated deinit {
        if let firstResponderObserver {
            NotificationCenter.default.removeObserver(firstResponderObserver)
        }
    }

    /// A project opened for the first time has no frame of its own, and the
    /// spec's default — the same rect at the centre of the main screen for
    /// every project — lands it squarely on top of whatever project window is
    /// already there. It takes the shape of the window the user is working
    /// in instead: the front project window's size, cascaded down and right
    /// from it so both stay in view (`cascadeTopLeft(from:)` keeps it on
    /// screen). With no project window open, it goes where the last one the
    /// user worked in was saved.
    public override func placeWindowWithoutSavedFrame(_ window: NSWindow) {
        let sibling = NSApp.orderedWindows.first { other in
            other !== window && other.isVisible && other.windowController is ComposableTabsWindowController
        }
        if let sibling {
            var frame = window.frame
            frame.size = sibling.frame.size
            window.setFrame(frame, display: false)
            // The first call puts this window's top left on the sibling's and
            // answers the next cascade step; the second moves it there.
            let next = window.cascadeTopLeft(from: NSPoint(x: sibling.frame.minX, y: sibling.frame.maxY))
            window.cascadeTopLeft(from: next)
            return
        }
        guard let lastID = UUID(uuidString: UserSettings.lastActiveProjectWindow.currentValue),
              lastID != project.id,
              let spec = windowSpec,
              let frame = WindowManager.shared.frames.savedFrame(for: Self.windowID(for: lastID), spec: spec)
        else { return }
        window.setFrame(frame, display: false)
    }

    /// A unified toolbar, matching the Notes window, and the help drawer. The
    /// window title stays visible here where it does not in Notes: the title is
    /// the project's name, which is the one thing the toolbar does not say.
    /// With a shelf, the toolbar draws it after the shelf's tracking
    /// separator, so it is left-justified over the project rather than over
    /// the shelf.
    ///
    /// Deliberately deprecated, exactly as `SettingsWindow`'s override is:
    /// `ProjectHelpDrawerController` wraps `NSDrawer`, and naming it from
    /// inside a deprecated declaration is what keeps the wrapper's deprecation
    /// from leaking outward. Nothing of ours calls this override —
    /// `loadWindow()` calls the base method — so the annotation warns nobody.
    @available(macOS, deprecated: 10.13, message: "Builds the NSDrawer-backed help presenter")
    public override func configureWindow(_ window: NSWindow) {
        super.configureWindow(window)
        if shelf != nil {
            footer.leadingAccessory = titleBreadcrumb
        }
        toolbarDelegate.titleSymbolName = windowTitleSymbolName
        window.toolbar = toolbarDelegate.makeToolbar(identifier: "project.toolbar")
        // Settings' seamless titlebar, shared with the Coding Partner window.
        // The title stays — see above.
        WindowTitlebarAccessory.applyIntegratedTitlebar(to: window)
        // The toolbar draws the title — after the shelf toggle when there is
        // a shelf, first when there is none — so it is the same size and on
        // the same line as the toolbar's controls in every window.
        window.titleVisibility = .hidden
        toolbarDelegate.titleWindow = window
        // A window built in code has no key-view loop of its own, so Tab
        // stopped at the first list it reached and never left it: the file
        // tree kept the focus however many times Tab was pressed. The panes
        // come and go, so AppKit recomputes the loop from the view tree each
        // time it changes, and Tab walks every pane in reading order.
        window.autorecalculatesKeyViewLoop = true

        // The window, not `self.window`: this runs *during* `loadWindow()`, so
        // the controller's own property is not pointing at it yet.
        let presenter = ProjectHelpDrawerController(parentWindow: window, project: project)
        presenter.setHelp(Self.helpContent)
        presenter.onVisibilityChange = { [weak self] in
            self?.refreshHelpButtonAppearance()
        }
        helpPresenter = presenter
        projectHelpDrawer = presenter
    }

    public override func showWindow(_ sender: Any?) {
        // `NSWindowController.init(window: nil)` (which SingleWindowController
        // chains into) leaves `isWindowLoaded = true`, so the default
        // `showWindow(_:)` never calls `loadWindow()`. Force it here so the
        // first `showWindow(_:)` actually produces a visible window.
        if window == nil { loadWindow() }
        super.showWindow(sender)
        installFirstResponderObserverIfNeeded()
        installTitlebarAccessoryIfNeeded()
        installTitlebarBorderIfNeeded()
        restoreFocusedLeafForActiveTab(unlessShelfHasFocus: true)
        refreshActivePaneChrome()
        refreshHelpButtonAppearance()
        refreshShelfToggleAppearance()
        shelf?.reveal(repoID: project.id)
    }

    /// Applies `inheritedFrame` once the window exists. After the base class
    /// has restored or placed the window, so it wins over both; and the
    /// delegate is wired by then, so the frame is saved as this project's —
    /// which is right, because that is where the window now is.
    public override func loadWindow() {
        super.loadWindow()
        if let inheritedFrame, let window {
            window.setFrame(inheritedFrame, display: false)
            self.inheritedFrame = nil
        }
    }

    // MARK: - Project shelf

    /// The shelf toggle and the title after it, or the title alone in a
    /// window with no shelf.
    private var shelfToolbarItems: [WindowToolbarItem] {
        guard shelf != nil else { return [.windowTitle(identifier: .projectTitle)] }
        return WindowToolbarItem.projectShelfItems(
            toggleAction: #selector(ComposableTabsWindowController.toggleShelf),
            splitView: { [weak self] in self?.windowContent.splitView })
    }

    public var isShelfVisible: Bool { windowContent.isShelfVisible }

    /// Whether this window has a project shelf at all (ADTerminal's do not).
    public var hasShelf: Bool { shelf != nil }

    @objc public func toggleShelf() {
        windowContent.toggleShelf()
    }

    /// Opens or closes the shelf on `panel` — ⌘0 and ⌘1.
    public func toggleShelfPanel(_ panel: ProjectShelfPanel) {
        windowContent.toggleShelfPanel(panel)
    }

    /// The panel the shelf is showing, nil while it is put away or in a
    /// window with no shelf.
    public var shownShelfPanel: ProjectShelfPanel? { windowContent.shownShelfPanel }

    /// Shows the shelf on `panel`, or puts it away for nil — what a script
    /// setting `shelf panel` asks. Unlike ⌘0/⌘1 it never toggles: asking for
    /// the panel already showing leaves it showing.
    public func showShelfPanel(_ panel: ProjectShelfPanel?) {
        let current = shownShelfPanel
        guard current != panel else { return }
        if let panel {
            windowContent.toggleShelfPanel(panel)
        } else if let current {
            windowContent.toggleShelfPanel(current)
        }
    }

    public func setProjectAreaBusy(_ busy: Bool) {
        windowContent.setContentBusy(busy)
    }

    /// The shelf's visibility and width, for the window swapped in for this
    /// one to take over.
    public var shelfLayout: ProjectShelfLayout { windowContent.shelfLayout }

    public func adoptShelfLayout(_ layout: ProjectShelfLayout) {
        windowContent.adoptShelfLayout(layout)
    }

    public func landShelfSlide() {
        windowContent.landShelfSlide()
    }

    /// Keeps the toggle reading as the state it toggles — filled and accented
    /// while the shelf is out, quiet while it is away. The toolbar builds its
    /// items lazily, so this is called again once the window is on screen.
    private func refreshShelfToggleAppearance() {
        guard let button = toolbarDelegate.button(for: .projectToggleShelf) else { return }
        WindowToolbarBuilder.applyDisclosureAppearance(
            to: button,
            disclosed: isShelfVisible,
            outlineSymbol: "sidebar.left",
            filledSymbol: "sidebar.left",
            showTooltip: "Show Projects",
            hideTooltip: "Hide Projects")
    }

    // MARK: - Titlebar accessories

    /// Two buttons, right-aligned: the arrange toggle, then the project's
    /// settings. Which tab bars a window shows moved into those settings — it
    /// is a property of the project, not a thing to flick on and off from the
    /// titlebar while working.
    /// A one-point line under the title bar, so the title and its controls
    /// read as a bar of their own above the panes. A view, not
    /// `titlebarSeparatorStyle`: a transparent titlebar over full-size content
    /// draws no separator at all.
    private var titlebarBorder: NSView?

    private func installTitlebarBorderIfNeeded() {
        guard titlebarBorder == nil, let window, let content = window.contentView,
              let guide = window.contentLayoutGuide as? NSLayoutGuide else { return }
        let border = NSView()
        border.wantsLayer = true
        border.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(border, positioned: .above, relativeTo: nil)
        border.observeTheme { border, palette in
            border.layer?.backgroundColor = palette.nsColor(.outline).cgColor
        }
        NSLayoutConstraint.activate([
            border.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            border.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            border.topAnchor.constraint(equalTo: guide.topAnchor),
            border.heightAnchor.constraint(equalToConstant: 1)
        ])
        border.setAccessibilityIdentifier("project-window.titlebar-border")
        titlebarBorder = border
    }

    private func installTitlebarAccessoryIfNeeded() {
        guard titlebarAccessory == nil, let window else { return }

        let settings = WindowTitlebarAccessory.makeButton(
            symbolName: "gearshape",
            description: "Project Settings",
            toolTip: "Project settings",
            target: self,
            action: #selector(showProjectSettings(_:))
        )
        settings.accessibilityID("project-window.project-settings-button")

        titlebarAccessory = WindowTitlebarAccessory.install([arrangeButton.button, settings], in: window)
        arrangeButton.attach(to: window)
    }

    // MARK: - Adding panes

    /// Splits a pane showing `viewID` off the active pane, along the axis the
    /// layout spec prefers for it — what the arrange overlay's Add does, for a
    /// menu command that names the view up front. Returns `false`, changing
    /// nothing, when the tab has no pane or the spec does not allow another
    /// one of these beside it.
    @discardableResult
    public func addPaneBesideActivePane(showing viewID: ComposableTabsViewID) -> Bool {
        guard let pane = activePane,
              let split = pane.parent as? ComposableTabsViewController,
              let insertion = split.allowedInsertions(beside: pane).first(where: { $0.viewID == viewID })
        else { return false }
        split.split(pane, adding: viewID, direction: insertion.preferredAxis == .horizontal ? .right : .below)
        return true
    }

    /// Whether `addPaneBesideActivePane(showing:)` would add `viewID` now.
    public func canAddPaneBesideActivePane(showing viewID: ComposableTabsViewID) -> Bool {
        guard let pane = activePane, let split = pane.parent as? ComposableTabsViewController else { return false }
        return split.allowedInsertions(beside: pane).contains { $0.viewID == viewID }
    }

    /// Every pane type this project's registry can build, placeholder aside,
    /// sorted by title — what Projects ▸ Add Project Panel lists. Whether
    /// one fits beside the active pane right now is
    /// `canAddPaneBesideActivePane(showing:)`'s to say.
    public var addablePaneChoices: [(viewID: ComposableTabsViewID, title: String, symbolName: String?)] {
        let registry = project.layout.registry
        return registry.registeredViewIDs
            .filter { $0 != .placeholder && !project.layout.spec.retiredViews.contains($0) }
            .map { viewID in
                let descriptor = registry.descriptor(for: viewID)
                return (viewID, descriptor.displayName, descriptor.symbolName)
            }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    // MARK: - Tab commands (File menu)

    /// What Reopen Tab brings back: the last tab closed in each project,
    /// keyed by project so a project window never reopens another project's
    /// tab. In memory only — a closed tab is not worth a schema.
    private struct ClosedTab {
        let title: String
        let workingDirectory: URL
    }
    private static var lastClosedTabByProject: [UUID: ClosedTab] = [:]

    /// File ▸ New Tab: a new project-level tab, exactly as the tab bar's "+"
    /// makes one.
    public func addTab() {
        addTabGroup()
    }

    /// The last tab stays — closing it is Close Window's job.
    public var canCloseActiveTab: Bool {
        tabGroups.count > 1 && tabbed.activeTabID != nil
    }

    /// File ▸ Close Tab: closes the active tab's whole group.
    public func closeActiveTab() {
        guard let id = tabbed.activeTabID else { return }
        closeTabGroup(containing: id)
    }

    /// The active tab's layout tree — `ComposableTabsViewContext.treeID` of
    /// every pane in it — so a host can reach what it keyed by tab.
    public var activeTreeID: UUID? {
        activeSplit?.nodeID
    }

    public var canReopenClosedTab: Bool {
        Self.lastClosedTabByProject[project.id] != nil
    }

    /// File ▸ Reopen Tab: a new tab with the closed one's title and working
    /// directory, wearing the window's current arrangement like every tab.
    /// Returns the reopened tab's group id, or `nil` when there was nothing to
    /// reopen.
    @discardableResult
    public func reopenClosedTab() -> UUID? {
        guard let closed = Self.lastClosedTabByProject.removeValue(forKey: project.id) else { return nil }
        return addTabGroup(title: closed.title, workingDirectory: closed.workingDirectory)
    }

    // MARK: - Project tabs by id (Cocoa Scripting)

    /// A new project-level tab, exactly as the tab bar's "+" makes one, with
    /// an optional title and working directory. Returns its group id, the id
    /// scripting names a project tab by.
    @discardableResult
    public func makeTab(title: String? = nil, workingDirectory: URL? = nil) -> UUID {
        addTabGroup(title: title, workingDirectory: workingDirectory)
    }

    /// Whether this window has the project tab `id` (a group id).
    public func hasTabGroup(id: UUID) -> Bool {
        tabGroups.contains { $0.id == id }
    }

    /// Whether the bar draws the tab `id` from its stored title. A tab whose
    /// bar hosts its checkout's branch pane shows the branch, which a rename
    /// cannot change.
    public func tabGroupShowsStoredTitle(id: UUID) -> Bool {
        guard let group = tabGroups.first(where: { $0.id == id }) else { return false }
        return group.members.allSatisfy { edge, memberID in
            guard let tab = tabbed.tabs(on: edge).first(where: { $0.id == memberID }) else { return true }
            if case .title = tab.item { return true }
            return false
        }
    }

    /// Renames the project tab `id` on every edge and saves it. Refused
    /// (`false`) for an unknown tab, an empty title, and a tab whose bar
    /// shows its branch (`tabGroupShowsStoredTitle(id:)`).
    @discardableResult
    public func renameTabGroup(id: UUID, to title: String) -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, tabGroupShowsStoredTitle(id: id),
              let index = tabGroups.firstIndex(where: { $0.id == id }) else { return false }
        tabGroups[index].title = trimmed
        for memberID in tabGroups[index].members.values {
            tabbed.renameTab(id: memberID, title: trimmed)
        }
        persistAllTabs()
        return true
    }

    /// Moves the project tab `id` to `index` (0-based, clamped) in the tab
    /// bar of every edge it is drawn on, so the edges keep one order, and
    /// saves it. Scripting's tab order follows the bar afterwards.
    @discardableResult
    public func moveTabGroup(id: UUID, to index: Int) -> Bool {
        guard let group = tabGroups.first(where: { $0.id == id }) else { return false }
        let clamped = max(0, min(index, tabGroups.count - 1))
        for (edge, memberID) in group.members {
            tabbed.moveTab(id: memberID, to: clamped, on: edge)
        }
        // `tabGroups` is the order scripting reads; make it the bar's.
        if let edge = Edge.allCases.first(where: { tabbed.isEdgeEnabled($0) }) {
            let order = tabbed.tabs(on: edge).map(\.id)
            tabGroups.sort { lhs, rhs in
                let left = lhs.members[edge].flatMap { order.firstIndex(of: $0) } ?? Int.max
                let right = rhs.members[edge].flatMap { order.firstIndex(of: $0) } ?? Int.max
                return left < right
            }
        }
        persistAllTabs()
        return true
    }

    /// Closes the project tab `id`, as its close button does. Refused
    /// (`false`) for an unknown tab and for the window's last tab.
    @discardableResult
    public func closeTabGroup(id: UUID) -> Bool {
        guard tabGroups.count > 1,
              let group = tabGroups.first(where: { $0.id == id }),
              let member = Edge.allCases.compactMap({ group.members[$0] }).first else { return false }
        closeTabGroup(containing: member)
        return true
    }

    /// Moves `pane` one step toward `direction` in its tab's layout, as the
    /// pane's own Move menu does. `false` when the pane is not in this window
    /// or the layout has no such move.
    @discardableResult
    public func movePane(
        _ pane: ComposableTabsPaneViewController, direction: ComposableTabsViewController.Direction
    ) -> Bool {
        guard let root = splitControllersByTabID.values.first(where: { controller in
            controller.allLeaves().contains { $0 === pane }
        }) else { return false }
        return root.move(pane, direction)
    }

    // MARK: - Arrange mode and project settings

    /// Also the target of the Window ▸ Arrange menu item, reached down the
    /// responder chain — one action for both, so the checkmark and the button
    /// tint can never disagree.
    @objc
    public func toggleArrangeMode(_ sender: Any?) {
        guard let window else { return }
        ComposableTabsArrangeMode.shared.toggle(in: window)
    }

    public func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(toggleArrangeMode(_:)) {
            menuItem.state = ComposableTabsArrangeMode.shared.isEnabled(in: window) ? .on : .off
        }
        if menuItem.action == #selector(performTextFinderAction(_:)) {
            // Reached only when no text view below took the command: Find…
            // is the window's search, Find Next and Previous are nothing here.
            return menuItem.tag == NSTextFinder.Action.showFindInterface.rawValue
                && searchField?.isEnabled == true
        }
        return true
    }

    /// Edit > Find > Find… (⌘F) with no text view to take it: the window's
    /// own search. `beginSearchInteraction()` expands an item the toolbar has
    /// collapsed to its magnifier and focuses the field, which is the only
    /// keyboard route to it then: Tab passes over a collapsed field.
    public override func performTextFinderAction(_ sender: Any?) {
        guard ((sender as? NSMenuItem)?.tag ?? (sender as? NSControl)?.tag)
                == NSTextFinder.Action.showFindInterface.rawValue,
              searchField?.isEnabled == true,
              let item = window?.toolbar?.items.first(where: { $0.itemIdentifier == .projectSearch })
                as? NSSearchToolbarItem
        // NSResponder declares this action but does not implement it: there is no super to pass to.
        else { return }
        item.beginSearchInteraction()
    }

    @objc
    public func showProjectSettings(_ sender: Any?) {
        guard let contentViewController = window?.contentViewController else { return }
        let settings = ComposableTabsSettingsViewController(
            isEdgeEnabled: { [weak self] edge in self?.tabbed.isEdgeEnabled(edge) ?? false },
            setEdgeEnabled: { [weak self] edge, enabled in self?.setEdgeEnabled(edge, enabled) },
            useGlobalTabPositions: { [weak self] in self?.useGlobalTabPositions() },
            topics: project.layout.registry.makeProjectSettingsTopics(for: project)
        )
        contentViewController.presentAsSheet(settings)
    }

    /// Single entry point for the user's edge toggling (project settings and
    /// Cocoa Scripting alike) so a freshly enabled edge is always topped up to
    /// the global tab count and the edge set is persisted. Disabling keeps
    /// the edge's members so re-enabling restores them. A toggle that changes
    /// anything is the project's explicit Tab Bars choice: from then on the
    /// window keeps its own edges rather than following the app-wide ones.
    public func setEdgeEnabled(_ edge: Edge, _ enabled: Bool) {
        guard applyEdge(edge, enabled) else { return }
        hasExplicitEdgeChoice = true
        persistAllTabs()
    }

    /// Drops the project's own Tab Bars choice, so the window follows the
    /// app-wide tab positions again, live, as a project that never chose does.
    /// The stored choice is cleared first (`enabledEdges: []` writes "no
    /// choice"), then the global edges are applied; that save writes no edges,
    /// so the cleared choice stays cleared.
    public func useGlobalTabPositions() {
        guard !isReloadingTabs, !isClosing else { return }
        hasExplicitEdgeChoice = false
        persistAllTabs(clearingEdgeChoice: true)
        followGlobalTabPositions()
    }

    /// Turns `edge` on or off and tops a newly enabled edge up, without making
    /// or persisting a choice. Returns whether anything changed.
    @discardableResult
    private func applyEdge(_ edge: Edge, _ enabled: Bool) -> Bool {
        guard tabbed.isEdgeEnabled(edge) != enabled else { return false }
        // The last enabled edge stays enabled. A window with no tab bar has no
        // tabs, therefore no panes, and no control anywhere in it to bring one
        // back — the only way out would be the titlebar settings button
        // (`principle-of-least-astonishment`).
        guard enabled || Edge.allCases.contains(where: { $0 != edge && tabbed.isEdgeEnabled($0) }) else {
            return false
        }
        tabbed.setEdgeEnabled(edge, enabled)
        if enabled {
            topUpTabs(on: edge)
        }
        return true
    }

    /// Puts the app-wide tab positions on a window with no Tab Bars choice of
    /// its own — every enable before any disable, for the reason
    /// `enabledTabEdgeNames` gives — and saves the tabs any newly enabled edge
    /// gained. The save writes no edges, so the project keeps following.
    /// Internal for tests, which cannot see the setting's live delivery: the
    /// static setting is bound to the `UserSettings.shared` of its first use.
    func followGlobalTabPositions() {
        guard !hasExplicitEdgeChoice, !isReloadingTabs, !isClosing else { return }
        let wanted = ProjectWorkspace.globalEnabledEdges
        var changed = false
        for edge in Edge.allCases where wanted.contains(edge) {
            changed = applyEdge(edge, true) || changed
        }
        for edge in Edge.allCases where !wanted.contains(edge) {
            changed = applyEdge(edge, false) || changed
        }
        if changed { persistAllTabs() }
    }

    /// Gives `edge` one member tab per group so its count matches the
    /// global tab count. Returns whether it had to create any.
    @discardableResult
    private func topUpTabs(on edge: Edge) -> Bool {
        var created = false
        for (index, group) in tabGroups.enumerated() where group.members[edge] == nil {
            let id = UUID()
            let split = makeSplitController(for: id, workingDirectory: group.workingDirectory)
            let record = TabRecord(
                id: id,
                groupID: group.id,
                edge: edge,
                title: group.title,
                root: split.snapshotNode(),
                workingDirectory: storedWorkingDirectory(group.workingDirectory)
            )
            let tab = MultiTabbedViewController.Tab(
                id: id, groupID: group.id, item: tabItem(for: record, on: edge), viewController: split)
            tabbed.insertTab(tab, at: index, on: edge)
            tabGroups[index].members[edge] = id
            created = true
        }
        return created
    }

    /// Creates a project-level tab: one member per enabled edge, all
    /// sharing a title, and activates the member on the primary edge.
    @discardableResult
    private func addTabGroup(title: String? = nil, workingDirectory: URL? = nil) -> UUID {
        let title = title ?? "Tab \(tabGroups.count + 1)"
        var group = TabGroup(
            id: UUID(), title: title, members: [:],
            workingDirectory: workingDirectory ?? project.directoryURL)
        for edge in Edge.allCases where tabbed.isEdgeEnabled(edge) {
            let id = UUID()
            // The group's directory, never `project.directoryURL` again: the
            // group is what decides where its members work — that is why
            // `topUpTabs(on:)` reads it — and naming the same default twice
            // is a second source of truth that only has to be edited once to
            // start disagreeing with the record written three lines below.
            let split = makeSplitController(for: id, workingDirectory: group.workingDirectory)
            let record = TabRecord(
                id: id,
                groupID: group.id,
                edge: edge,
                title: title,
                root: split.snapshotNode(),
                workingDirectory: storedWorkingDirectory(group.workingDirectory)
            )
            tabbed.addTab(
                .init(id: id, groupID: group.id, item: tabItem(for: record, on: edge), viewController: split),
                on: edge)
            group.members[edge] = id
        }
        tabGroups.append(group)
        // The member on the primary edge — the first enabled one in top,
        // left, right, bottom order — is the one that comes up in front.
        let primary = tabbed.primaryEdge
        if let id = group.members[primary] {
            tabbed.selectTab(id: id, on: primary)
        }
        persistAllTabs()
        // `selectTab(id:on:)` above already fired `activeTabDidChange`, and
        // that callback runs after `refreshCenterContent()`, so the primary
        // recompute has already happened. This one is belt and braces for the
        // asynchronous half: in a real window the pane swap posts
        // `ComposableTabsActivePane.didChangeNotification` as views come and
        // go, and `livePanes` orders out of an unordered `NSHashTable`, so a
        // recompute racing those posts can name either pane. Guarded and
        // idempotent, so keeping it costs one comparison.
        refreshActivePaneChrome()
        return group.id
    }

    /// What `record` should show in the edge bar. Falls back to a plain title
    /// button when no data source is set — the window controller still works,
    /// on its own, exactly as it always has.
    private func tabItem(for record: TabRecord, on edge: Edge) -> TabItem {
        tabItemDataSource?.composableTabsWindowController(self, tabItemFor: record, on: edge) ?? .title(record.title)
    }

    /// The `TabItem` actually installed for every tab on `edge`, right now.
    /// Internal, not `private`, and reached only through `@testable import` —
    /// a test needs to tell a hosted pane (`.viewController`) apart from a
    /// plain title button (`.title`), which `scriptingTabs(branch:)` cannot
    /// answer: it reports a group's stored title regardless of which case
    /// installed it.
    func tabItems(on edge: Edge) -> [TabItem] {
        tabbed.tabs(on: edge).map(\.item)
    }

    private func makeSplitController(
        for tabID: UUID, workingDirectory: URL
    ) -> ComposableTabsViewController {
        let split = ComposableTabsViewController.make(
            from: currentArrangement()?.inFreshIDs() ?? project.layout.blueprint(),
            project: project,
            workingDirectory: workingDirectory,
            isRoot: true
        )
        applyPaneChrome(to: split)
        wireLayoutCallback(on: split, tabID: tabID)
        splitControllersByTabID[tabID] = split
        return split
    }

    /// The arrangement this project's tabs wear: the tab in front, or the
    /// first tab there is when nothing is active yet.
    ///
    /// `nil` only before any tab exists — the very first tab of a project has
    /// nothing to copy and starts from the layout's blueprint. Read in tab
    /// order rather than off `splitControllersByTabID`, whose order is a
    /// dictionary's: a project reopening two tabs must not get one shape or the
    /// other depending on how the hashing fell.
    private func currentArrangement() -> LayoutNode? {
        if let activeTabID = tabbed.activeTabID, let split = splitControllersByTabID[activeTabID] {
            return split.snapshotNode()
        }
        for edge in Edge.allCases {
            for tab in tabbed.tabs(on: edge) {
                if let split = splitControllersByTabID[tab.id] { return split.snapshotNode() }
            }
        }
        return nil
    }

    // MARK: - Scripting accessors

    /// One project-level tab, the way a reader sees it and therefore the way a
    /// script does: the *group*, not the member tabs it happens to be drawn as.
    ///
    /// A window with two edges enabled draws "Tab 1" on both bars, and vending
    /// the members would show a script two tabs of that name where there is
    /// one. Its members are listed too, because everything that enumerates
    /// panes has to go through them.
    ///
    /// A value type, made fresh on each read: it is a copy of what `TabGroup`
    /// already holds, and a cached one would be a second thing to invalidate
    /// every time a tab is renamed or an edge is toggled.
    public struct ScriptingTab {

        /// The persisted `project_tabs.group_id`.
        public let id: UUID
        public let title: String

        /// The group's member tabs on edges that are *enabled*, in
        /// `Edge.allCases` order. Disabling an edge keeps its members so that
        /// re-enabling restores them, but neither the tab bar nor its panes are
        /// on screen — so neither is in here.
        public let members: [(edge: Edge, tabID: UUID)]

        public var edges: [Edge] { self.members.map(\.edge) }
    }

    /// This window's project-level tabs, in creation order.
    public var scriptingTabGroups: [ScriptingTab] {
        tabGroups.map { group in
            ScriptingTab(
                id: group.id,
                title: liveGroupTitle(for: group),
                members: Edge.allCases.compactMap { edge in
                    guard tabbed.isEdgeEnabled(edge), let id = group.members[edge] else { return nil }
                    return (edge: edge, tabID: id)
                })
        }
    }

    /// A group's title the way a reader sees it, not the stored default it
    /// was created with: a data source can host a richer item whose own
    /// title changes independently (e.g. a pane's `title` following its
    /// session). Falls back to the stored `group.title` when the group has
    /// no installed member — which cannot happen for a real tab, but keeps
    /// this total rather than force-unwrapping a lookup.
    private func liveGroupTitle(for group: TabGroup) -> String {
        for edge in Edge.allCases {
            guard let id = group.members[edge],
                  let tab = tabbed.tabs(on: edge).first(where: { $0.id == id }),
                  // A hosted item whose view controller has no `title` reports
                  // `""`, which is not a name a script should read as the
                  // tab's. Treat it the same as no installed member.
                  !tab.title.isEmpty else { continue }
            return tab.title
        }
        return group.title
    }

    /// Storage's convention for a tab's working directory: `nil` means the
    /// project's own directory (see `TabRecord.workingDirectory`). Records
    /// built for a freshly created tab must follow it too, or a data source
    /// sees the same tab two different ways depending on whether it was just
    /// created or restored from storage. Resolved, not standardized, for the
    /// reason `ProjectCheckout.init` resolves.
    private func storedWorkingDirectory(_ directory: URL) -> URL? {
        directory.resolvingSymlinksInPath() == project.directoryURL.resolvingSymlinksInPath()
            ? nil
            : directory
    }

    /// This window's tabs, as scripting values. `branch` resolves a working
    /// directory to a branch name — `ProjectWindowManager+Scripting.swift`
    /// supplies the real lookup, through the project's `ProjectController`
    /// and its per-checkout `BranchController`; a caller with no such
    /// controller (or a directory that is not a checkout) passes `{ _ in
    /// nil }`, which `ScriptableProjectTab` reports as an empty string.
    public func scriptingTabs(branch: (URL) -> String?) -> [ScriptableProjectTab] {
        scriptingTabGroups.map { group in
            let directory = tabGroups.first { $0.id == group.id }?.workingDirectory ?? project.directoryURL
            return ScriptableProjectTab(
                id: group.id,
                title: group.title,
                edges: group.edges.map(\.rawValue),
                project: project.displayName,
                workingDirectory: directory.path,
                branch: branch(directory) ?? "",
                window: self
            )
        }
    }

    /// Every pane in this window, on every tab and every enabled edge.
    ///
    /// Order is by tab, then by edge, then by the split tree's own leaf order,
    /// so a script that reads `panes` twice in a row gets the same order twice.
    public func allPanes() -> [ComposableTabsPaneViewController] {
        scriptingTabGroups.flatMap { self.leaves(of: $0) }
    }

    /// The panes in one project tab, by the tab's scripting id.
    public func panes(inTab identifier: String) -> [ComposableTabsPaneViewController] {
        guard let id = UUID(uuidString: identifier),
              let group = scriptingTabGroups.first(where: { $0.id == id }) else { return [] }
        return leaves(of: group)
    }

    /// The project tab a pane is on, or `nil` for a pane this window does not
    /// have.
    ///
    /// Here rather than derived from `panes(inTab:)` by the caller: that route
    /// rebuilds `scriptingTabGroups` once per tab and walks every leaf again
    /// each time, which is a quadratic answer to a question that is one pass —
    /// build the groups once, stop at the group that holds the pane.
    public func tabGroup(containing pane: ComposableTabsPaneViewController) -> ScriptingTab? {
        scriptingTabGroups.first { group in
            leaves(of: group).contains { $0 === pane }
        }
    }

    /// The working directory of the tab a pane is on — the project's own
    /// directory for a tab with none of its own, a worktree's for a worktree
    /// tab — or `nil` for a pane this window does not have. What a tool
    /// called from a pane resolves "here" to (`notations_current`).
    public func workingDirectory(ofTabContaining pane: ComposableTabsPaneViewController) -> URL? {
        guard let group = tabGroup(containing: pane) else { return nil }
        return tabGroups.first { $0.id == group.id }?.workingDirectory ?? project.directoryURL
    }

    /// Splits `pane`, adding a pane that shows `viewID`, and returns the new
    /// pane. `nil` when `pane` is not in this window or the spec refuses.
    ///
    /// The split asked is the pane's own enclosing one, exactly as
    /// `addPaneBesideActivePane` asks it: `ComposableTabsViewController.split`
    /// acts only on a direct child, and after the first split no pane is a
    /// direct child of the tab's root. The spec's allowances are honoured the
    /// same way, so a bounded view cannot be added past its `max`.
    ///
    /// `split` returns nothing; the new leaf is the one that was not there
    /// before, so this snapshots the root's leaves first. Its view is loaded
    /// before it is returned, because a pane builds its content in `loadView`
    /// and a caller reaching for `contentViewController` would otherwise find
    /// `nil` in a tab whose views have not loaded.
    public func splitPane(
        _ pane: ComposableTabsPaneViewController,
        adding viewID: ComposableTabsViewID,
        direction: ComposableTabsViewController.Direction
    ) -> ComposableTabsPaneViewController? {
        guard let (root, split) = splitHolding(pane, adding: viewID) else { return nil }
        let before = Set(root.allLeaves().map(\.nodeID))
        split.split(pane, adding: viewID, direction: direction)
        guard let added = root.allLeaves().first(where: { !before.contains($0.nodeID) }) else { return nil }
        _ = added.view
        return added
    }

    /// Whether `splitPane(_:adding:direction:)` would add `viewID` beside
    /// `pane`: the pane is in one of this window's tabs and the spec has room.
    public func canSplitPane(_ pane: ComposableTabsPaneViewController, adding viewID: ComposableTabsViewID) -> Bool {
        splitHolding(pane, adding: viewID) != nil
    }

    /// The tab's root and the split holding `pane`, when the spec allows
    /// `viewID` beside it.
    private func splitHolding(
        _ pane: ComposableTabsPaneViewController, adding viewID: ComposableTabsViewID
    ) -> (root: ComposableTabsViewController, split: ComposableTabsViewController)? {
        guard let root = splitControllersByTabID.values.first(where: { controller in
            controller.allLeaves().contains { $0 === pane }
        }),
            let split = (pane.parent as? ComposableTabsViewController)
                ?? (pane.host as? ComposableTabsViewController),
            split.allowedInsertions(beside: pane).contains(where: { $0.viewID == viewID })
        else { return nil }
        return (root, split)
    }

    private func leaves(of group: ScriptingTab) -> [ComposableTabsPaneViewController] {
        group.members.compactMap { splitControllersByTabID[$0.tabID] }.flatMap { $0.allLeaves() }
    }

    /// The titlebar search field's contents. Setting it searches, rather than
    /// only filling the field in — a script that sets a query and then reads
    /// the pane back would otherwise see a field that says one thing and a
    /// pane that shows another.
    ///
    /// Inert until the toolbar has built the field: before that `searchField`
    /// is `nil` and `searchTargetNodeID` has never been assigned — only the
    /// field-creation hook assigns it — so there is nothing to fill in and
    /// nothing to route to. That is a window that has not been on screen yet,
    /// which is not a window the scripting surface can name: `project window`
    /// enumerates the manager's open controllers, every one of which has been
    /// shown.
    public var searchQuery: String {
        get { searchField?.stringValue ?? "" }
        set {
            searchField?.stringValue = newValue
            routeSearch(newValue)
        }
    }

    /// The active project tab's id as a string, and the setter that selects
    /// one. The *group's* id, not the member's: that is what `project tab`
    /// means, and it is what a script was handed when it read the tab.
    public var selectedTabIdentifier: String {
        get {
            guard let activeTabID = tabbed.activeTabID else { return "" }
            return tabGroups.first { $0.members.values.contains(activeTabID) }?.id.uuidString ?? ""
        }
        set { if let id = UUID(uuidString: newValue) { selectTab(id: id) } }
    }

    /// Selects a project tab, on the first enabled edge it has a member on. An
    /// id that names no tab is ignored — a window with no selected tab is not a
    /// state this window has, and it is a worse answer to a typo than doing
    /// nothing.
    ///
    /// A script picking a tab means what a click on it means, so it takes the
    /// same tail: the tab is remembered, and the pane that was in front when
    /// the tab was last left comes back. `tabbed.selectTab` alone reports only
    /// `activeTabDidChange`, which deliberately does neither.
    public func selectTab(id: UUID) {
        guard let group = tabGroups.first(where: { $0.id == id }) else { return }
        for edge in Edge.allCases where tabbed.isEdgeEnabled(edge) {
            if let memberID = group.members[edge] {
                guard tabbed.activeTabID != memberID else { return }
                tabbed.selectTab(id: memberID, on: edge)
                tabWasActivated()
                return
            }
        }
    }

    /// The drawer, as a setting rather than a toggle — a script says what it
    /// wants, and saying it twice means the same as saying it once
    /// (`idempotency`).
    ///
    /// Warning-free, and so callable from a wrapper that carries no
    /// quarantine, because it goes through `HelpPresenting` like everything
    /// else the window does with help.
    public func setHelpVisible(_ visible: Bool) {
        guard visible != isHelpVisible else { return }
        toggleHelp()
    }

    /// Which drawer tab is showing; `nil` before the window has loaded.
    ///
    /// Through the presenter rather than through `helpDrawer`, for the reason
    /// `toggleHelp()` is: `String?` names no deprecated type, so nothing on
    /// this path — and nothing that reads it — has to carry the quarantine.
    public var helpDrawerTabID: String? { helpPresenter?.helpTabID }

    // MARK: - Tab-edge accessors (used by Cocoa Scripting bridges)

    /// Names of the tab edges currently enabled in this window. Names are
    /// lowercase: `"top"`, `"right"`, `"bottom"`, `"left"`. Order matches
    /// `Edge.allCases`.
    public var enabledTabEdgeNames: [String] {
        get { Edge.allCases.filter { tabbed.isEdgeEnabled($0) }.map(\.rawValue) }
        set {
            let normalized = Set(newValue.map { $0.lowercased() })
            // Enables first, then disables. `setEdgeEnabled` refuses to turn
            // off the last enabled edge — a window with no tab bar anywhere
            // has nowhere to put a tab — and that rule is stated per call, so
            // in `Edge.allCases` order it also refuses perfectly legal
            // *sets*: assigning `["bottom"]` to a window enabled only at the
            // top asks to disable top before bottom exists, the refusal
            // stands, and the window is left with both. Doing every enable
            // before any disable means the last-edge rule is only ever reached
            // by an assignment that genuinely names no edge at all.
            for edge in Edge.allCases where normalized.contains(edge.rawValue) {
                setEdgeEnabled(edge, true)
            }
            for edge in Edge.allCases where !normalized.contains(edge.rawValue) {
                setEdgeEnabled(edge, false)
            }
        }
    }

    // MARK: - Focused-leaf tracking

    private func installFirstResponderObserverIfNeeded() {
        guard firstResponderObserver == nil, let window else { return }
        // `NSWindow.didUpdateNotification` fires on every event-loop turn
        // where the window state changed — including first-responder
        // changes. Cheap to observe, debounced before we hit SQLite.
        firstResponderObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didUpdateNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshFocusedLeaf()
            }
        }
    }

    private func refreshFocusedLeaf() {
        guard let activeTabID = tabbed.activeTabID,
              let activeSplit = splitControllersByTabID[activeTabID] else { return }
        let newLeaf = activeSplit.focusedLeafNodeID
        let prior = focusedLeafByTabID[activeTabID]
        guard newLeaf != prior else { return }
        if let newLeaf {
            focusedLeafByTabID[activeTabID] = newLeaf
        } else {
            focusedLeafByTabID.removeValue(forKey: activeTabID)
        }
        refreshActivePaneChrome()
        scheduleFocusPersist()
    }

    private func scheduleFocusPersist() {
        pendingFocusPersist?.cancel()
        // Held, not run, while a reconcile is still to come: on a project's
        // first open the live tab set is the placeholder, and when its `git
        // worktree list` outlasts this debounce (a loaded machine, a large
        // repository) the write landed *before* the reconcile, which then kept
        // the placeholder as the main checkout's tab for good. Gated on the
        // pending reconcile rather than on whether tabs are stored, because a
        // standalone window has no reconcile and this is its first write.
        // Checked when the item fires, not when it is armed, because the
        // reconcile may have settled meanwhile.
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            guard !self.awaitsFirstReconcile else {
                self.hasHeldFocusPersist = true
                return
            }
            self.persistAllTabs()
        }
        pendingFocusPersist = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.focusPersistDelay, execute: work)
    }

    /// Drops a debounced focus-persist that has not fired yet.
    ///
    /// There are two writers of a project's tab rows — this window and the
    /// project controller's reconcile — and `saveTabs` is a full
    /// delete-then-insert, so the later write simply wins. The 250 ms delay on
    /// this one is long enough to land *after* reconcile has written, and what
    /// it would write is the window's live tab set: on a first open, the single
    /// placeholder tab, which then replaces the freshly reconciled worktree
    /// tabs outright.
    ///
    /// So reconcile calls this immediately before it writes. Only the pending
    /// item is cancelled — not persisting in general — because the write that
    /// follows is *also* ours, and `reloadTabs()` runs in the same main-actor
    /// turn as it, leaving no window for a new one to be armed in. The focus
    /// record the cancelled item was carrying is re-derived from the rebuilt
    /// tabs; it is a first-responder position, not user data.
    ///
    /// The splits' debounced thickness write is the other one, and it is
    /// dropped too: it reaches `persistAllTabs()` through `onLayoutDidChange`
    /// with the same live tab set, so a divider write armed by the first
    /// layout pass, landing after the reconcile, wrote the placeholder just as
    /// the focus write did. Anything held for `awaitsFirstReconcile` goes with
    /// them: the reconcile's write and the rebuild that follows supersede it.
    public func cancelPendingTabPersist() {
        pendingFocusPersist?.cancel()
        pendingFocusPersist = nil
        hasHeldFocusPersist = false
        for split in splitControllersByTabID.values {
            split.cancelPendingThicknessPersist()
        }
    }

    /// The project controller's reconcile has finished, whether or not it
    /// wrote. Lowers `awaitsFirstReconcile` and writes whatever the two
    /// debounced writers held meanwhile: the stored tabs now say what the
    /// reconcile settled on, so the live tab set is no longer a placeholder.
    /// After a reconcile that wrote, `cancelPendingTabPersist()` has already
    /// dropped all of it and this only lowers the flag. A no-op once lowered,
    /// so the caller may call it after every reconcile (`idempotency`).
    public func reconcileDidSettle() {
        guard awaitsFirstReconcile else { return }
        awaitsFirstReconcile = false
        for split in splitControllersByTabID.values {
            split.flushPendingThicknessPersist()
        }
        if hasHeldFocusPersist {
            hasHeldFocusPersist = false
            persistAllTabs()
        }
    }

    /// A closing window stops writing the project's tab rows.
    ///
    /// All three halves are needed. The pending focus-persist is dropped; the
    /// observer that arms it goes too, because a close tears the responder
    /// chain apart and every step of that posts `didUpdateNotification`, which
    /// would arm a fresh one straight after the cancel; and `isClosing` catches
    /// the writer neither of those covers — the splits' own debounced thickness
    /// persist, armed by the layout a close provokes and reaching
    /// `persistAllTabs()` through `onLayoutDidChange`.
    ///
    /// A thickness persist the *user* armed is a different thing from one the
    /// tear-down provokes, and only the second is noise. So the first is
    /// flushed before the flag goes up, while the tree is still the one they
    /// were looking at — otherwise letting go of a divider and closing the
    /// window inside 300 ms threw the drag away.
    ///
    /// It usually went unnoticed because `ProjectWindowManager` drops its last
    /// reference to the controller in the same turn, leaving the work items'
    /// `weak self` nil by the time they run. "Usually deallocated first" is not
    /// a life cycle, and anything that holds the controller a moment longer —
    /// a script, a test — got the write.
    ///
    /// Closing the window also discards every pane in it, which is the third
    /// whole-tree discard alongside `removeAllTabs()` and `didRequestCloseTab`
    /// — and the one that was missing. Neither of the other two runs on this
    /// path, no leaf defines a `deinit`, and `paneWillBeRemoved()` is what
    /// reaches `TerminalSessionContentViewController`'s `terminateAll()` and
    /// `FileBrowserViewController.stopWatching()`. Close a project window with
    /// three terminals open and, without this, three shells kept running with
    /// their file watchers still firing for the rest of the app's life.
    ///
    /// After `isClosing` is raised, so the tear-down cannot provoke a layout
    /// callback that writes the emptied tab set over the project's saved tabs.
    public override func windowWillClose(_ notification: Notification) {
        super.windowWillClose(notification)
        // Before `isClosing`, and before anything is torn down: the tree is
        // still the one the user was looking at, so a divider they let go of a
        // moment ago writes what they left on screen.
        //
        // Only where the live tab set is not a placeholder, though. A pending
        // thickness write is armed by *any* resize — the window's first layout
        // pass included — so a project window closed before its first
        // reconcile settled has one pending over a placeholder tab set that
        // was never saved. Flushing there would write the placeholder as if it
        // were the user's arrangement. A standalone window has no reconcile,
        // so its flush is always its own arrangement, saved or not.
        if !awaitsFirstReconcile {
            for split in splitControllersByTabID.values {
                split.flushPendingThicknessPersist()
            }
        }
        isClosing = true
        cancelPendingTabPersist()
        if let firstResponderObserver {
            NotificationCenter.default.removeObserver(firstResponderObserver)
            self.firstResponderObserver = nil
        }
        for split in splitControllersByTabID.values {
            tearDown(split: split)
        }
    }

    /// - Parameter unlessShelfHasFocus: Leave the keyboard where it is if the
    ///   shelf has it by the time the leaf would take it — for `showWindow`,
    ///   which a project swap follows by handing the shelf's focus over. A tab
    ///   chosen by the user always takes the keyboard to its pane.
    private func restoreFocusedLeafForActiveTab(unlessShelfHasFocus: Bool = false) {
        guard let activeTabID = tabbed.activeTabID,
              let activeSplit = splitControllersByTabID[activeTabID],
              // A tab whose panes have never had the keyboard has no record;
              // its first pane takes it, rather than leaving the focus on a
              // bare split view where no key does anything.
              let focusedNodeID = focusedLeafByTabID[activeTabID] ?? activeSplit.firstLeaf()?.nodeID
        else { return }
        // Defer one runloop tick so the tab's view hierarchy is fully
        // mounted before we try to make a leaf first responder.
        DispatchQueue.main.async { [weak self] in
            // A project swap hands this window the shelf's keyboard after
            // `showWindow` and before this tick. Taking it back for the pane
            // left the arrow keys beeping in a pane the user had not chosen,
            // instead of moving through the shelf they were using.
            if unlessShelfHasFocus, let shelf = self?.shelf, shelf.focus != .elsewhere { return }
            activeSplit.makeLeafFirstResponder(nodeID: focusedNodeID)
        }
    }

    // MARK: - Footer

    /// The display path for the window's current state: the project, the tab
    /// in front, the pane the user is working in, and what that pane says is
    /// selected. A window without tab bars has no tab the user can see, so its
    /// path skips the tab and its default "Tab 1" never reaches the footer.
    ///
    /// `internal`, and a computed property rather than a stored string, so a
    /// test can read it without a window on screen and so there is exactly one
    /// answer to "what should the footer say" (`dry`).
    var footerStatus: String {
        let pane = activePane
        return PaneDisplayPath.format([
            project.displayName,
            tabbed.showsTabBars ? activeTabTitle : nil,
            pane?.resolvedTitle,
            pane?.selectionDescription
        ])
    }

    func refreshFooterStatus() {
        content.status = footerStatus
    }

    /// One refresh for everything that follows *which pane* is active. The
    /// footer alone refreshes far more often than this — on every selection
    /// change inside one pane — which is why the two are separate calls and
    /// not one (`separation-of-concerns`).
    func refreshActivePaneChrome() {
        refreshFooterStatus()
        refreshSearchAvailability()
        refreshTitle()
    }

    // MARK: - Title

    /// The directory of the tab in front — a worktree tab's own checkout, else
    /// the project's.
    var activeWorkingDirectory: URL {
        guard let activeTabID = tabbed.activeTabID else { return project.directoryURL }
        return tabGroups.first { $0.members.values.contains(activeTabID) }?.workingDirectory
            ?? project.directoryURL
    }

    /// The title for the window's kind over the active directory's path
    /// (`title(kind:name:directory:branch:)`). The branch is read off the main
    /// thread (it runs git); until it arrives the title has no branch.
    private func refreshTitle() {
        let directory = activeWorkingDirectory
        // A window that is one file's shows that file, not its folder.
        let kind = project.repo.kind
        if kind.isDocument, let titleDocumentURL {
            titleBreadcrumb.fileURL = titleDocumentURL
        } else {
            titleBreadcrumb.fileURL = kind == .document ? URL(fileURLWithPath: project.repo.path) : directory
        }
        guard directory != titleDirectory else { return }
        titleDirectory = directory
        // A Document window is named for the file it is showing; until its
        // pane reports one, for its row (the file it was opened on, or
        // "Documents").
        guard !kind.isDocument else {
            setTitle(titleDocumentURL?.lastPathComponent ?? project.displayName)
            return
        }
        let name = project.displayName
        setTitle(Self.title(kind: kind, name: name, directory: directory, branch: branchNames[directory] ?? nil))
        // A File Browser window names no branch, so it never asks for one.
        guard kind != .fileBrowser else { return }
        // Read again even when known: the checkout may have switched branch.
        Task.detached(priority: .userInitiated) { [weak self] in
            let branch = GitProjectRoot.currentBranchName(at: directory.path)
            await MainActor.run {
                guard let self else { return }
                self.branchNames[directory] = .some(branch)
                guard self.titleDirectory == directory else { return }
                self.setTitle(Self.title(kind: kind, name: name, directory: directory, branch: branch))
            }
        }
    }

    /// Reads the active directory's branch again and retitles the window: the
    /// checkout's branch moved under it (a Git window's refs changed).
    public func refreshTitleBranch() {
        titleDirectory = nil
        refreshTitle()
    }

    private func setTitle(_ title: String) {
        guard windowTitle != title || window?.title != title else { return }
        windowTitle = title
        window?.title = title
    }

    /// Everything the window needs before it is put on screen, without
    /// waiting on git: the title names `knownBranch` — the last known branch
    /// of the active directory, from the project's cached state — and
    /// `refreshTitle()` corrects it once git answers. Then a layout pass at the
    /// frame it will show at, so it appears laid out.
    public func prepareForDisplay(knownBranch: (URL) -> String? = { _ in nil }) {
        if window == nil { loadWindow() }
        let directory = activeWorkingDirectory
        if branchNames[directory] == nil, let branch = knownBranch(directory) {
            branchNames[directory] = .some(branch)
        }
        titleDirectory = nil
        refreshTitle()
        window?.contentView?.layoutSubtreeIfNeeded()
    }

    /// What a window of `kind` is called: a project's `Code: adkitchen → main`,
    /// a Git window's `Git: adkitchen → main` (either with the name alone
    /// outside a repository or before the branch is known), a File Browser
    /// window's `Files: <directory>`, and a Document window's bare name
    /// (`refreshTitle` names it for its file before it gets here).
    nonisolated static func title(kind: GitRepo.Kind, name: String, directory: URL, branch: String?) -> String {
        let prefix: String
        switch kind {
        case .fileBrowser: return "Files: \(directory.lastPathComponent)"
        case .document, .documentTabs: return name
        case .project: prefix = "Code"
        case .gitWindow: prefix = "Git"
        }
        guard let branch, !branch.isEmpty else { return "\(prefix): \(name)" }
        return "\(prefix): \(name) \u{2192} \(branch)"
    }

    /// A file chosen in the title's breadcrumb opens in the active tab's
    /// document view when it has one, as choosing it in a file tree would;
    /// otherwise in the app the system assigns to it.
    private func openFromTitleBreadcrumb(_ url: URL) {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else { return }
        if let documents = activeSplit.flatMap({ Self.firstDocumentTabs(in: $0) }) {
            documents.openInSelectedPane(url)
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    private static func firstDocumentTabs(in controller: NSViewController) -> DocumentTabsViewController? {
        if let documents = controller as? DocumentTabsViewController { return documents }
        for child in controller.children {
            if let found = firstDocumentTabs(in: child) { return found }
        }
        return nil
    }

    /// The field means "search *this* pane": it is disabled over a pane that
    /// cannot be searched, carries that pane's placeholder, and is cleared when
    /// it changes hands. Clearing is guarded on the pane actually changing,
    /// because the active-pane notification also fires for reasons that are not
    /// a change of pane, and throwing away a half-typed query then would be a
    /// bug the user could not explain.
    private func refreshSearchAvailability() {
        guard let field = searchField else { return }
        applySearchAvailability(to: field)
    }

    /// Hands a query to the pane the field is *advertising* — the one whose
    /// placeholder is showing and whose enablement was computed — not whatever
    /// is active this instant. If the two ever disagree the keystroke belongs
    /// to neither, and silently sending it to the newcomer is the bug the
    /// clear-on-change rule exists to prevent.
    ///
    /// One method for both callers, so a script setting `search query` reaches
    /// exactly the pane a keystroke would (`dry`).
    private func routeSearch(_ query: String) {
        guard let nodeID = searchTargetNodeID,
              let pane = activeSplit?.allLeaves().first(where: { $0.nodeID == nodeID })
        else { return }
        pane.search(for: query)
    }

    /// Takes the field as a parameter rather than reading `searchField`, so the
    /// creation hook never reaches back through `toolbarDelegate` for the field
    /// it was just handed. The hook cannot in fact run before the lazy var is
    /// assigned — AppKit only asks for items through a `Delegate` that already
    /// exists — but a parameter settles the question instead of leaving a
    /// shared surface depending on the answer.
    private func applySearchAvailability(to field: NSSearchField) {
        let pane = activePane
        let enabled = pane?.isSearchable ?? false
        if field.isEnabled != enabled {
            field.isEnabled = enabled
            // The loop AppKit recalculates leaves out a field that was disabled
            // when it was built, and enabling it changes no view, so nothing
            // recalculates it: Tab never reached the field over a searchable pane.
            field.window?.recalculateKeyViewLoop()
        }
        field.placeholderString = pane?.searchPlaceholder ?? "Search"
        guard pane?.nodeID != searchTargetNodeID else { return }
        searchTargetNodeID = pane?.nodeID
        field.stringValue = ""
    }

    private var activeSplit: ComposableTabsViewController? {
        guard let activeTabID = tabbed.activeTabID else { return nil }
        return splitControllersByTabID[activeTabID]
    }

    private var activeTabTitle: String? {
        guard let activeTabID = tabbed.activeTabID else { return nil }
        return Edge.allCases
            .flatMap { tabbed.tabs(on: $0) }
            .first { $0.id == activeTabID }?
            .title
    }

    /// The pane the footer is about, in order of how directly the user said
    /// so: the one `ComposableTabsActivePane` is tracking, then the one
    /// holding the first responder, then the tab's first pane. The last is not
    /// a guess — a tab nobody has clicked in yet still has a pane on screen,
    /// and naming it is more use than naming nothing.
    private var activePane: ComposableTabsPaneViewController? {
        guard let split = activeSplit else { return nil }
        let tracked = ComposableTabsActivePane.shared.activeNodeID(in: window)
        if let nodeID = tracked ?? split.focusedLeafNodeID,
           let leaf = split.allLeaves().first(where: { $0.nodeID == nodeID }) {
            return leaf
        }
        return split.firstLeaf()
    }

    /// Every leaf reports its own selection *and* title changes to the footer.
    /// The window renders both segments, so it owns both subscriptions rather
    /// than waiting for a value somebody else happens to push
    /// (`separation-of-concerns`). Re-run whenever the tree changes, because a
    /// split makes leaves that have never been wired and the ones it replaced
    /// are gone.
    private func wirePaneObservers(on split: ComposableTabsViewController) {
        for leaf in split.allLeaves() {
            leaf.onSelectionChange = { [weak self] in self?.refreshFooterStatus() }
            leaf.onTitleChange = { [weak self] in self?.refreshFooterStatus() }
        }
    }

    // MARK: - Tab installation

    private func installInitialTabs() {
        // Whether the tabs about to be built were read back or made fresh: a
        // fresh set is written down below, or its node ids — and with them
        // every pane's accessibility identifiers (`paneChromeID`) — would be
        // new on every launch of a window nothing else persists (ADGit's
        // standalone Git window; applescript-read-write 1.9).
        let wasStored = project.storedTabs() != nil
        let initial = project.initialTabs()
        // The project's own Tab Bars choice, or the app-wide tab positions
        // when it never made one. Enable edges before adding tabs so members
        // land on live bars.
        hasExplicitEdgeChoice = initial.enabledEdges != nil
        let enabledEdges = initial.enabledEdges ?? ProjectWorkspace.globalEnabledEdges
        for edge in Edge.allCases {
            tabbed.setEdgeEnabled(edge, enabledEdges.contains(edge))
        }
        // Rebuild groups in stored order: group order is first-seen record
        // order, per-edge member order is record order.
        var groupIndexByID: [UUID: Int] = [:]
        for record in initial.tabs {
            let directory = record.workingDirectory ?? project.directoryURL
            let split = ComposableTabsViewController.make(
                from: record.root,
                project: project,
                workingDirectory: directory,
                isRoot: true
            )
            applyPaneChrome(to: split)
            wireLayoutCallback(on: split, tabID: record.id)
            splitControllersByTabID[record.id] = split
            if let focusedNodeID = record.focusedNodeID {
                focusedLeafByTabID[record.id] = focusedNodeID
            }
            let tab = MultiTabbedViewController.Tab(
                id: record.id,
                groupID: record.groupID,
                item: tabItem(for: record, on: record.edge),
                viewController: split)
            tabbed.addTab(tab, on: record.edge)
            if let index = groupIndexByID[record.groupID] {
                tabGroups[index].members[record.edge] = record.id
            } else {
                groupIndexByID[record.groupID] = tabGroups.count
                tabGroups.append(TabGroup(
                    id: record.groupID,
                    title: record.title,
                    members: [record.edge: record.id],
                    workingDirectory: directory
                ))
            }
        }
        // A project saved while an edge was disabled may lack members on a
        // now-enabled edge — restore the global-count invariant.
        var toppedUp = false
        for edge in Edge.allCases where tabbed.isEdgeEnabled(edge) {
            toppedUp = topUpTabs(on: edge) || toppedUp
        }
        if let record = initial.tabs.first(where: { $0.id == initial.activeTabID }) {
            tabbed.selectTab(id: record.id, on: record.edge)
        } else if let fallback = Edge.allCases
            .filter({ tabbed.isEdgeEnabled($0) })
            .compactMap({ edge -> (id: UUID, edge: Edge)? in
                tabbed.tabs(on: edge).first.map { (id: $0.id, edge: edge) }
            })
            .first {
            // The stored active tab is gone, or there never was one. Selecting
            // the id anyway — on `.top`, an edge that may not even be enabled —
            // leaves the window with nothing selected and no visible pane.
            tabbed.selectTab(id: fallback.id, on: fallback.edge)
        }

        // Save what the top-up made. Without this the same members are built
        // from scratch on every launch — new ids, a default layout, and a fresh
        // set of panes each time — because nothing ever wrote them down
        // (`idempotency`).
        //
        // *After* the restore above, never before it. `persistAllTabs()` writes
        // whichever tab is active at the moment it runs, and until the restore
        // has run that is whatever the first `insertTab` happened to auto-select
        // — so a top-up that wrote first would overwrite the remembered
        // selection with the first tab of the first enabled edge, and the
        // restore that followed would put the right tab on screen without ever
        // writing it down. The window looked correct and the *next* launch
        // opened on the wrong tab.
        //
        // A fresh set is saved for the same reason as a top-up: a window opened
        // for the first time that nothing else writes down would be rebuilt in
        // new ids next launch.
        //
        // Held, though, while a project's first reconcile is still to come:
        // until it settles the live set is the placeholder, and writing it
        // here stored the placeholder before the reconcile could write the
        // checkouts' tabs (`awaitsFirstReconcile`). Held like a focus write,
        // it is dropped when the reconcile writes and written when it settles
        // having written nothing.
        if toppedUp || !wasStored {
            if awaitsFirstReconcile {
                hasHeldFocusPersist = true
            } else {
                persistAllTabs()
            }
        }
    }

    /// Tears down every tab and re-installs from the workspace's stored tabs.
    ///
    /// The project controller calls this when — and only when — a reconcile
    /// actually wrote different tabs. It is not a cheap refresh: every pane in
    /// the window is discarded and rebuilt, which for the app's default
    /// blueprint means killing a shell per tab and spawning a new one, so
    /// calling it on a reconcile that changed nothing is pure loss.
    public func reloadTabs() {
        removeAllTabs()
        tabGroups.removeAll()
        splitControllersByTabID.removeAll()
        focusedLeafByTabID.removeAll()
        installInitialTabs()
        refreshActivePaneChrome()
    }

    /// Re-asks the data source what each tab's bar item should be, and swaps
    /// in the answer. The panes are untouched.
    ///
    /// This is the cheap counterpart to `reloadTabs()`, and it exists because
    /// the two things a tab is made of become available at different times.
    /// A window installs its tabs from storage the moment it opens; the data
    /// source's answer for a tab depends on a checkout scan that runs git and
    /// therefore has not finished yet, so every item falls back to
    /// `.title(record.title)`. When the scan then agrees with what was stored
    /// — the common case on a reopen — nothing was written, `reloadTabs()` is
    /// rightly not called, and the placeholder titles would otherwise stand
    /// for the life of the window. Rebuilding the panes to correct a tab
    /// button would be an absurd price; this only rebuilds the buttons.
    public func refreshTabItems() {
        for (edge, record) in currentTabRecords() {
            tabbed.setTabItem(id: record.id, item: tabItem(for: record, on: edge))
        }
    }

    /// The removal half of `reloadTabs()`, extracted so `isReloadingTabs`
    /// is raised and lowered by one `defer` around the loop alone. The flag
    /// must be down again before `installInitialTabs()` runs, or the top-up
    /// persist inside it would be suppressed too.
    private func removeAllTabs() {
        isReloadingTabs = true
        defer { isReloadingTabs = false }
        for split in splitControllersByTabID.values {
            tearDown(split: split)
        }
        for edge in Edge.allCases {
            for tab in tabbed.tabs(on: edge) {
                tabbed.removeTab(id: tab.id)
            }
        }
    }

    /// The three paths here that discard a tree whole — `removeAllTabs()`,
    /// `didRequestCloseTab` and `windowWillClose(_:)` — go through the tree's
    /// own `tearDownPanes()`, which is where the reason lives. Kept as a name
    /// of its own because those three read better for it.
    private func tearDown(split: ComposableTabsViewController) {
        split.tearDownPanes()
    }

    private func wireLayoutCallback(on split: ComposableTabsViewController, tabID: UUID) {
        // The divider half of `awaitsFirstReconcile`: the split keeps its
        // pending write while this is up, for `reconcileDidSettle()` to flush.
        split.isThicknessPersistHeld = { [weak self] in self?.awaitsFirstReconcile ?? false }
        split.onLayoutDidChange = { [weak self, weak split] node in
            guard let self else { return }
            // A split or a close makes leaves this window has never seen.
            if let split { self.wirePaneObservers(on: split) }
            // A removed pane must not leave a focus record behind, or
            // `installInitialTabs()` restores focus to a node that no
            // longer exists on the next launch.
            var focusWasCleared = false
            if let focused = self.focusedLeafByTabID[tabID],
               !node.leafIDs.contains(focused) {
                self.focusedLeafByTabID[tabID] = nil
                focusWasCleared = true
            }
            self.mirrorArrangement(node, from: tabID)
            self.persistAllTabs()
            // Losing the focus record is a change of *pane*: `activePane` falls
            // through to the split's first leaf, so the field's target moved
            // without the tab moving and the whole chrome has to recompute.
            // Every other reason this callback fires — a divider drag above
            // all, which arrives on every frame — moved no pane, and must not
            // pay for a search refresh.
            if focusWasCleared {
                self.refreshActivePaneChrome()
            } else {
                self.refreshFooterStatus()
            }
        }
        wirePaneObservers(on: split)
    }

    /// Puts `arrangement` on every tab in the project but the one it came from.
    ///
    /// The panes are a project's, not a tab's: a tab is a *place* — a checkout,
    /// an edge — and the user arranges the project's panes once, in whichever
    /// tab happens to be in front. So the tab the user just rearranged is the
    /// arrangement now, and the rest follow.
    ///
    /// What travels is the shape and the sizes; the ids stay where they are
    /// (`reshaped(toMatch:)` says why). A tab already in that shape takes the
    /// sizes where it stands — the overwhelmingly common case, since the mirror
    /// runs on every tab for every frame of a divider drag, and a rebuild per
    /// frame would throw away every pane in every other tab.
    private func mirrorArrangement(_ arrangement: LayoutNode, from tabID: UUID) {
        guard !isMirroringArrangement, !isReloadingTabs, !isClosing else { return }
        isMirroringArrangement = true
        defer { isMirroringArrangement = false }
        reshapeTabs(toMatch: arrangement, except: tabID)
    }

    /// Puts `arrangement`'s shape and sizes on every tab but `excluded`.
    private func reshapeTabs(toMatch arrangement: LayoutNode, except excluded: UUID?) {
        for (otherTabID, other) in splitControllersByTabID where otherTabID != excluded {
            let current = other.snapshotNode()
            let wanted = current.reshaped(toMatch: arrangement)
            if current.hasSameStructure(as: wanted) {
                other.applySizes(from: wanted)
            } else {
                other.rebuild(from: wanted)
            }
        }
    }

    /// This window's tab configuration, for another project window to adopt.
    public var tabConfiguration: ProjectTabConfiguration {
        ProjectTabConfiguration(
            arrangement: tabbed.activeTabID.flatMap { splitControllersByTabID[$0]?.snapshotNode() })
    }

    /// Takes on `configuration` and writes the result once.
    public func adopt(_ configuration: ProjectTabConfiguration) {
        guard !isReloadingTabs, !isClosing else { return }
        isAdoptingConfiguration = true
        if let arrangement = configuration.arrangement {
            isMirroringArrangement = true
            reshapeTabs(toMatch: project.layout.spec.reconcile(arrangement), except: nil)
            isMirroringArrangement = false
        }
        isAdoptingConfiguration = false
        persistAllTabs()
    }

    /// Snapshots every tab's split tree (on every edge, enabled or not)
    /// and writes the full set back to the project. Called whenever the
    /// user touches the layout (split, close, tab add/remove/reorder/
    /// select, edge toggle).
    ///
    /// A no-op while `reloadTabs()` is tearing tabs down: `removeTab`'s
    /// `didSelectTab` callback fires for whatever it activates next, and
    /// mid-loop that callback would write the shrinking tab set — pruning
    /// tabs `installInitialTabs()` is about to read straight back out of
    /// storage. A no-op once the window is closing, for the reasons on
    /// `isClosing`. A no-op while the arrangement is being mirrored: every tab
    /// the mirror dresses calls back, and a write per tab would put a
    /// half-mirrored project in the database. The mirror's caller writes once,
    /// for all of them, when the mirror is done.
    private func persistAllTabs(clearingEdgeChoice: Bool = false) {
        guard !isReloadingTabs, !isClosing, !isMirroringArrangement, !isAdoptingConfiguration else { return }
        let edges: [Edge]?
        if clearingEdgeChoice {
            // An empty list is stored as "no choice".
            edges = []
        } else {
            // Edges are written only once the user has chosen them; until
            // then `nil` writes none, and the project keeps following.
            edges = hasExplicitEdgeChoice ? Edge.allCases.filter { tabbed.isEdgeEnabled($0) } : nil
        }
        project.persistTabs(
            currentTabRecords().map(\.record),
            activeTabID: tabbed.activeTabID,
            enabledEdges: edges
        )
    }

    /// What this window's tabs are, right now, as the records storage holds —
    /// paired with the edge each one is drawn on, which the record itself also
    /// carries but which a caller asking per-edge questions would otherwise
    /// have to dig back out.
    ///
    /// Shared by the two callers that need a record for a live tab: the
    /// persist above, and `refreshTabItems()`, which hands each one back to
    /// the data source (`dry` — one answer to "what is this tab").
    private func currentTabRecords() -> [(edge: Edge, record: TabRecord)] {
        var records: [(edge: Edge, record: TabRecord)] = []
        for edge in Edge.allCases {
            for tab in tabbed.tabs(on: edge) {
                guard let split = splitControllersByTabID[tab.id] else { continue }
                let group = tabGroups.first(where: { $0.members[edge] == tab.id })
                records.append((edge: edge, record: TabRecord(
                    id: tab.id,
                    groupID: group?.id,
                    edge: edge,
                    // The group's own title, not `tab.title`. A hosted item's
                    // title is whatever its view controller reports — nil
                    // becomes `""`, and a source that derives its title from
                    // the record accretes (`main` → `hosted-main` →
                    // `hosted-hosted-main`) across reload/persist cycles.
                    // Either way the stored title would be overwritten
                    // permanently, and the next launch installs tabs before a
                    // data source exists, so the fallback would render it.
                    title: group?.title ?? tab.title,
                    root: split.snapshotNode(),
                    focusedNodeID: focusedLeafByTabID[tab.id],
                    workingDirectory: storedWorkingDirectory(split.workingDirectory)
                )))
            }
        }
        return records
    }

    // MARK: - Help drawer

    /// What the `?` shows. Static because it is the same for every project: a
    /// description of the window, not of the repository in it.
    public static let helpContent = HelpContent(topics: [
        HelpContent.Topic(
            title: "Panes",
            body: """
                Each pane has its own title bar. The controls on the left close, \
                minimize and zoom it; the gear on the right holds options for \
                that pane, including how much space it leaves around its \
                contents.
                """),
        HelpContent.Topic(
            title: "Minimizing",
            body: """
                Minimizing a pane sends it to one edge of the split it lives in, \
                and the pane beside it takes the space. Left and right leave a \
                narrow strip of icons; top and bottom leave the title bar. Click \
                the strip to bring the pane back.
                """),
        HelpContent.Topic(
            title: "Zoom",
            body: """
                A zoomed pane fills its whole tab. The other panes are still \
                there — zoom it again to put them back.
                """),
        HelpContent.Topic(
            title: "Search",
            body: """
                The search field searches the pane you are in. It is disabled \
                over a pane that has nothing to search, and it clears when you \
                move to another pane.
                """),
        HelpContent.Topic(
            title: "The status bar",
            body: """
                The bar along the bottom names where you are: the project, the \
                tab, the pane, and what is selected inside it.
                """)
    ])

    /// Shows or hides the help drawer. `@objc` so the toolbar's `?` can name
    /// it; no `sender` parameter, because AppKit is happy to send an action to
    /// a zero-argument selector and the drawer does not care who asked.
    ///
    /// Warning-free — and so nameable from a `#selector` — because it goes
    /// through `HelpPresenting` rather than through `WindowDrawer`.
    @objc public func toggleHelp() {
        helpPresenter?.toggleHelp()
    }

    /// Whether the help drawer is disclosed. `false` before the window has
    /// loaded, when there is no drawer to disclose.
    public var isHelpVisible: Bool { helpPresenter?.isHelpVisible ?? false }

    /// The drawer itself, for the tests and the UI suite; `nil` until the
    /// window has loaded, because a drawer needs a real window to hang off.
    ///
    /// Deprecated because `WindowDrawer` is, and naming one is only
    /// warning-free from inside a declaration carrying the same quarantine.
    /// This and `projectHelpDrawer` are the only places the window names it:
    /// everything the window actually *does* with help goes through
    /// `HelpPresenting` above, which is what keeps the annotation off
    /// `toggleHelp()` and its `#selector`.
    @available(macOS, deprecated: 10.13)
    public var helpDrawer: WindowDrawer? {
        projectHelpDrawer?.drawer
    }

    /// Filled while open, outlined while closed — the same glyph behaviour the
    /// settings window's help button has, from the same helper. Driven from
    /// `onVisibilityChange` and from `showWindow(_:)` rather than only from the
    /// click, because the drawer also re-asserts itself when the window becomes
    /// key, and because a custom-view toolbar item does not exist until AppKit
    /// has asked the delegate for it.
    private func refreshHelpButtonAppearance() {
        guard let button = toolbarDelegate.button(for: .projectHelp) else { return }
        // The delegate builds a *new* `NSButton` every time AppKit asks it for
        // the item, so "there is already an observer" is not the same question
        // as "there is an observer on the button that is on screen". Asking the
        // second question is what `NotesWindowToolbar` does at its own help
        // glyph; asking only the first leaves the observer tinting a button
        // nobody can see.
        guard helpButton !== button else {
            applyHelpButtonAppearance(to: button)
            return
        }
        helpButton = button
        // `host: button` rather than `self`, for the reason `NotesWindowToolbar`
        // gives too: the tint comes from the *button's* resolved `ThemeScope`,
        // and a window controller is not in the view hierarchy that resolves
        // one. The observer applies immediately on creation, so this replaces
        // the seeding call rather than preceding it — and it must not call back
        // into this method, which would make a second observer before the first
        // is stored. The button is re-resolved inside the closure rather than
        // captured, so the last one built is always the one painted.
        helpThemeObserver = ThemePaletteObserver(host: button) { [weak self] _ in
            guard let self, let helpButton = self.helpButton else { return }
            self.applyHelpButtonAppearance(to: helpButton)
        }
    }

    private func applyHelpButtonAppearance(to button: NSButton) {
        WindowToolbarBuilder.applyDisclosureAppearance(
            to: button,
            disclosed: isHelpVisible,
            outlineSymbol: "questionmark.circle",
            filledSymbol: "questionmark.circle.fill",
            showTooltip: "Show Help",
            hideTooltip: "Hide Help")
    }

}

// MARK: - MultiTabbedViewControllerDelegate

extension ComposableTabsWindowController: MultiTabbedViewControllerDelegate {

    public func multiTabbedViewControllerNeedsNewTab(_ controller: MultiTabbedViewController) {
        addTabGroup()
    }

    public func multiTabbedViewController(
        _ controller: MultiTabbedViewController,
        didSelectTab id: UUID,
        on edge: Edge
    ) {
        guard !isReloadingTabs else { return }
        tabWasActivated()
    }

    /// What "this tab is the one now" costs, wherever the choice came from —
    /// a click on a tab card or a script writing `selected tab`. Both mean the
    /// same thing to the window, so neither gets its own half of it (`dry`).
    private func tabWasActivated() {
        restoreFocusedLeafForActiveTab()
        persistAllTabs()
        refreshActivePaneChrome()
    }

    /// Deliberately one line. This fires during `installInitialTabs()` and
    /// mid-`addTabGroup()`, where a `persistAllTabs()` would write a half-built
    /// tab set. A pure recompute is safe there. The heavier duties stay on
    /// `didSelectTab` because they answer a different question — the user
    /// picked this tab — and not "which pane is in front now", which is all
    /// this callback claims to report.
    public func multiTabbedViewController(
        _ controller: MultiTabbedViewController,
        activeTabDidChange id: UUID?,
        on edge: Edge?
    ) {
        refreshActivePaneChrome()
    }

    public func multiTabbedViewController(
        _ controller: MultiTabbedViewController,
        didRequestCloseTab id: UUID,
        on edge: Edge
    ) {
        closeTabGroup(containing: id)
    }

    /// Closing any member closes its whole group, from the tab bar's close
    /// button and File ▸ Close Tab alike. Refuses the last group (mirrors
    /// Safari/Terminal keeping one tab), and records what it closed for
    /// Reopen Tab.
    func closeTabGroup(containing id: UUID) {
        let controller = tabbed
        guard let groupIndex = tabGroups.firstIndex(where: { $0.members.values.contains(id) }) else { return }
        guard tabGroups.count > 1 else { return }
        let group = tabGroups.remove(at: groupIndex)
        Self.lastClosedTabByProject[project.id] = ClosedTab(
            title: group.title, workingDirectory: group.workingDirectory)
        // Remove the clicked member first: if it is active, the controller
        // activates its neighbor on the same edge before the rest of the
        // group disappears.
        let ordered = [id] + group.members.values.filter { $0 != id }
        for memberID in ordered {
            if let split = splitControllersByTabID[memberID] {
                tearDown(split: split)
            }
            controller.removeTab(id: memberID)
            splitControllersByTabID.removeValue(forKey: memberID)
            focusedLeafByTabID.removeValue(forKey: memberID)
        }
        persistAllTabs()
        // The neighbour's `activeTabDidChange` already fired — but *inside* the
        // loop above, before `splitControllersByTabID` was pruned, so it
        // recomputed against panes that were still on the books. This tail is
        // the only refresh that sees settled state, including in the case where
        // the last member leaves an edge with no fallback and the callback
        // arrived carrying `nil`.
        refreshActivePaneChrome()
    }

    public func multiTabbedViewController(
        _ controller: MultiTabbedViewController,
        didReorderTab id: UUID,
        to index: Int,
        on edge: Edge
    ) {
        persistAllTabs()
    }
}

// MARK: - NSSearchFieldDelegate

extension ComposableTabsWindowController: NSSearchFieldDelegate {

    /// Live search: every keystroke goes to the pane. A pane that cannot be
    /// searched cannot receive one either — the field is disabled — so there is
    /// no capability check here beyond the one `PaneViewController.search(for:)`
    /// already makes.
    public func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSSearchField, field === searchField else { return }
        routeSearch(field.stringValue)
    }
}

// MARK: - The help drawer

/// The project window's help drawer, and the per-repository preference that
/// remembers whether it was open, on which tab, and how wide.
///
/// The sibling of `ComposableSettings.HelpDrawerController`: same drawer, same
/// single Help tab, different place to remember it. `WindowDrawer` remembers
/// nothing on purpose — "Settings remembers its drawer in `UserSettings`; the
/// project window remembers its own per repository. A preference belongs to
/// whoever the preference is about." There is one settings window but one
/// project window *per project*, and they disagree, so this one writes to the
/// project's own settings bag rather than to `UserSettings`.
///
/// **Why this is a type of its own** rather than a conformance on
/// `ComposableTabsWindowController`: `HelpPresenting` is what keeps `NSDrawer`'s
/// deprecation off the chrome that asks for help. Its requirements carry no
/// annotation, so a window holding `any HelpPresenting` can name a toolbar
/// action in a `#selector`, restyle a glyph and read `isHelpVisible` without a
/// single warning, while everything that actually touches `WindowDrawer` stays
/// behind the quarantine below. Folded into the window controller instead, the
/// quarantine lands on `toggleHelp()` — and this project treats warnings as
/// errors, so a `#selector` naming it stops the build.
///
/// In this file rather than its own, because a new file in a shared tier is a
/// decision the placement guard makes the human take, and this presenter is one
/// window's — nothing else refers to it.
@available(macOS, deprecated: 10.13, message: "Wraps NSDrawer, deprecated since macOS 10.13")
@MainActor
final class ProjectHelpDrawerController: NSObject, HelpPresenting {

    private static let helpTabID = "help"

    private let project: ProjectWorkspace
    private let helpView = HelpContentView()

    /// The drawer itself, for the identifiers on it and the width read back off
    /// it. The window reaches everything else through `HelpPresenting`.
    let drawer: WindowDrawer

    var onVisibilityChange: (() -> Void)?

    /// Unused: a drawer comes out of the window's edge, not out of a button.
    /// `HelpPresenting` still requires it, because the popover presenter does
    /// need somewhere to hang its help from.
    var helpAnchorView: NSView?

    /// What the reader last asked for, in memory — not `drawer.isOpen`, and not
    /// a `SELECT`. The drawer is open because the reader asked for it to be
    /// open, and for no other reason: AppKit silently drops an `open()` on a
    /// window that is not on screen yet, which is exactly the moment a restored
    /// window asks, so the drawer's own answer is unreliable and
    /// `reapplyVisibility` is what makes it catch up.
    ///
    /// Held here rather than re-read from the database, for the reason
    /// `ComposableSettings.HelpDrawerController` holds its own preference in a
    /// `UserSettingObserver`: `setSetting` swallows its errors, so a click that
    /// asked the database what it had just written would be a silent no-op
    /// whenever the write failed — and `reapplyVisibility` fires on every
    /// `didBecomeKey` *and* every `didBecomeMain`, which made two main-thread
    /// queries out of every window focus.
    private var isOpen: Bool

    /// What was last written to `drawer.tab` and `drawer.width`, so an
    /// announcement that changed neither writes neither.
    ///
    /// The drawer re-asserts itself on `didBecomeKey` *and* `didBecomeMain`, and
    /// every re-assert announces a visibility change — so one window focus was
    /// four upserts on the main thread for values nobody touched. In-memory
    /// state is the truth here for the same reason it is for `isOpen`: asking
    /// the database what it last stored is a query per announcement, and
    /// `setSetting` swallows its errors anyway.
    ///
    /// `nil` means "nothing written yet", so the first write always happens.
    private var writtenTab: String?
    private var writtenWidth: String?

    /// Whether help has been disclosed at all in this window's lifetime, which
    /// is the gate on writing `drawer.tab` and `drawer.width`. `setSetting`'s
    /// contract is that "never set" and "set back to the default" are one
    /// state; a reader who never touched help has never set anything, and a
    /// default row written on every window close is the opposite of that.
    ///
    /// It cannot be `isOpen`: the moment the width most needs writing is the
    /// moment the drawer *closes*, when `isOpen` has just become false.
    private var hasDisclosedHelp = false

    /// True from the moment the window says it is closing.
    ///
    /// AppKit shuts a drawer along with the window it hangs off, and reports
    /// that through the same `drawerDidClose(_:)` a drag on the outer edge
    /// produces — so without this, closing a window with help open reads as the
    /// reader putting help away, and erases the preference this whole feature
    /// exists to keep. Once it is set, what the reader left behind is what gets
    /// remembered; nothing announced afterwards changes it.
    ///
    /// Never cleared, and it does not need to be: `ProjectWindowManager.swift:171`
    /// drops this controller inside its own `willClose` observer, so reopening a
    /// project builds a fresh presenter — unlike
    /// `ComposableSettings.HelpDrawerController`, whose one instance outlives
    /// every close of the settings window and which therefore clears its own
    /// flag when the window comes back.
    private var isTearingDown = false

    /// True only while `applyVisibility()` is moving the drawer itself.
    ///
    /// The drawer announces every move, including the ones we asked for — and
    /// including an `open()` AppKit dropped because the window was not on
    /// screen yet, which looks from the outside exactly like the reader
    /// dragging the drawer shut. This is what tells those two apart.
    private var isApplyingVisibility = false

    var isHelpVisible: Bool { self.isOpen }

    init(parentWindow: NSWindow, project: ProjectWorkspace) {
        self.project = project
        self.isOpen = project.setting(ProjectWindowSetting.drawerOpen) == "1"
        let helpView = self.helpView
        self.drawer = WindowDrawer(
            parentWindow: parentWindow,
            accessibilityPrefix: "project.drawer",
            tabs: [
                DrawerTab(
                    id: Self.helpTabID,
                    title: "Help",
                    symbolName: "questionmark.circle",
                    makeView: { helpView })
            ],
            contentWidth: Self.rememberedWidth(of: project))
        super.init()

        // What the drawer re-asserts when the window finally appears, so a
        // remembered-open drawer opens on launch rather than on the second try.
        self.drawer.reapplyVisibility = { [weak self] in
            self?.applyVisibility()
        }
        // The drawer announces opening and closing, never resizing — so those
        // are the moments a dragged width is read back, and the first of the
        // two the brief names: putting help away ends the session with it just
        // as surely as closing the window does, and quitting from the menu bar
        // never closes the window at all.
        self.drawer.onVisibilityChange = { [weak self] in
            self?.drawerVisibilityDidChange()
        }
        // The second moment. Registered by selector rather than by block so the
        // observation is zeroing-weak and needs no `deinit` to undo — the same
        // reason `WindowDrawer` watches its parent window that way.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(self.parentWindowWillClose),
            name: NSWindow.willCloseNotification,
            object: parentWindow)
        // The third, and the one the other two miss: this is an `LSUIElement`
        // app, so quitting from the menu bar ends the session without ever
        // closing the window. A reader who dragged the drawer wider and then
        // touched nothing else would otherwise lose the width at quit. Same
        // registration style, and `object: nil` because the notification comes
        // from the application, not from this window.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(self.applicationWillTerminate),
            name: NSApplication.willTerminateNotification,
            object: nil)

        self.applyVisibility()
    }

    // MARK: - HelpPresenting

    func setHelp(_ content: HelpContent?) {
        self.helpView.setHelp(content)
    }

    /// The drawer's own answer, not the remembered preference: the preference
    /// is what the drawer was *asked* for, and an id naming no tab is ignored
    /// by the drawer, so the two can legitimately differ.
    var helpTabID: String? { self.drawer.selectedTabID }

    func toggleHelp() {
        self.isOpen.toggle()
        self.writeOpenState()
        self.applyVisibility()
    }

    /// `nil` deletes the row, so "never opened it" and "closed it again" are one
    /// state rather than two that have to be kept agreeing. The write is the
    /// consequence of the decision, never the decision itself — see `isOpen`.
    private func writeOpenState() {
        self.project.setSetting(ProjectWindowSetting.drawerOpen, to: self.isOpen ? "1" : nil)
    }

    // MARK: - What the project remembers

    private func applyVisibility() {
        self.isApplyingVisibility = true
        defer { self.isApplyingVisibility = false }

        if self.isOpen {
            self.hasDisclosedHelp = true
            // The remembered tab, so a second tab later needs no change here.
            // An id naming no tab is ignored by the drawer, which is the right
            // answer for a preference written by some other build.
            self.drawer.open(
                selecting: self.project.setting(ProjectWindowSetting.drawerTab) ?? Self.helpTabID)
        } else {
            self.drawer.close()
        }
        self.onVisibilityChange?()
    }

    /// The drawer moved. Either we moved it — in which case there is nothing to
    /// reconcile, only a width and a tab worth writing down — or the reader
    /// dragged it shut by its outer edge, which never goes near the `?` and
    /// would otherwise leave the preference saying "open" and the next
    /// `didBecomeKey` sliding it back out.
    ///
    /// Idempotent on purpose: one move can be announced twice, once from
    /// `WindowDrawer.close()` and once from `NSDrawer`'s delegate.
    private func drawerVisibilityDidChange() {
        if self.closeIsTheReaders, self.isOpen {
            self.isOpen = false
            self.writeOpenState()
            self.onVisibilityChange?()
        }
        self.persistTabAndWidth()
    }

    /// Whether the close just announced is one the reader could have made.
    ///
    /// Two of the three answers are ours: a move `applyVisibility()` is making,
    /// and a window on its way out. The third — is the drawer even shut, and is
    /// its window in a state where AppKit rather than a hand could have shut it
    /// — belongs to the drawer, and `WindowDrawer` answers it for every owner
    /// rather than each one re-deriving it.
    private var closeIsTheReaders: Bool {
        !self.isApplyingVisibility
            && !self.isTearingDown
            && self.drawer.closeIsAttributableToTheReader
    }

    /// The remembered width, or the default. A value that is not a number is
    /// treated as no value: nonsense in the database is not a reason to hand
    /// the user a drawer they cannot drag back.
    ///
    /// `static` because the drawer is built with it, before there is a `self`
    /// to ask.
    private static func rememberedWidth(of project: ProjectWorkspace) -> CGFloat {
        guard let raw = project.setting(ProjectWindowSetting.drawerWidth),
              let width = Double(raw) else { return WindowDrawer.defaultContentWidth }
        return CGFloat(width)
    }

    /// The last chance to write down a width and a tab, for the session that
    /// ends with the drawer still out.
    @objc private func parentWindowWillClose() {
        // First, and before the persist: AppKit closes the drawer *after* this
        // notification, and that close must not be read as the reader putting
        // help away.
        self.isTearingDown = true
        self.persistTabAndWidth()
    }

    /// The third moment, and the only one that arrives while the window is
    /// still open. Deliberately does **not** set `isTearingDown`: that flag is
    /// there to stop an AppKit-driven close being read as the reader putting
    /// help away, and terminating closes nothing — the drawer is still out, and
    /// its width is exactly what we came to write down.
    @objc private func applicationWillTerminate() {
        self.persistTabAndWidth()
    }

    /// The three moments a dragged width and a chosen tab are written down:
    /// the drawer's visibility changing, the window closing, and the
    /// application terminating. Together they cover every way a session can
    /// end — the last because an `LSUIElement` app quits without closing its
    /// windows.
    ///
    /// Silent until help has actually been disclosed once: a project whose
    /// reader never clicked `?` has no opinion about how wide the drawer should
    /// be, and a default row written on its behalf is a preference nobody set.
    private func persistTabAndWidth() {
        guard self.hasDisclosedHelp else { return }
        let tab = self.drawer.selectedTabID
        let width = String(Double(self.drawer.contentWidth))
        guard tab != self.writtenTab || width != self.writtenWidth else { return }
        self.writtenTab = tab
        self.writtenWidth = width
        self.project.setSetting(ProjectWindowSetting.drawerTab, to: tab)
        self.project.setSetting(ProjectWindowSetting.drawerWidth, to: width)
    }
}
