import AgenticDeveloperHubSDKCore
import AppKit

/// A Git command's target: the repository (or branch, or pull request) a
/// script names, as a specifier or an id, or the front Git window's
/// repository when it names none.
@MainActor
enum GitCommandTarget {

    static let unavailable = "This app has no Git windows."
    static let noRepository = "No such Git repository: name an open one, or make a git window first."

    /// The object a `responds-to` handler is running its command for, while it
    /// runs. A receiver whose window has closed names no window, and the
    /// command fails rather than acting on the front one.
    private static var receiver: AnyObject?

    /// Runs `command` for one receiver. Cocoa refuses a command sent to an
    /// object whose class does not list it with -1708, and calls the handler
    /// once per receiver.
    static func perform(_ command: NSScriptCommand, for object: AnyObject) -> Any? {
        let previous = receiver
        receiver = object
        defer { receiver = previous }
        return command.performDefaultImplementation()
    }

    /// What the command acts on: the receiver a handler runs it for, what it
    /// was sent to, else its direct parameter, decoded and evaluated.
    static func directObject(of command: NSScriptCommand) -> Any? {
        if let receiver { return receiver }
        if let receivers = command.evaluatedReceivers {
            if let list = receivers as? [Any] { if list.count == 1 { return list[0] } } else { return receivers }
        }
        var reference = ScriptDescriptorValue.decode(command.directParameter)
        if let specifier = reference as? NSScriptObjectSpecifier {
            reference = specifier.objectsByEvaluatingSpecifier ?? (specifier as? NSUniqueIDSpecifier)?.uniqueID
        }
        if let list = reference as? [Any], list.count == 1 { reference = list[0] }
        return reference
    }

    /// The window entry `object` names: a repository, a window, anything that
    /// belongs to a repository, a repository id, or the front window for none.
    static func entry(_ object: Any?) -> GitScripting.Entry? {
        switch object {
        case let branch as ScriptableGitBranch: return branch.entry
        case let pullRequest as ScriptablePullRequest: return pullRequest.entry
        case let change as ScriptableGitChange: return change.entry
        case let id as String: return GitScripting.entry(idText: id) ?? GitScripting.split(id)?.0
        default: return GitScripting.entry(for: object)
        }
    }

    static func fail(_ command: NSScriptCommand, _ message: String, number: Int = Int(errAENoSuchObject)) {
        command.scriptErrorNumber = number
        command.scriptErrorString = message
    }

