import AppKit

/// Opens a project window for a script's `make new project window with
/// properties {project: "…"}`, quietly, and answers with its controller once
/// it is on screen. The reference is whatever the script gave: an id, a path
/// or a name, which each host reads its own way.
public typealias ProjectWindowOpener =
    @MainActor (String) async -> Result<ComposableTabsWindowController, ScriptingError>

/// The `project window`, `project tab` and `pane` elements, read and write,
/// for every app whose windows are `ComposableTabsWindowController`s through a
/// `ProjectWindowManager`: the Kitchen, ADTerminal and ADGit construct it, so
/// all three answer one dictionary from one source (its fragment,
/// `ProjectWindowsScripting.sdef-fragment`).
///
/// A tab is drawn on every enabled edge of its window, so a tab's `edges` are
/// its window's; setting them sets the window's. A new tab goes in the window
/// its `window` property names (the front one by default); a new pane is
/// split off the pane `split of` names, showing `kind`, on its `direction`
/// side. `move` reorders tabs inside their window; a pane moves with
/// `move pane … to`, since an index means nothing in a split tree.
@MainActor
public final class ProjectWindowsScripting: AppFeature {

    /// The scripting keys of the three collections.
    public enum ScriptingKey {
        public static let projectWindows = "projectWindows"
        public static let projectTabs = "projectTabs"
        public static let panes = "panes"
    }

    private let windows: ProjectWindowManager
    private let opener: ProjectWindowOpener?

    /// The feature registered in this process, for the commands, which Cocoa
    /// Scripting builds with no way to hand them one.
    public private(set) static weak var current: ProjectWindowsScripting?

    /// - Parameters:
    ///   - windows: The manager whose windows scripts see.
    ///   - opener: How `make new project window` opens one; nil refuses it.
    public init(windows: ProjectWindowManager = .shared, opener: ProjectWindowOpener? = nil) {
        self.windows = windows
        self.opener = opener
        super.init()
        Self.current = self
    }

    /// The opener for an app whose project windows open listed projects (the
    /// Kitchen, ADTerminal, ADGit): the reference names a listed project by
    /// id, path or name, which opens quietly as `open project` does, and the
    /// answer is its window once it is on screen, within `timeout`.
    public static func listedProjectOpener(
        windows: ProjectWindowManager = .shared, timeout: Duration = .seconds(15)
    ) -> ProjectWindowOpener {
        repoOpener(windows: windows, timeout: timeout) { reference in
            guard let repo = windows.listedProject(matching: reference) else {
                return .failure(.noSuchElement(class: "project", id: reference))
            }
            return .success(repo)
        }
    }

    /// An opener over any row the window manager can open: `resolve` turns
    /// the script's reference into the row (or the error to report), and the
    /// window is opened quietly, in a window of its own, and waited for.
    public static func repoOpener(
        windows: ProjectWindowManager = .shared, timeout: Duration = .seconds(15),
        resolve: @escaping @MainActor (String) -> Result<GitRepo, ScriptingError>
    ) -> ProjectWindowOpener {
        { reference in
            let repo: GitRepo
            switch resolve(reference) {
            case .success(let found): repo = found
            case .failure(let error): return .failure(error)
            }
            windows.openProjectInNewWindowForScripting(repo)
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: timeout)
            while clock.now < deadline {
                if let controller = windows.openWindowControllers.first(where: { $0.project.id == repo.id }) {
                    return .success(controller)
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
            return .failure(.failed(
                class: "project window", operation: "made", reason: "“\(repo.name)” did not open in time."))
        }
    }

    // MARK: - Lookup

    func window(uniqueID: String) -> ComposableTabsWindowController? {
        let wanted = uniqueID.trimmingCharacters(in: .whitespacesAndNewlines)
        return windows.openWindowControllers.first {
            $0.project.id.uuidString.caseInsensitiveCompare(wanted) == .orderedSame
        }
    }

    /// The window a command's `in` parameter names: a `project window`
    /// specifier's element, an id, or the front window when nothing is named.
    func window(for reference: Any?) -> ComposableTabsWindowController? {
        switch reference {
        case nil: return windows.frontWindowController
        case let window as ScriptableProjectWindow: return window.controller
        case let id as String: return window(uniqueID: id)
        default: return nil
        }
    }

    func pane(uniqueID: String) -> ScriptablePane? { windows.scriptablePane(uniqueID: uniqueID) }

    // MARK: - Registration

    public override func registerScripting(with router: ScriptingRouter) {
        router.register(windowCollection())
        router.register(tabCollection())
        router.register(paneCollection())
    }

    private func windowCollection() -> ScriptableElementCollection {
        let className = "project window"
        return ScriptableElementCollection(
            key: ScriptingKey.projectWindows, className: className,
            elements: { [weak self] in self?.windows.scriptableProjectWindows ?? [] },
            lookup: { [weak self] in self?.windows.scriptableProjectWindow(uniqueID: $0) },
            make: { [weak self] properties in
                guard let self, let opener = self.opener else {
                    throw ScriptingError.unsupported(class: className, operation: "make")
                }
                guard let reference = properties["windowProject"] as? String,
                      !reference.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw ScriptingError.failed(
                        class: className, operation: "made", reason: "name the project to open with “project”.")
                }
                let opening = Task { @MainActor in await opener(reference) }
                return ScriptableProjectWindow(opening: opening)
            },
            delete: { [weak self] element in
                guard let self, let window = (element as? ScriptableProjectWindow)?.controller else {
                    throw ScriptingError.unsupported(class: className, operation: "delete")
                }
                self.windows.closeProject(repoID: window.project.id)
            },
            properties: ["uniqueID", "name", "drawerTab"].map { ScriptableProperty.readOnly($0) } + [
                .readWrite("helpVisible", as: Bool.self),
                .readWrite("searchQuery", as: String.self),
                .readWrite("selectedTab", as: String.self),
                .readWrite("tabEdges", as: [Any].self, apply: { element, value in
                    let names = try Self.edgeNames(value, className: className)
                    (element as? ScriptableProjectWindow)?.controller?.enabledTabEdgeNames = names
                }),
                .readWrite("shelfPanel", as: String.self, apply: { element, value in
                    guard let window = (element as? ScriptableProjectWindow)?.controller else { return }
                    guard let panel = ScriptableProjectWindow.shelfPanel(named: value as? String ?? "") else {
                        throw ScriptingError.failed(
                            class: className, operation: "changed",
                            reason: "the shelf panel is “browser”, “active projects” or “none”.")
                    }
                    guard panel == nil || window.hasShelf else {
                        throw ScriptingError.failed(
                            class: className, operation: "changed", reason: "this window has no shelf.")
                    }
                    window.showShelfPanel(panel)
                }),
                Self.makeOnly("windowProject", className: className)
            ])
    }

