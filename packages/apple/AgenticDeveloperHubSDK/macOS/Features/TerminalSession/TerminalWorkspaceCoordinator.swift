import AppKit
import AIPluginKit
import AgenticDeveloperHubSDKCore
import os

/// One project window of terminals over a fixed directory, for a host that is
/// a terminal and nothing else: no registry, no browser, no scan.
///
/// It is still an ordinary project window — `ProjectWindowManager` opens it,
/// so the tabs carry the same cards (session, directory, branch) and the panes
/// persist the same way as in any project window. What this feature adds is
/// the one `git_repo` row that window is keyed on, found by path and inserted
/// the first time, and the terminal-only layout every tab starts from.
///
/// The layout is process-wide (`ComposableTabsLayout.install`), so this feature
/// installs it in its initializer, before any window can load. A host that
/// also opens other kinds of project windows wants its own layout and should
/// not use this feature.
@MainActor
public final class TerminalWorkspaceCoordinator: AppFeature {

    /// The windows scripts name (`open window`, `close window`, `list windows`):
    /// the workspace window, as `terminal`.
    public override var scriptWindows: [ScriptWindow] {
        [ScriptWindow(
            name: "terminal",
            window: { [weak self] in self?.workspaceWindowController?.window },
            present: { [weak self] in self?.showWindow() },
            close: { [weak self] in self?.workspaceWindowController?.close() },
            visibleKey: TerminalCoordinator.visibleScriptingKey)]
    }

    /// The workspace window's controller while it is open.
    private var workspaceWindowController: ComposableTabsWindowController? {
        guard let repo = try? database.repo(path: directory.path) else { return nil }
        return windowManager.windowController(for: repo.id)
    }

    public enum CommandID {
        public static let showWindow = "terminalWorkspace.action.showWindow"
        public static let newTerminal = "terminalWorkspace.action.newTerminal"
    }

    private let database: ProjectDatabase
    private let windowManager: ProjectWindowManager
    private let directory: URL
    private let name: String

    /// - Parameters:
    ///   - database: Where the window keeps its tabs and layout.
    ///   - directory: The folder the workspace — and so every new shell —
    ///     starts in.
    ///   - name: The window's title, and the workspace row's name.
    ///   - commandRegistry: Required, as for every feature, so a dropped
    ///     registry is a compile error rather than a menu that lost an item.
    ///   - pluginManager: The LLM providers persona chat panes run on; nil
    ///     leaves that pane type out.
    ///   - chatDirectory: Where Terminal Chat panes list themselves for
    ///     processes outside the app to drive; nil keeps them private.
    ///   - privacyVault: The privacy words private terminal panes run behind;
    ///     nil leaves that pane type out.
    public init(
        database: ProjectDatabase,
        directory: URL = FileManager.default.homeDirectoryForCurrentUser,
        name: String,
        commandRegistry registry: CommandRegistry,
        pluginManager: AIPluginManager? = nil,
        chatDirectory: TerminalChatDirectory? = nil,
        privacyVault: PrivacyWordsVault? = nil,
        windowManager: ProjectWindowManager = .shared
    ) throws {
        self.database = database
        self.windowManager = windowManager
        self.directory = directory
        self.name = name
        try ComposableTabsLayout.install(.terminalOnly(
            pluginManager: pluginManager, chatDirectory: chatDirectory, privacyVault: privacyVault))
        super.init()

        windowManager.attach(database: database)
        windowManager.commandRegistry = registry

        registry.register(AppCommand(
            id: CommandID.showWindow,
            title: "Terminal Window",
            category: "Terminal",
            run: { [weak self] in self?.showWindow() }
        ))
        registry.register(AppCommand(
            id: CommandID.newTerminal,
            title: "New Terminal",
            category: "Terminal",
            run: { [weak self] in self?.newTerminal() }
        ))
        menuContributions = [
            MenuContribution(
                slot: .file, title: "New Terminal",
                commandID: CommandID.newTerminal, registry: registry,
                order: 0, key: "t"
            ),
            MenuContribution(
                slot: .file, title: "Terminal Window",
                commandID: CommandID.showWindow, registry: registry,
                order: 10, key: "1"
            )
        ]
    }

