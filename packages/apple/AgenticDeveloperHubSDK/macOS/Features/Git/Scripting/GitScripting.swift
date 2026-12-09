import AgenticDeveloperHubSDKCore
import AppKit

/// The Git windows' scripting (recipe `workspace/git/git-scripting`): `git
/// window`, `git repository`, `git branch`, `git change`, `git commit` and
/// `pull request`, registered by `GitWindowFeature.registerScripting(with:)`
/// in every app that composes it (the Kitchen and ADGit), with the commands in
/// `GitCommands.swift`.
///
/// Every write goes through the window's own funnel, `GitWindowSession.perform(_:)`,
/// with the request the window's views send, so a script runs exactly what the
/// menus and buttons run (`GitScriptRunner`). Nothing here brings a window or the
/// app forward: a window opens with `activates: false`.
///
/// Every element is an application-level element with an id unique across the
/// windows (a repository's id is its window's row id, a branch's that id and its
/// full ref name), because the router finds what a `delete` or a `set` names by
/// class and id in one application-level collection.
@MainActor
public enum GitScripting {

    /// The Cocoa keys, which are the sdef fragment's.
    public enum Key {
        public static let windows = "gitWindows"
        public static let repositories = "gitRepositories"
        public static let branches = "gitBranches"
        public static let changes = "gitChanges"
        public static let commits = "gitCommits"
        public static let pullRequests = "pullRequests"
    }

    /// The class names, which are the sdef fragment's.
    public enum Class {
        public static let window = "git window"
        public static let repository = "git repository"
        public static let branch = "git branch"
        public static let change = "git change"
        public static let commit = "git commit"
        public static let pullRequest = "pull request"
    }

    /// One open Git window, as scripting sees it.
    @MainActor
    struct Entry {
        /// The window's row id, which is also its repository's scripting id.
        let id: UUID
        let session: GitWindowSession
        let window: NSWindow?

        init(id: UUID, session: GitWindowSession, window: NSWindow?) {
            self.id = id
            self.session = session
            self.window = window
        }
    }

    // MARK: - Sources

    /// Where the collections read and what they open and close, so a test can
    /// hand in its own (`@testable`).
    @MainActor
    struct Sources {
        var windows: @MainActor () -> [Entry]
        /// Opens (or finds) the window of the repository holding `path`, quietly;
        /// its row id, or nil when `path` is in no repository.
        var open: @MainActor (URL) async -> UUID?
        var close: @MainActor (UUID) -> Void
        /// Opens a pull request's page in the browser, without bringing the
        /// browser forward.
        var openURL: @MainActor (URL) -> Void

        init(
            windows: @escaping @MainActor () -> [Entry] = { GitScripting.feature?.scriptingEntries() ?? [] },
            open: @escaping @MainActor (URL) async -> UUID? = { await GitScripting.feature?.openForScripting($0) },
            close: @escaping @MainActor (UUID) -> Void = { GitScripting.feature?.closeForScripting($0) },
            openURL: @escaping @MainActor (URL) -> Void = { GitScripting.openQuietly($0) }
        ) {
            self.windows = windows
            self.open = open
            self.close = close
            self.openURL = openURL
        }
    }

    /// The feature that registered: the default sources read its windows.
    static weak var feature: GitWindowFeature?

    /// The sources every registration reads; a test replaces it.
    static var sources = Sources()

