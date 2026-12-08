import AppKit

/// A project window, as Cocoa Scripting sees it.
///
/// Holds the controller weakly: a script can keep a reference to a window it
/// then closes, and a wrapper is not a reason to keep a window's whole object
/// graph — and its database handle — alive.
@MainActor
@objc(ScriptableProjectWindow)
public final class ScriptableProjectWindow: NSObject {

    public weak var controller: ComposableTabsWindowController?

    /// A window `make` asked for that is still opening: answered once the
    /// opener has a controller (or has failed) — see `whenStored()`.
    private var opening: Task<Result<ComposableTabsWindowController, ScriptingError>, Never>?

    public init(controller: ComposableTabsWindowController) {
        self.controller = controller
        super.init()
    }

    /// A window that is still opening. `make` answers once it has.
    public init(opening: Task<Result<ComposableTabsWindowController, ScriptingError>, Never>) {
        self.opening = opening
        super.init()
    }

    /// The persisted `git_repo.id` — one window per project, so the project's
    /// id *is* the window's id, and a script does not have to hold on to a
    /// window reference across a close and reopen.
    @objc var uniqueID: String { self.controller?.project.id.uuidString ?? "" }

    @objc var name: String { self.controller?.project.displayName ?? "" }

    @objc var helpVisible: Bool {
        get { self.controller?.isHelpVisible ?? false }
        set { self.controller?.setHelpVisible(newValue) }
    }

    /// Which drawer tab is showing. Read-only while Help is the only tab —
    /// a setter with one legal value is a setter that cannot fail informatively.
    ///
    /// Reached through `helpDrawerTabID`, a plain `String?`, rather than the
    /// drawer itself: the drawer's type is deprecated and this project builds
    /// warnings as errors, so naming it here would spread the quarantine over
    /// a class that has nothing else to do with drawers.
    @objc var drawerTab: String { self.controller?.helpDrawerTabID ?? "" }

    @objc var searchQuery: String {
        get { self.controller?.searchQuery ?? "" }
        set { self.controller?.searchQuery = newValue }
    }

    @objc var selectedTab: String {
        get { self.controller?.selectedTabIdentifier ?? "" }
        set { self.controller?.selectedTabIdentifier = newValue }
    }

    /// The enabled tab-bar edges of this window (`"top"`, `"right"`,
    /// `"bottom"`, `"left"`); setting them enables those and disables the rest.
    @objc var tabEdges: [String] {
        get { self.controller?.enabledTabEdgeNames ?? [] }
        set { self.controller?.enabledTabEdgeNames = newValue }
    }

    /// The panel the project shelf shows (`"browser"`, `"active projects"`),
    /// or `"none"` while it is put away or the window has no shelf.
    @objc var shelfPanel: String {
        Self.scriptName(of: self.controller?.shownShelfPanel)
    }

    /// The project's directory.
    @objc var windowProject: String { self.controller?.project.repo.path ?? "" }

    /// How a tab's branch is found, by its directory. The window manager
    /// sets it; without it a tab reports no branch.
    public var branchOfDirectory: ((URL) -> String?)?

    /// This window's tabs (`project tabs of project window 1`). Each one's
    /// specifier is the application's, so a script can set, move or delete
    /// a tab it reached through its window.
    @objc var projectTabs: [ScriptableProjectTab] {
        let branch = self.branchOfDirectory ?? { _ in nil }
        return self.controller?.scriptingTabs(branch: branch) ?? []
    }

    /// This window's panes, in every tab (`panes of project window 1`).
    @objc var panes: [ScriptablePane] {
        guard let controller else { return [] }
        return controller.allPanes().map { ScriptablePane(pane: $0, in: controller) }
    }

    /// The scripting name of a shelf panel: `browser`, `active projects`, or
    /// `none` for nil.
    public static func scriptName(of panel: ProjectShelfPanel?) -> String {
        switch panel {
        case .browser: "browser"
        case .activeProjects: "active projects"
        case nil: "none"
        }
    }

    /// The shelf panel a script names, `.some(nil)` for `none`, nil for a
    /// name that is not a panel.
    public static func shelfPanel(named name: String) -> ProjectShelfPanel?? {
        switch name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "browser", "project browser": .some(.browser)
        case "active projects", "activeprojects": .some(.activeProjects)
        case "none", "": .some(nil)
        default: nil
        }
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: "projectWindows") { self.uniqueID }
    }
}

extension ScriptableProjectWindow: ScriptPendingElement {
    /// Waits for a window `make` is opening; nil at once for one already open.
    public func whenStored() async -> ScriptingError? {
        guard let opening else { return nil }
        switch await opening.value {
        case .success(let controller):
            self.controller = controller
            self.opening = nil
            return nil
        case .failure(let error):
            return error
        }
    }
}