    private func tabCollection() -> ScriptableElementCollection {
        let className = "project tab"
        return ScriptableElementCollection(
            key: ScriptingKey.projectTabs, className: className,
            elements: { [weak self] in self?.windows.scriptableProjectTabs ?? [] },
            lookup: { [weak self] in self?.windows.scriptableProjectTab(uniqueID: $0) },
            make: { [weak self] properties in
                guard let self else { throw ScriptingError.unsupported(class: className, operation: "make") }
                let window: ComposableTabsWindowController?
                if let id = properties["tabWindow"] as? String {
                    window = self.window(uniqueID: id)
                    if window == nil { throw ScriptingError.noSuchElement(class: "project window", id: id) }
                } else if let named = properties[ScriptingRouter.makeContainerKey] as? ScriptableProjectWindow {
                    window = named.controller
                } else {
                    window = self.windows.frontWindowController
                }
                guard let window else {
                    throw ScriptingError.failed(
                        class: className, operation: "made", reason: "no project window is open.")
                }
                let title = (properties["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let directory = (properties["tabWorkingDirectory"] as? String)
                    .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
                let id = window.makeTab(title: title?.isEmpty == false ? title : nil, workingDirectory: directory)
                if let edges = properties["tabEdges"] {
                    window.enabledTabEdgeNames = try Self.edgeNames(edges, className: className)
                }
                guard let tab = self.windows.scriptableProjectTab(uniqueID: id.uuidString) else {
                    throw ScriptingError.failed(class: className, operation: "made", reason: "the tab did not open.")
                }
                return tab
            },
            delete: { element in
                guard let tab = element as? ScriptableProjectTab, let window = tab.window else {
                    throw ScriptingError.unsupported(class: className, operation: "delete")
                }
                guard window.closeTabGroup(id: tab.groupID) else {
                    throw ScriptingError.failed(
                        class: className, operation: "deleted",
                        reason: "it is its window's last tab; delete the project window instead.")
                }
            },
            move: { [weak self] element, position in
                guard let self, let tab = element as? ScriptableProjectTab, let window = tab.window else {
                    throw ScriptingError.unsupported(class: className, operation: "move")
                }
                // `position` counts every window's tabs; the window's own
                // index is how many of its other tabs come before it.
                let others = self.windows.scriptableProjectTabs.filter { $0.uniqueID != tab.uniqueID }
                let local = others.prefix(max(0, min(position, others.count))).filter { $0.window === window }.count
                window.moveTabGroup(id: tab.groupID, to: local)
            },
            properties: ["uniqueID", "tabProject", "tabBranch"].map { ScriptableProperty.readOnly($0) } + [
                .readWrite("name", as: String.self, apply: { element, value in
                    guard let tab = element as? ScriptableProjectTab, let window = tab.window else { return }
                    guard window.renameTabGroup(id: tab.groupID, to: value as? String ?? "") else {
                        throw ScriptingError.failed(
                            class: className, operation: "renamed",
                            reason: "a tab needs a name, and a tab showing its branch is named by its branch.")
                    }
                }),
                .readWrite("tabEdges", as: [Any].self, apply: { element, value in
                    let names = try Self.edgeNames(value, className: className)
                    (element as? ScriptableProjectTab)?.window?.enabledTabEdgeNames = names
                }),
                Self.makeOnly("tabWorkingDirectory", className: className),
                Self.makeOnly("tabWindow", className: className)
            ])
    }

    private func paneCollection() -> ScriptableElementCollection {
        let className = "pane"
        return ScriptableElementCollection(
            key: ScriptingKey.panes, className: className,
            elements: { [weak self] in self?.windows.scriptablePanes ?? [] },
            lookup: { [weak self] in self?.windows.scriptablePane(uniqueID: $0) },
            make: { [weak self] properties in
                guard let self else { throw ScriptingError.unsupported(class: className, operation: "make") }
                guard let splitOf = properties["paneSplitOf"] as? String else {
                    throw ScriptingError.failed(
                        class: className, operation: "made", reason: "name the pane to split with “split of”.")
                }
                guard let source = self.pane(uniqueID: splitOf), let window = source.containingWindow else {
                    throw ScriptingError.noSuchElement(class: className, id: splitOf)
                }
                guard let kindName = properties["paneKind"] as? String, !kindName.isEmpty else {
                    throw ScriptingError.failed(
                        class: className, operation: "made",
                        reason: "name what the pane shows with “kind”: \(Self.kinds(in: window)).")
                }
                let kind = ComposableTabsViewID(rawValue: kindName)
                let directionName = properties["paneDirection"] as? String ?? "right"
                guard let direction = ScriptablePane.direction(named: directionName) else {
                    throw ScriptingError.failed(
                        class: className, operation: "made",
                        reason: "the direction is “left”, “right”, “above” or “below”.")
                }
                guard window.canSplitPane(source.pane, adding: kind),
                      let added = window.splitPane(source.pane, adding: kind, direction: direction) else {
                    throw ScriptingError.failed(
                        class: className, operation: "made",
                        reason: "this tab has no room for a “\(kindName)” pane; kinds: \(Self.kinds(in: window)).")
                }
                return ScriptablePane(pane: added, in: window)
            },
            delete: { element in
                guard let pane = element as? ScriptablePane else {
                    throw ScriptingError.unsupported(class: className, operation: "delete")
                }
                pane.closePane()
                if pane.isInWindow {
                    throw ScriptingError.failed(
                        class: className, operation: "deleted", reason: "a tab keeps at least one pane.")
                }
            },
            properties: ["uniqueID", "name", "paneSelection", "paneProject", "paneTab"]
                .map { ScriptableProperty.readOnly($0) } + [
                .readWrite("paneMinimized", as: String.self, apply: { element, value in
                    guard let pane = element as? ScriptablePane else { return }
                    if let reason = pane.minimizePane(to: value as? String ?? "no") {
                        throw ScriptingError.failed(class: className, operation: "changed", reason: reason)
                    }
                }),
                .readWrite("paneZoomed", as: Bool.self, apply: { element, value in
                    guard let pane = element as? ScriptablePane, let wanted = value as? Bool,
                          pane.paneZoomed != wanted else { return }
                    pane.zoomPane()
                }),
                // `kind` is chosen when the pane is made; a pane never changes kind.
                Self.makeOnly("paneKind", className: className),
                Self.makeOnly("paneSplitOf", className: className),
                Self.makeOnly("paneDirection", className: className)
            ])
    }

    // MARK: - Helpers

    /// A property only `make` may set: the router checks a made element's
    /// properties are writable, so it is writable, and setting it on an
    /// element that already exists is refused as read-only.
    private static func makeOnly(_ key: String, className: String) -> ScriptableProperty {
        .readWrite(key, as: String.self, apply: { _, _ in
            throw ScriptingError.readOnlyProperty(class: className, key: key)
        })
    }

    private static let edgeNames = ["top", "right", "bottom", "left"]

    /// The edge names in `value`, refusing anything that is not one.
    private static func edgeNames(_ value: Any, className: String) throws -> [String] {
        let list = (value as? [Any]) ?? [value]
        let names = list.compactMap { ($0 as? String)?.lowercased() }
        guard names.count == list.count, names.allSatisfy(edgeNames.contains) else {
            throw ScriptingError.failed(
                class: className, operation: "changed",
                reason: "edges are any of “top”, “right”, “bottom” and “left”.")
        }
        return names
    }

    /// The kinds a pane in `window` can show, for a refusal to list.
    static func kinds(in window: ComposableTabsWindowController) -> String {
        window.addablePaneChoices.map { "“\($0.viewID.rawValue)”" }.joined(separator: ", ")
    }
}