    /// Opens the workspace window, or brings it forward when it is open.
    public func showWindow() {
        do {
            windowManager.openProject(try workspaceRepo())
        } catch {
            Self.logger.error("Cannot open the terminal workspace: \(error)")
        }
    }

    /// Adds a terminal pane beside the active one in the workspace window,
    /// opening the window first when it is closed — a window that opens on
    /// its starting terminal has already done what was asked.
    public func newTerminal() {
        guard isWindowOpen, let controller = windowManager.frontWindowController else {
            showWindow()
            return
        }
        if !controller.addPaneBesideActivePane(showing: .terminal) {
            RefusalFeedback.announce()
        }
    }

    /// Whether the workspace window is on screen — what a host's reopen
    /// handler asks before deciding to show it.
    public var isWindowOpen: Bool {
        guard let repo = try? database.repo(path: directory.path) else { return false }
        return windowManager.windowController(for: repo.id) != nil
    }

    /// What `make new project window with properties {project: "<folder>"}`
    /// opens: a workspace window of its own over that folder, its shells
    /// starting there, kept as window state like the home one.
    public func scriptWindowOpener() -> ProjectWindowOpener {
        // The row a window is keyed on must exist before the window can open,
        // so it is written first; one this open wrote is taken back when the
        // window does not open, so a failed `make` leaves nothing behind.
        var inserted: UUID?
        let open = ProjectWindowsScripting.repoOpener(windows: windowManager) { [weak self] reference in
            inserted = nil
            let path = (reference as NSString).expandingTildeInPath
            var isDirectory: ObjCBool = false
            guard let self, path.hasPrefix("/"),
                  FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
                  isDirectory.boolValue else {
                return .failure(.failed(
                    class: "project window", operation: "made",
                    reason: "“project” is the full path of a folder to open a terminal window in, not “\(reference)”."))
            }
            // Standardized and resolved, so `/tmp/x` and `/private/tmp/x`, or
            // a link and its target, are one folder and one row.
            let folder = Self.canonical(URL(fileURLWithPath: path))
            do {
                let (repo, isNew) = try self.workspaceRepo(
                    at: folder, name: folder == Self.canonical(self.directory)
                        ? self.name : folder.lastPathComponent)
                if isNew { inserted = repo.id }
                return .success(repo)
            } catch {
                return .failure(.failed(
                    class: "project window", operation: "made", reason: error.localizedDescription))
            }
        }
        return { [weak self] reference in
            let result = await open(reference)
            if case .failure = result, let id = inserted {
                do { try self?.database.deleteRow(id: id) } catch {
                    Self.logger.error("Could not remove the row of a window that did not open: \(error)")
                }
            }
            inserted = nil
            return result
        }
    }

    private static func canonical(_ url: URL) -> URL {
        url.standardizedFileURL.resolvingSymlinksInPath()
    }

    /// The row the window is keyed on. Found by path rather than by a stored
    /// id, so the database is the only place that knows it (`dry`).
    ///
    /// Window state, not a registered project: this host has no registry, so
    /// the row is written with `insertRow` and never announced — a terminal
    /// over the home directory is not a project any other app should list.
    private func workspaceRepo() throws -> GitRepo {
        try workspaceRepo(at: directory, name: name).repo
    }

    /// The row for `folder`, and whether this call wrote it.
    private func workspaceRepo(at folder: URL, name: String) throws -> (repo: GitRepo, isNew: Bool) {
        if let existing = try database.repo(path: folder.path) {
            return (existing, false)
        }
        let repo = GitRepo(path: folder.path, name: name)
        try database.insertRow(repo)
        return (repo, true)
    }
}

extension TerminalWorkspaceCoordinator: Loggable {
    public static nonisolated let logger = makeLogger()
}
