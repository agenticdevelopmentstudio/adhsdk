import AgenticDeveloperHubSDKCore
import AppKit

/// A Git window, as Cocoa Scripting sees it: `git window` in the dictionary.
///
/// Holds its window's row id and asks `GitScripting` for the window on every
/// read, so a script holding one never keeps it open. A window `make` opens
/// is pending until the window is open (`whenStored()`).
@MainActor
@objc(ScriptableGitWindow)
public final class ScriptableGitWindow: NSObject {

    private var id: UUID?
    private var opening: Task<UUID?, Never>?
    private let openingPath: String?

    init(entry: GitScripting.Entry) {
        self.id = entry.id
        self.openingPath = nil
        super.init()
    }

    /// A window `make` is opening on the repository holding `url`.
    init(opening url: URL) {
        self.openingPath = url.path
        self.opening = Task { @MainActor in await GitScripting.sources.open(url) }
        super.init()
    }

    var entry: GitScripting.Entry? { id.flatMap(GitScripting.entry(id:)) }

    @objc var uniqueID: String { id?.uuidString ?? "" }

    /// The window's title: its repository's folder name.
    @objc var name: String {
        entry?.window?.title ?? entry?.session.model.root.lastPathComponent ?? ""
    }

    /// The repository's root folder.
    @objc var gitPath: String { entry?.session.model.root.path ?? openingPath ?? "" }

    /// The window's repository.
    @objc var repository: ScriptableGitRepository? { entry.map(ScriptableGitRepository.init(entry:)) }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: GitScripting.Key.windows) { self.uniqueID }
    }
}

extension ScriptableGitWindow: ScriptPendingElement {
    /// Waits for the window `make` is opening; nil at once for one already open.
    public func whenStored() async -> ScriptingError? {
        guard let opening else { return nil }
        let opened = await opening.value
        self.opening = nil
        guard let opened else {
            return .failed(class: GitScripting.Class.window, operation: "made",
                           reason: "“\(openingPath ?? "")” is not in a Git repository.")
        }
        id = opened
        return nil
    }
}

/// A Git window's repository: `git repository` in the dictionary. Its id is
/// its window's; its branches, changes, commits and pull requests are the
/// window's model, as the window shows them.
@MainActor
@objc(ScriptableGitRepository)
public final class ScriptableGitRepository: NSObject {

    let id: UUID

    init(entry: GitScripting.Entry) {
        self.id = entry.id
        super.init()
    }

    var entry: GitScripting.Entry? { GitScripting.entry(id: id) }
    private var model: GitRepositoryModel? { entry?.session.model }

    @objc var uniqueID: String { id.uuidString }
    @objc var name: String { model?.root.lastPathComponent ?? "" }
    @objc var gitPath: String { model?.root.path ?? "" }

    /// The checked-out branch's name; empty on a detached HEAD.
    @objc var currentBranch: String { model?.headBranch?.name ?? "" }

    /// The operation in progress: `merge`, `rebase`, `cherry-pick`, `revert`,
    /// or `none`.
    @objc var operation: String { model?.operationState.kind?.verb ?? "none" }

    /// Whether the window is running an action (a script's command or one
    /// from its own menus); a command sent meanwhile is refused.
    @objc var busy: Bool { entry?.session.isActing ?? false }

    @objc var gitBranches: [ScriptableGitBranch] { entry.map(ScriptableGitBranch.branches(of:)) ?? [] }
    @objc var gitChanges: [ScriptableGitChange] { entry.map(ScriptableGitChange.changes(of:)) ?? [] }
    @objc var gitCommits: [ScriptableGitCommit] { entry.map(ScriptableGitCommit.commits(of:)) ?? [] }
    @objc var pullRequests: [ScriptablePullRequest] { entry.map(ScriptablePullRequest.pullRequests(of:)) ?? [] }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: GitScripting.Key.repositories) { self.uniqueID }
    }
}