    static func text(_ command: NSScriptCommand, _ key: String) -> String {
        (ScriptDescriptorValue.decode(command.evaluatedArguments?[key]) as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func flag(_ command: NSScriptCommand, _ key: String) -> Bool {
        ScriptDescriptorValue.decode(command.evaluatedArguments?[key]) as? Bool ?? false
    }
}

// MARK: - Repository commands

/// A command that runs one request in a repository's window: `commit`,
/// `fetch`, `pull`, `push`, `stash`, `pop stash`, `undo`, `create pull
/// request`. It answers once the action ends, with the failure the window
/// would have shown as its error; it never brings the window forward.
class GitRepositoryCommand: MainActorScriptCommandBase {

    /// The request, the questions' answers and the result; nil after
    /// reporting why the command cannot run.
    @MainActor
    func request(in entry: GitScripting.Entry) -> (GitWindowSession.Request, GitScriptAnswers)? { nil }

    @MainActor
    func result(in entry: GitScripting.Entry) -> Any? { nil }

    /// What the command is said to do in its error: "The git repository could
    /// not be <operation>: …".
    var operation: String { "changed" }

    @MainActor
    override func performMain() -> Any? {
        guard requireFeature(GitWindowFeature.self, unavailable: GitCommandTarget.unavailable) != nil else {
            return nil
        }
        guard let entry = GitCommandTarget.entry(GitCommandTarget.directObject(of: self)) else {
            GitCommandTarget.fail(self, GitCommandTarget.noRepository)
            return nil
        }
        guard let (request, answers) = request(in: entry) else { return nil }
        GitScriptRunner.run(request, in: entry.session, for: self, operation: operation, answers: answers) {
            self.result(in: entry)
        }
        return nil
    }

    func refuse(_ reason: String) {
        ScriptingError.failed(class: GitScripting.Class.repository, operation: operation, reason: reason)
            .report(to: self)
    }
}

/// `commit <repository> with message <text> [with amending]`: commits what is
/// staged, as the working copy's Commit button does; answers the new commit.
@objc(GitCommitCommand)
final class GitCommitCommand: GitRepositoryCommand {
    override var operation: String { "committed" }

    @MainActor override func request(in entry: GitScripting.Entry) -> (GitWindowSession.Request, GitScriptAnswers)? {
        let message = GitCommandTarget.text(self, "Message")
        let amend = GitCommandTarget.flag(self, "Amend")
        guard !message.isEmpty else {
            refuse("give a commit message.")
            return nil
        }
        guard amend || !entry.session.model.staged.isEmpty else {
            refuse("nothing is staged; stage a change first (set staged of a git change to true).")
            return nil
        }
        return (.workingCopy(.commit(message: message, amend: amend)), GitScriptAnswers())
    }

    @MainActor override func result(in entry: GitScripting.Entry) -> Any? {
        let model = entry.session.model
        guard let head = model.headCommit, let commit = model.commit(head) else { return nil }
        return ScriptableGitCommit(entry: entry, commit: commit)
    }
}

/// `fetch <repository>`: fetches every remote, as Fetch does.
@objc(GitFetchCommand)
final class GitFetchCommand: GitRepositoryCommand {
    override var operation: String { "fetched" }
    @MainActor override func request(in entry: GitScripting.Entry) -> (GitWindowSession.Request, GitScriptAnswers)? {
        (.fetch, GitScriptAnswers())
    }
}

/// `pull <repository>`: pulls the checked-out branch, as Pull does.
@objc(GitPullCommand)
final class GitPullCommand: GitRepositoryCommand {
    override var operation: String { "pulled" }
    @MainActor override func request(in entry: GitScripting.Entry) -> (GitWindowSession.Request, GitScriptAnswers)? {
        (.pull, GitScriptAnswers())
    }
}

/// `push <repository>`: pushes the checked-out branch, setting its upstream
/// the first time, as Push does.
@objc(GitPushCommand)
final class GitPushCommand: GitRepositoryCommand {
    override var operation: String { "pushed" }
    @MainActor override func request(in entry: GitScripting.Entry) -> (GitWindowSession.Request, GitScriptAnswers)? {
        (.push, GitScriptAnswers())
    }
}

/// `stash <repository> [with message <text>]`: stashes the working copy's
/// changes, as Stash does.
@objc(GitStashCommand)
final class GitStashCommand: GitRepositoryCommand {
    override var operation: String { "stashed" }
    @MainActor override func request(in entry: GitScripting.Entry) -> (GitWindowSession.Request, GitScriptAnswers)? {
        let model = entry.session.model
        guard !model.staged.isEmpty || !model.unstaged.isEmpty else {
            refuse("the working copy has no changes.")
            return nil
        }
        return (.stash, GitScriptAnswers(texts: [[GitCommandTarget.text(self, "Message")]]))
    }
}

/// `pop stash <repository>`: applies and drops the newest stash, as Pop Stash does.
@objc(GitPopStashCommand)
final class GitPopStashCommand: GitRepositoryCommand {
    override var operation: String { "changed" }
    @MainActor override func request(in entry: GitScripting.Entry) -> (GitWindowSession.Request, GitScriptAnswers)? {
        guard !entry.session.model.stashes.isEmpty else {
            refuse("it has no stash to pop.")
            return nil
        }
        return (.popStash, GitScriptAnswers())
    }
}

/// `undo <repository>`: moves the branch back past its last action, as Undo
/// does. The command is the confirmation a dirty working copy asks for.
@objc(GitUndoCommand)
final class GitUndoCommand: GitRepositoryCommand {
    override var operation: String { "undone" }
    @MainActor override func request(in entry: GitScripting.Entry) -> (GitWindowSession.Request, GitScriptAnswers)? {
        guard entry.session.model.undoTarget != nil else {
            refuse("there is nothing to undo.")
            return nil
        }
        return (.undo, GitScriptAnswers())
    }
}

/// `create pull request <repository> titled <text> [with body <text>]
/// [targeting <branch>] [with drafting]`: opens a pull request for the
/// checked-out branch through `gh`, pushing the branch first when it has no
/// upstream or is ahead, as the Create Pull Request form does; answers the
/// new pull request.
@objc(GitCreatePullRequestCommand)
final class GitCreatePullRequestCommand: GitRepositoryCommand {
    override var operation: String { "given a pull request" }

    @MainActor override func request(in entry: GitScripting.Entry) -> (GitWindowSession.Request, GitScriptAnswers)? {
        guard entry.session.model.pullRequestList != nil else {
            refuse(GitPullRequestCommand.unavailable)
            return nil
        }
        let base = GitCommandTarget.text(self, "Base")
        let draft = GitPullRequestDraft(
            title: GitCommandTarget.text(self, "Title"), body: GitCommandTarget.text(self, "Body"),
            base: base.isEmpty ? nil : base, draft: GitCommandTarget.flag(self, "Draft"))
        return (.pullRequest(.create), GitScriptAnswers(draft: draft))
    }

    @MainActor override func result(in entry: GitScripting.Entry) -> Any? {
        guard let pullRequest = entry.session.model.pullRequestList?.headPullRequest else { return nil }
        return ScriptablePullRequest(repositoryID: entry.id, pullRequest: pullRequest)
    }
}

/// `refresh <repository>`: reads the repository again (refs, working copy,
/// history, operation) and answers once the window shows it.
@objc(GitRefreshCommand)
final class GitRefreshCommand: MainActorScriptCommandBase {
    @MainActor
    override func performMain() -> Any? {
        guard requireFeature(GitWindowFeature.self, unavailable: GitCommandTarget.unavailable) != nil else {
            return nil
        }
        guard let entry = GitCommandTarget.entry(GitCommandTarget.directObject(of: self)) else {
            GitCommandTarget.fail(self, GitCommandTarget.noRepository)
            return nil
        }
        suspendExecution()
        Task { @MainActor in
            await entry.session.refreshNow()
            self.resumeExecution(withResult: nil)
        }
        return nil
    }
}

// MARK: - Branch commands

/// `merge <git branch>`: merges the branch into the checked-out one, fast
/// forward allowed, as the branch's Merge Into menu item does. Conflicts stop
/// the merge for the window's conflict tools; `operation` then reads `merge`.
@objc(GitMergeCommand)
final class GitMergeCommand: MainActorScriptCommandBase {
    @MainActor
    override func performMain() -> Any? {
        guard requireFeature(GitWindowFeature.self, unavailable: GitCommandTarget.unavailable) != nil else {
            return nil
        }
        guard let branch = GitCommandTarget.directObject(of: self) as? ScriptableGitBranch,
              let entry = branch.entry, let ref = branch.currentRef else {
            GitCommandTarget.fail(self, "No such git branch: name one of a repository's git branches.")
            return nil
        }
        guard !ref.isHead else {
            ScriptingError.failed(class: GitScripting.Class.branch, operation: "merged",
                                  reason: "it is the checked-out branch.").report(to: self)
            return nil
        }
        GitScriptRunner.run(.ref(.merge(ref)), in: entry.session, for: self,
                            className: GitScripting.Class.branch, operation: "merged")
        return nil
    }
}

// MARK: - Pull request commands

/// What the pull request commands share: the pull request they name.
class GitPullRequestCommand: MainActorScriptCommandBase {

    static let unavailable = "pull requests need a GitHub remote and the gh command; this repository has none."
    static let noPullRequest = "No such pull request: name one of a repository's pull requests."

    @MainActor
    func act(on pullRequest: ScriptablePullRequest, in entry: GitScripting.Entry) -> Any? { nil }

    @MainActor
    override func performMain() -> Any? {
        guard requireFeature(GitWindowFeature.self, unavailable: GitCommandTarget.unavailable) != nil else {
            return nil
        }
        guard let pullRequest = GitCommandTarget.directObject(of: self) as? ScriptablePullRequest,
              let entry = pullRequest.entry else {
            GitCommandTarget.fail(self, Self.noPullRequest)
            return nil
        }
        return act(on: pullRequest, in: entry)
    }
}

/// `check out <pull request>`: checks out its branch through `gh pr
/// checkout`, as the pull request's Check Out button does.
@objc(GitCheckOutCommand)
final class GitCheckOutCommand: GitPullRequestCommand {
    @MainActor override func act(on pullRequest: ScriptablePullRequest, in entry: GitScripting.Entry) -> Any? {
        GitScriptRunner.run(.pullRequest(.checkout(pullRequest.pullRequest)), in: entry.session, for: self,
                            className: GitScripting.Class.pullRequest, operation: "checked out")
        return nil
    }
}

/// `show pull request <pull request>`: shows it in its window's centre pane,
/// as selecting its row does, without bringing the window forward.
@objc(GitShowPullRequestCommand)
final class GitShowPullRequestCommand: GitPullRequestCommand {
    @MainActor override func act(on pullRequest: ScriptablePullRequest, in entry: GitScripting.Entry) -> Any? {
        guard entry.session.sidebar.select(pullRequestNumber: pullRequest.number) else {
            ScriptingError.failed(class: GitScripting.Class.pullRequest, operation: "shown",
                                  reason: "its window no longer lists it.").report(to: self)
            return nil
        }
        return nil
    }
}

/// `open in browser <pull request>`: opens its page in the default browser,
/// which is not brought forward.
@objc(GitOpenInBrowserCommand)
final class GitOpenInBrowserCommand: GitPullRequestCommand {
    @MainActor override func act(on pullRequest: ScriptablePullRequest, in entry: GitScripting.Entry) -> Any? {
        GitScripting.sources.openURL(pullRequest.pullRequest.url)
        return nil
    }
}

// MARK: - Receivers

extension ScriptableGitRepository {
    /// `push git repository 1` and the other repository commands sent to a
    /// repository (the sdef's `responds-to`).
    @objc func handleScriptCommand(_ command: NSScriptCommand) -> Any? {
        GitCommandTarget.perform(command, for: self)
    }
}

extension ScriptableGitWindow {
    /// A repository command sent to a window acts on its repository.
    @objc func handleScriptCommand(_ command: NSScriptCommand) -> Any? {
        GitCommandTarget.perform(command, for: self)
    }
}

extension ScriptableGitBranch {
    /// `merge git branch "…"` sent to the branch.
    @objc func handleScriptCommand(_ command: NSScriptCommand) -> Any? {
        GitCommandTarget.perform(command, for: self)
    }
}

extension ScriptablePullRequest {
    /// `check out`, `show pull request` and `open in browser` sent to the pull request.
    @objc func handleScriptCommand(_ command: NSScriptCommand) -> Any? {
        GitCommandTarget.perform(command, for: self)
    }
}