    static func openQuietly(_ url: URL) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.open(url, configuration: configuration) { _, _ in }
    }

    // MARK: - Elements

    static func entries() -> [Entry] { sources.windows() }

    static func entry(id: UUID) -> Entry? { entries().first { $0.id == id } }

    static func entry(idText: String) -> Entry? { UUID(uuidString: idText).flatMap(entry(id:)) }

    /// The window a `make` or a command means when it names none: the front Git
    /// window, else the newest.
    static func frontEntry() -> Entry? {
        let all = entries()
        for window in NSApp.orderedWindows {
            if let match = all.first(where: { $0.window === window }) { return match }
        }
        return all.last
    }

    /// The entry an id of the form `<window id>:<rest>` names, and the rest.
    static func split(_ id: String) -> (Entry, String)? {
        guard let colon = id.firstIndex(of: ":"), let entry = entry(idText: String(id[..<colon])) else { return nil }
        return (entry, String(id[id.index(after: colon)...]))
    }

    static func windows() -> [ScriptableGitWindow] { entries().map(ScriptableGitWindow.init(entry:)) }

    static func repositories() -> [ScriptableGitRepository] { entries().map(ScriptableGitRepository.init(entry:)) }

    static func branches() -> [ScriptableGitBranch] { entries().flatMap(ScriptableGitBranch.branches(of:)) }

    static func changes() -> [ScriptableGitChange] { entries().flatMap(ScriptableGitChange.changes(of:)) }

    static func commits() -> [ScriptableGitCommit] { entries().flatMap(ScriptableGitCommit.commits(of:)) }

    static func pullRequests() -> [ScriptablePullRequest] { entries().flatMap(ScriptablePullRequest.pullRequests(of:)) }

    /// The entry a `make`'s `at` container, or a command's repository, names: a
    /// repository or a window, the front window for none.
    static func entry(for container: Any?) -> Entry? {
        switch container {
        case let repository as ScriptableGitRepository: return repository.entry
        case let window as ScriptableGitWindow: return window.entry
        case nil, is NSNull: return frontEntry()
        default: return nil
        }
    }

    static let noWindow = "no Git window is open; make a git window first."

    // MARK: - Registration

    public static func register(with router: ScriptingRouter) {
        router.register(windowCollection())
        router.register(repositoryCollection())
        router.register(branchCollection())
        router.register(changeCollection())
        router.register(commitCollection())
        router.register(pullRequestCollection())
    }

    /// A property only `make` may give: any later set is refused.
    static func makeOnly<T>(_ key: String, as type: T.Type, className: String) -> ScriptableProperty {
        .readWrite(key, as: type, apply: { _, _ in
            throw ScriptingError.readOnlyProperty(class: className, key: key)
        })
    }

    static func windowCollection() -> ScriptableElementCollection {
        let className = Class.window
        return ScriptableElementCollection(
            key: Key.windows, className: className,
            elements: { windows() },
            lookup: { id in entry(idText: id).map(ScriptableGitWindow.init(entry:)) },
            make: { properties in
                let path = (properties["gitPath"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !path.isEmpty else {
                    throw ScriptingError.failed(
                        class: className, operation: "made", reason: "give the repository's folder as “path”.")
                }
                let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
                return ScriptableGitWindow(opening: url)
            },
            delete: { element in
                guard let id = (element as? ScriptableGitWindow)?.entry?.id else {
                    throw ScriptingError.unsupported(class: className, operation: "delete")
                }
                sources.close(id)
            },
            properties: [.readOnly("uniqueID"), .readOnly("name"), .readOnly("repository"),
                         makeOnly("gitPath", as: String.self, className: className)])
    }

    static func repositoryCollection() -> ScriptableElementCollection {
        ScriptableElementCollection(
            key: Key.repositories, className: Class.repository,
            elements: { repositories() },
            lookup: { id in entry(idText: id).map(ScriptableGitRepository.init(entry:)) },
            properties: ["uniqueID", "name", "gitPath", "currentBranch", "operation", "busy"]
                .map { ScriptableProperty.readOnly($0) })
    }

    static func commitCollection() -> ScriptableElementCollection {
        ScriptableElementCollection(
            key: Key.commits, className: Class.commit,
            elements: { commits() },
            lookup: { id in
                guard let (entry, sha) = split(id), let commit = entry.session.model.commit(sha) else { return nil }
                return ScriptableGitCommit(entry: entry, commit: commit)
            },
            properties: ["uniqueID", "sha", "subject", "commitMessage", "authorName", "commitDate"]
                .map { ScriptableProperty.readOnly($0) })
    }

    static func pullRequestCollection() -> ScriptableElementCollection {
        ScriptableElementCollection(
            key: Key.pullRequests, className: Class.pullRequest,
            elements: { pullRequests() },
            lookup: { id in pullRequests().first { $0.uniqueID == id } },
            properties: ["uniqueID", "number", "title", "state", "draft", "authorName", "headBranch",
                         "baseBranch", "URL", "checks", "review"].map { ScriptableProperty.readOnly($0) })
    }
}

extension GitWindowFeature {
    /// The open Git windows, oldest first, each with its session.
    func scriptingEntries() -> [GitScripting.Entry] {
        scriptingControllers().compactMap { controller in
            let id = controller.project.id
            guard let session = sessions[id] else { return nil }
            return GitScripting.Entry(id: id, session: session, window: controller.window)
        }
    }

    /// Opens the window on the repository holding `url` without bringing it
    /// forward; its row id, or nil when `url` is in no repository.
    func openForScripting(_ url: URL) async -> UUID? {
        await open(path: url, activates: false)?.project.id
    }
}