/// A local or remote branch: `git branch` in the dictionary, id
/// `<repository id>:<full ref name>`. Tags are not branches and are not
/// listed. `make` creates a local branch at HEAD (or at `start point`),
/// `delete` deletes it, `set current` checks it out and `set name` renames
/// it, each through the window's own action.
@MainActor
@objc(ScriptableGitBranch)
public final class ScriptableGitBranch: NSObject {

    let repositoryID: UUID
    private(set) var fullName: String
    /// The action a `make`, `delete` or `set` started; the command waits for it.
    var pending: Task<ScriptingError?, Never>?

    init(repositoryID: UUID, fullName: String) {
        self.repositoryID = repositoryID
        self.fullName = fullName
        super.init()
    }

    /// A branch `make` is creating, named `name`.
    convenience init(entry: GitScripting.Entry, madeNamed name: String, pending: Task<ScriptingError?, Never>) {
        self.init(repositoryID: entry.id, fullName: "refs/heads/\(name)")
        self.pending = pending
    }

    static func branches(of entry: GitScripting.Entry) -> [ScriptableGitBranch] {
        entry.session.model.refs
            .filter { $0.kind != .tag }
            .map { ScriptableGitBranch(repositoryID: entry.id, fullName: $0.fullName) }
    }

    /// Follows a rename the script asked for.
    func renamed(to name: String) { fullName = "refs/heads/\(name)" }

    var entry: GitScripting.Entry? { GitScripting.entry(id: repositoryID) }

    /// The ref as the model has it now; nil once it is gone.
    var currentRef: GitRef? { entry?.session.model.refs.first { $0.fullName == fullName } }

    @objc var uniqueID: String { "\(repositoryID.uuidString):\(fullName)" }

    @objc var name: String {
        currentRef?.name ?? fullName.replacingOccurrences(of: "refs/heads/", with: "")
    }

    /// `local` or `remote`.
    @objc var kind: String { currentRef?.kind == .remoteBranch ? "remote" : "local" }

    /// The upstream a local branch tracks (`origin/main`); empty for none.
    @objc var upstream: String { currentRef?.upstream ?? "" }
    @objc var ahead: Int { currentRef?.ahead ?? 0 }
    @objc var behind: Int { currentRef?.behind ?? 0 }

    /// The remote a remote branch belongs to; empty for a local branch.
    @objc var remote: String { currentRef?.remote ?? "" }

    /// The sha of the commit the branch points at.
    @objc var target: String { currentRef?.target ?? "" }

    /// Whether the branch is checked out. Set it to true to check it out.
    @objc var current: Bool { currentRef?.isHead ?? false }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: GitScripting.Key.branches) { self.uniqueID }
    }
}

extension ScriptableGitBranch: ScriptPendingElement {
    public func whenStored() async -> ScriptingError? {
        guard let pending else { return nil }
        let error = await pending.value
        self.pending = nil
        return error
    }
}

/// One changed file in the working copy: `git change` in the dictionary, id
/// `<repository id>:staged:<path>` or `…:unstaged:<path>`, so a file staged
/// and changed again is two changes. Set `staged` to stage or unstage it;
/// `delete` an unstaged change to discard it, as Discard does.
@MainActor
@objc(ScriptableGitChange)
public final class ScriptableGitChange: NSObject {

    let repositoryID: UUID
    let path: String
    let isStaged: Bool
    var pending: Task<ScriptingError?, Never>?

    init(repositoryID: UUID, path: String, staged: Bool) {
        self.repositoryID = repositoryID
        self.path = path
        self.isStaged = staged
        super.init()
    }

    static func changes(of entry: GitScripting.Entry) -> [ScriptableGitChange] {
        let model = entry.session.model
        return model.staged.map { ScriptableGitChange(repositoryID: entry.id, path: $0.path, staged: true) }
            + model.unstaged.map { ScriptableGitChange(repositoryID: entry.id, path: $0.path, staged: false) }
    }

    var entry: GitScripting.Entry? { GitScripting.entry(id: repositoryID) }

    private var change: GitFileChange? {
        guard let model = entry?.session.model else { return nil }
        return (isStaged ? model.staged : model.unstaged).first { $0.path == path }
    }

    /// Whether the working copy still has this change.
    var isPresent: Bool { change != nil }

