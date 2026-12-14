//
//  FileBrowserWindowsFeature.swift
//  AgenticDeveloperHubSDK
//

import AgenticDeveloperHubSDKCore
import AppKit
import os

/// File ▸ New File Browser Window…: a composable-tabs window over any
/// directory — the file browser and a Document pane, with terminals the user
/// may add, which start in that directory.
///
/// A directory is a `GitRepo` row of kind `.fileBrowser`, found by its path,
/// so the window's tabs and panes persist like a project's while the scan,
/// the Project Browser and every project list (`ProjectDatabase.allRepos()`)
/// never see it. One window per directory: opening one that already has a
/// window brings that window forward.
///
/// What reopens at launch is this feature's own list
/// (`UserSettings.openFileBrowserDirectories`), not the project window's
/// open flag: a File Browser window belongs to no project window group.
@MainActor
public final class FileBrowserWindowsFeature: AppFeature {

    /// The windows scripts name (`open window`, `close window`, `list windows`):
    /// every File Browser window, as `file-browser`. One needs a folder, so
    /// opening one when none is on screen reopens the last closed this
    /// session, else a remembered one, and otherwise opens nothing.
    public override var scriptWindows: [ScriptWindow] {
        [.kind("file-browser",
               windows: { [weak self] in
                   self?.windows.standaloneWindowControllers { $0 == .fileBrowser }.compactMap(\.window) ?? []
               },
               open: { [weak self] in self?.reopenForScripting() })]
    }

    /// The folder of the File Browser window closed last, for `open window "file-browser"`.
    private var lastClosedDirectory: String?

    private func reopenForScripting() {
        let candidates = [lastClosedDirectory].compactMap { $0 } + rows.rememberedPaths
        for path in candidates where open(directory: URL(fileURLWithPath: path), activates: false) != nil {
            return
        }
        Self.logger.info("open window file-browser: no folder to reopen")
    }

    public enum CommandID {
        public static let newWindow = "fileBrowser.action.newWindow"
    }

    private let rows: StandaloneWindowRows
    private let layout: ComposableTabsLayout
    private let windows: ProjectWindowManager

    /// - Parameter layout: the File Browser window's layout, built by the
    ///   host over the same pane registry as the project window's.
    public init(
        commandRegistry registry: CommandRegistry,
        database: ProjectDatabase,
        layout: ComposableTabsLayout,
        windows: ProjectWindowManager = .shared
    ) {
        self.rows = StandaloneWindowRows(
            kind: .fileBrowser, database: database,
            openPaths: UserSettings.openFileBrowserDirectories)
        self.layout = layout
        self.windows = windows
        super.init()
        registry.register(AppCommand(
            id: CommandID.newWindow,
            title: "New File Browser Window…",
            category: "File Browser",
            run: { [weak self] _ in self?.chooseAndOpen() }
        ))
        menuContributions = [
            MenuContribution(
                slot: .fileNew, title: "New File Browser…",
                commandID: CommandID.newWindow, registry: registry,
                order: 40
            )
        ]
    }