    @objc var uniqueID: String { "\(repositoryID.uuidString):\(isStaged ? "staged" : "unstaged"):\(path)" }

    /// The path, relative to the repository's root.
    @objc var gitPath: String { path }

    /// `modified`, `added`, `deleted`, `renamed`, `copied`, `untracked`,
    /// `conflicted` or `ignored`.
    @objc var status: String { change.map { "\($0.status)" } ?? "" }

    /// Whether the change is in the index. Set it to stage or unstage the file.
    @objc var staged: Bool { isStaged }

    /// Whether the file is in conflict.
    @objc var conflicted: Bool { entry?.session.model.conflicts[path] != nil }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: GitScripting.Key.changes) { self.uniqueID }
    }
}

extension ScriptableGitChange: ScriptPendingElement {
    public func whenStored() async -> ScriptingError? {
        guard let pending else { return nil }
        let error = await pending.value
        self.pending = nil
        return error
    }
}

/// One commit of the history the window shows, newest first: `git commit` in
/// the dictionary, id `<repository id>:<sha>`. Read only; `commit` makes one.
@MainActor
@objc(ScriptableGitCommit)
public final class ScriptableGitCommit: NSObject {

    let repositoryID: UUID
    let commit: GitCommit

    init(entry: GitScripting.Entry, commit: GitCommit) {
        self.repositoryID = entry.id
        self.commit = commit
        super.init()
    }

    static func commits(of entry: GitScripting.Entry) -> [ScriptableGitCommit] {
        entry.session.model.commits.map { ScriptableGitCommit(entry: entry, commit: $0) }
    }

    @objc var uniqueID: String { "\(repositoryID.uuidString):\(commit.id)" }
    @objc var sha: String { commit.id }
    @objc var subject: String { commit.subject }

    /// The whole message: the subject, then the body after a blank line.
    @objc var commitMessage: String {
        commit.body.isEmpty ? commit.subject : "\(commit.subject)\n\n\(commit.body)"
    }

    @objc var authorName: String { commit.author.name }
    @objc var commitDate: Date { commit.author.date }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: GitScripting.Key.commits) { self.uniqueID }
    }
}

/// One pull request of the window's Pull Requests section: `pull request` in
/// the dictionary, id `<repository id>:#<number>`. None when the repository
/// has no GitHub remote or `gh` is missing, as the section is then absent.
@MainActor
@objc(ScriptablePullRequest)
public final class ScriptablePullRequest: NSObject {

    let repositoryID: UUID
    let pullRequest: GitPullRequest

    init(repositoryID: UUID, pullRequest: GitPullRequest) {
        self.repositoryID = repositoryID
        self.pullRequest = pullRequest
        super.init()
    }

    static func pullRequests(of entry: GitScripting.Entry) -> [ScriptablePullRequest] {
        (entry.session.model.pullRequests ?? []).map {
            ScriptablePullRequest(repositoryID: entry.id, pullRequest: $0)
        }
    }

    var entry: GitScripting.Entry? { GitScripting.entry(id: repositoryID) }

    @objc var uniqueID: String { "\(repositoryID.uuidString):#\(pullRequest.number)" }
    @objc var number: Int { pullRequest.number }
    @objc var title: String { pullRequest.title }

    /// `open`, `closed` or `merged`.
    @objc var state: String { pullRequest.state.lowercased() }
    @objc var draft: Bool { pullRequest.isDraft }
    @objc var authorName: String { pullRequest.author }
    @objc var headBranch: String { pullRequest.headRefName }
    @objc var baseBranch: String { pullRequest.baseRefName }
    @objc var URL: String { pullRequest.url.absoluteString }

    /// `3 passing, 1 failing, 0 pending`, or `None`.
    @objc var checks: String { GitPullRequestPresentation.checksText(pullRequest.checks) }

    /// `Approved`, `Changes requested`, `Review required`, or `None`.
    @objc var review: String { GitPullRequestPresentation.reviewText(pullRequest.reviewDecision) }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: GitScripting.Key.pullRequests) { self.uniqueID }
    }
}