    /// Asks for a directory and opens a File Browser window on it.
    public func chooseAndOpen() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Open"
        panel.message = "Choose a folder to browse."
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            MainActor.assumeIsolated { _ = self?.open(directory: url) }
        }
    }

    /// Opens a File Browser window on `directory`, or brings forward the one
    /// already open on it.
    ///
    /// - Parameter activates: false for launch restore, which reopens what
    ///   was open without taking the foreground.
    /// - Returns: the window, or `nil` when `directory` is not a directory or
    ///   its row could not be read or written (logged).
    @discardableResult
    public func open(directory: URL, activates: Bool = true) -> ComposableTabsWindowController? {
        let url = StandaloneWindowRows.canonical(directory)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            Self.logger.error("Not a directory: \(url.path, privacy: .public)")
            return nil
        }
        let repo: GitRepo
        do {
            repo = try rows.row(for: url)
        } catch {
            Self.logger.error("Could not record File Browser row for \(url.path, privacy: .public): \(error)")
            return nil
        }
        let controller = windows.openFileBrowserWindow(
            repo,
            layout: layout,
            activates: activates,
            onClose: { [weak self] closed in
                self?.lastClosedDirectory = closed.path
                self?.rows.forget(closed.path)
            }
        )
        if controller != nil { rows.remember(url.path) }
        return controller
    }

    // MARK: - Scripting

    public nonisolated static let scriptingKey = "fileBrowserWindows"

    /// The open File Browser windows, in the order they opened.
    public var scriptableWindows: [ScriptableFileBrowserWindow] {
        windows.standaloneWindowControllers { $0 == .fileBrowser }
            .map(ScriptableFileBrowserWindow.init(controller:))
    }

    func scriptableWindow(uniqueID: String) -> ScriptableFileBrowserWindow? {
        scriptableWindows.first { $0.uniqueID.caseInsensitiveCompare(uniqueID) == .orderedSame }
    }

    /// The File Browser window a script means when it names none: the
    /// frontmost on screen, else the one opened last; nil only when none is
    /// open. A window off the stack sorts last and `min` keeps the first of
    /// equals, so walking newest first makes the newest win the tie (a
    /// fallback after `min` could never run: `min` of a non-empty list is
    /// never nil).
    var frontScriptableWindow: ScriptableFileBrowserWindow? {
        let stack = NSApp.orderedWindows
        return scriptableWindows.reversed().min { lhs, rhs in
            let left = lhs.controller?.window.flatMap { stack.firstIndex(of: $0) } ?? Int.max
            let right = rhs.controller?.window.flatMap { stack.firstIndex(of: $0) } ?? Int.max
            return left < right
        }
    }

    /// The `file browser window` element: made on a folder, closed by
    /// `delete`, with its root, selection, filter and Hide Excluded Content
    /// read and written. Nothing here brings a window forward.
    public override func registerScripting(with router: ScriptingRouter) {
        let className = "file browser window"
        func browser(_ element: AnyObject, _ key: String) throws -> FileBrowserViewController {
            guard let browser = (element as? ScriptableFileBrowserWindow)?.browser else {
                throw ScriptingError.failed(
                    class: className, operation: "changed", reason: "its file browser has not been built yet.")
            }
            return browser
        }
        router.register(ScriptableElementCollection(
            key: Self.scriptingKey, className: className,
            elements: { [weak self] in self?.scriptableWindows ?? [] },
            lookup: { [weak self] in self?.scriptableWindow(uniqueID: $0) },
            make: { [weak self] properties in
                guard let self else { throw ScriptingError.unsupported(class: className, operation: "make") }
                guard let path = (properties["browserRoot"] as? String)?
                        .trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty else {
                    throw ScriptingError.failed(
                        class: className, operation: "made", reason: "give the folder to browse as “root”.")
                }
                let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
                guard let controller = self.open(directory: url, activates: false) else {
                    throw ScriptingError.failed(
                        class: className, operation: "made", reason: "“\(path)” is not a folder.")
                }
                return ScriptableFileBrowserWindow(controller: controller)
            },
            delete: { [weak self] element in
                guard let id = (element as? ScriptableFileBrowserWindow)?.controller?.project.id else {
                    throw ScriptingError.unsupported(class: className, operation: "delete")
                }
                self?.windows.closeProject(repoID: id)
            },
            properties: ["uniqueID", "name"].map { ScriptableProperty.readOnly($0) } + [
                // A window is on one folder: a new root is a new window where
                // this one was, with its own id.
                .readWrite("browserRoot", as: String.self, apply: { [weak self] element, value in
                    guard let self, let window = element as? ScriptableFileBrowserWindow else { return }
                    let path = (value as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    // An empty path is the process's working directory to
                    // `URL(fileURLWithPath:)`, which would quietly open a folder
                    // the script never named.
                    guard !path.isEmpty else {
                        throw ScriptingError.failed(
                            class: className, operation: "changed", reason: "give the folder to browse as “root”.")
                    }
                    let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
                    let replaced = window.controller?.window
                    guard let controller = self.browse(url, replacing: replaced, activates: false) else {
                        throw ScriptingError.failed(
                            class: className, operation: "changed", reason: "“\(path)” is not a folder.")
                    }
                    window.controller = controller
                }),
                .readWrite("browserSelection", as: String.self, apply: { element, value in
                    let browser = try browser(element, "selection")
                    let path = (value as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !path.isEmpty else {
                        browser.revealNothing()
                        return
                    }
                    let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).canonicalFileURL
                    guard FileManager.default.fileExists(atPath: url.path),
                          browser.directories.root(containing: url) != nil else {
                        throw ScriptingError.failed(
                            class: className, operation: "changed",
                            reason: "“\(path)” is not in the folder the window browses.")
                    }
                    browser.reveal(url)
                }),
                .readWrite("browserFilter", as: String.self, apply: { element, value in
                    try browser(element, "filter").filterText = value as? String ?? ""
                }),
                .readWrite("hidesExcluded", as: Bool.self, apply: { element, value in
                    try browser(element, "hides excluded").exclusionState.hidesExcludedContent = value as? Bool ?? true
                })
            ]))
    }

    /// Switches a File Browser window to `directory`: the window on it opens
    /// (or comes forward) where `window` was, and `window` closes. What the
    /// breadcrumb's "Browse" item does in a File Browser window.
    ///
    /// - Parameter activates: false for a script (`set root of file browser
    ///   window`), which never takes the foreground.
    /// - Returns: the window now on `directory`, or nil when it is not a
    ///   directory.
    @discardableResult
    public func browse(
        _ directory: URL, replacing window: NSWindow?, activates: Bool = true
    ) -> ComposableTabsWindowController? {
        let frame = window?.frame
        guard let controller = open(directory: directory, activates: activates) else { return nil }
        guard let newWindow = controller.window, newWindow !== window else { return controller }
        if let frame { newWindow.setFrame(frame, display: true) }
        window?.close()
        return controller
    }

    /// Reopens the File Browser windows that were open when the app last
    /// quit, without taking the foreground. A directory that has gone is
    /// dropped from the list.
    public func restoreOpenWindows() {
        for path in rows.rememberedPaths where open(directory: URL(fileURLWithPath: path), activates: false) == nil {
            rows.forget(path)
        }
    }

}

extension FileBrowserWindowsFeature: Loggable {
    public static nonisolated let logger = makeLogger()
}

extension UserSettings {
    /// The directories whose File Browser windows were open, as absolute
    /// paths in the order they were opened; reopened at launch.
    public static let openFileBrowserDirectories =
        UserSetting<[String]>(
            StandaloneWindowRows.restoreListKey(StandaloneWindowRows.fileBrowserDirectoriesList), default: []
        )
}
