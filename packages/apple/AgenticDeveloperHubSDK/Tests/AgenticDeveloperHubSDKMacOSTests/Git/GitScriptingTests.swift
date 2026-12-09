import AppKit
import Foundation
import Testing
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// Stands in for FSEvents: the model refreshes itself after each action.
private final class ScriptingIdleWatcher: GitRepositoryWatching {
    func start(onChange: @escaping @Sendable (Set<GitRepositoryChange>) -> Void) {}
    func stop() {}
}

/// The Git windows' scripting (recipe `workspace/git/git-scripting`): the
/// collections read a window's model, and every write runs through the window's
/// funnel against a real repository in the temp directory, with the script's
/// answers in place of the window's sheets. `GitScripting.sources` is static, so
/// the suite runs serially and puts the default sources back after each test.
@Suite("Git scripting", .serialized)
@MainActor
struct GitScriptingTests {
    private static let epoch = 1_767_268_800
    private let client = GitClient(configuration: .tests)

    // MARK: Fixtures

    /// A repository with one commit on `main`, its window's session, and the
    /// scripting sources pointed at it alone.
    @MainActor
    private final class Fixture {
        let repository: GitTestRepository
        let model: GitRepositoryModel
        let session: GitWindowSession
        let id = UUID()
        var closed: [UUID] = []
        var opened: [URL] = []
        var openedURLs: [URL] = []

        @MainActor
        init(repository: GitTestRepository, client: GitClient) async {
            self.repository = repository
            model = GitRepositoryModel(root: repository.root, client: client, watcher: ScriptingIdleWatcher())
            await model.start()
            session = GitWindowSession(model: model, client: client, coloring: nil)
            for pane in [session.overviewPane, session.centre, session.commitPane] as [NSViewController] {
                pane.loadViewIfNeeded()
            }
            let entry = GitScripting.Entry(id: id, session: session, window: nil)
            GitScripting.sources = GitScripting.Sources(
                windows: { [entry] },
                open: { [unowned self] url in
                    self.opened.append(url)
                    return url.path.hasPrefix(repository.root.path) ? self.id : nil
                },
                close: { [unowned self] id in self.closed.append(id) },
                openURL: { [unowned self] url in self.openedURLs.append(url) })
        }

        var entry: GitScripting.Entry { GitScripting.Entry(id: id, session: session, window: nil) }
        var repositoryElement: ScriptableGitRepository { ScriptableGitRepository(entry: entry) }

        func tearDown() {
            GitScripting.sources = GitScripting.Sources()
            repository.tearDown()
        }
    }

    private func makeFixture() async throws -> Fixture {
        let repository = try await GitTestRepository.make(prefix: "git-scripting")
        try await commitFile(repository, "a.txt", "a\n", at: 100)
        return await Fixture(repository: repository, client: client)
    }

    private func commitFile(_ repository: GitTestRepository, _ name: String, _ text: String,
                            at offset: Int) async throws {
        try repository.write(text, to: name)
        try await repository.run(["add", "--", name])
        try await repository.commit("\(name) \(offset)", at: Self.epoch + offset)
    }

    private func headName(_ repository: GitTestRepository) async throws -> String {
        try await repository.run(["rev-parse", "--abbrev-ref", "HEAD"])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func branchExists(_ repository: GitTestRepository, _ name: String) async -> Bool {
        (try? await repository.run(["rev-parse", "--verify", "--quiet", "refs/heads/\(name)"])) != nil
    }

    private func branch(_ fixture: Fixture, _ name: String) throws -> ScriptableGitBranch {
        try #require(GitScripting.branches().first { $0.fullName == "refs/heads/\(name)" })
    }

    private func property(_ collection: ScriptableElementCollection, _ key: String) throws -> ScriptableProperty {
        try #require(collection.property(forKey: key))
    }

    private func thrown(_ body: () throws -> Void) -> ScriptingError? {
        do {
            try body()
            return nil
        } catch let error as ScriptingError {
            return error
        } catch {
            Issue.record("unexpected \(error)")
            return nil
        }
    }

    private func isFailure(_ error: ScriptingError?, _ fragment: String) -> Bool {
        guard case .failed(_, _, let reason)? = error else { return false }
        return reason.contains(fragment)
    }

    private static let commandDescription: (String, [String: Any]) -> NSScriptCommandDescription = { cls, args in
        NSScriptCommandDescription(
            suiteName: "Test", commandName: "test",
            dictionary: ["CommandClass": cls, "AppleEventCode": "test", "AppleEventClassCode": "Test",
                         "Arguments": args])!
    }

    private func command<C: GitRepositoryCommand>(_ type: C.Type, arguments: [String: Any] = [:]) -> C {
        let declared = Dictionary(uniqueKeysWithValues: arguments.keys.enumerated().map { index, key in
            (key, ["Type": arguments[key] is Bool ? "NSNumber<Bool>" : "NSString",
                   "AppleEventCode": "Ar\(String(format: "%02d", index))", "Optional": "YES"])
        })
        // A generic metatype cannot call a non-required init; the description builds its own class.
        // swiftlint:disable:next force_cast
        let command = Self.commandDescription(NSStringFromClass(type), declared).createCommandInstance() as! C
        command.arguments = arguments
        return command
    }

    // MARK: Reading

    @Test("settled waits for a refresh still running, so a read after it sees the change")
    func settledWaitsForARunningRefresh() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        await fixture.model.settled()
        try await fixture.repository.run(["branch", "overtaken"])
        let refresh = Task { @MainActor in await fixture.model.refresh([.refs]) }
        await Task.yield()
        await fixture.model.settled()
        #expect(fixture.model.refs.contains { $0.fullName == "refs/heads/overtaken" })
        await refresh.value
    }

    @Test("the collections read the window's model, with ids that carry the window")
    func collectionsRead() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        try fixture.repository.write("changed\n", to: "a.txt")
        await fixture.session.refreshNow()

        let window = try #require(GitScripting.windows().first)
        #expect(window.uniqueID == fixture.id.uuidString)
        #expect(window.gitPath == fixture.repository.root.path)
        let repository = try #require(GitScripting.repositories().first)
        #expect(repository.currentBranch == "main")
        #expect(repository.operation == "none")
        #expect(repository.busy == false)

        let main = try branch(fixture, "main")
        #expect(main.uniqueID == "\(fixture.id.uuidString):refs/heads/main")
        #expect(main.current)
        #expect(main.kind == "local")

        let change = try #require(GitScripting.changes().first)
        #expect(change.uniqueID == "\(fixture.id.uuidString):unstaged:a.txt")
        #expect(change.staged == false)

        let commit = try #require(GitScripting.commits().first)
        #expect(commit.subject == "a.txt 100")
        #expect(commit.uniqueID == "\(fixture.id.uuidString):\(commit.sha)")
        #expect(GitScripting.commitCollection().lookup?(commit.uniqueID) != nil)
        #expect(GitScripting.pullRequests().isEmpty)
    }

    // MARK: Windows

    @Test("make opens the window through the sources and waits for it; delete closes it")
    func windowMakeAndDelete() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        let collection = GitScripting.windowCollection()

        let made = try #require(try collection.make?(["gitPath": fixture.repository.root.path])
            as? ScriptableGitWindow)
        #expect(await made.whenStored() == nil)
        #expect(made.uniqueID == fixture.id.uuidString)
        #expect(fixture.opened.map(\.path) == [fixture.repository.root.path])

        let stray = try #require(try collection.make?(["gitPath": "/no/such/repository"]) as? ScriptableGitWindow)
        #expect(isFailure(await stray.whenStored(), "is not in a Git repository"))
        #expect(isFailure(thrown { _ = try collection.make?([:]) }, "path"))

        try collection.delete?(made)
        #expect(fixture.closed == [fixture.id])
        let path = try property(collection, "gitPath")
        #expect(thrown { try path.assign("/elsewhere", to: made, className: "git window") }
            == .readOnlyProperty(class: "git window", key: "gitPath"))
    }

    // MARK: Branches

    @Test("make new git branch creates and checks it out; a missing name or start point is refused")
    func branchMake() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        let collection = GitScripting.branchCollection()
        let container = fixture.repositoryElement

        let made = try #require(try collection.make?(["name": "topic", ScriptingRouter.makeContainerKey: container])
            as? ScriptableGitBranch)
        #expect(await made.whenStored() == nil)
        #expect(try await headName(fixture.repository) == "topic")
        #expect(made.current)

        #expect(isFailure(thrown {
            _ = try collection.make?(["name": " ", ScriptingRouter.makeContainerKey: container])
        }, "name"))
        #expect(isFailure(thrown {
            _ = try collection.make?(["name": "x", "startPoint": "nope", ScriptingRouter.makeContainerKey: container])
        }, "nope"))
        #expect(await branchExists(fixture.repository, "x") == false)
    }

    @Test("make with a start point branches from it")
    func branchMakeFromStartPoint() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        let collection = GitScripting.branchCollection()

        let made = try #require(try collection.make?([
            "name": "from-main", "startPoint": "main", ScriptingRouter.makeContainerKey: fixture.repositoryElement
        ]) as? ScriptableGitBranch)
        #expect(await made.whenStored() == nil)
        #expect(await branchExists(fixture.repository, "from-main"))
    }

    @Test("delete removes a branch and refuses the checked-out one")
    func branchDelete() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        try await fixture.repository.run(["branch", "old"])
        await fixture.session.refreshNow()
        let collection = GitScripting.branchCollection()

        #expect(isFailure(thrown { try collection.delete?(try branch(fixture, "main")) }, "checked out"))
        let old = try branch(fixture, "old")
        try collection.delete?(old)
        #expect(await old.whenStored() == nil)
        #expect(await branchExists(fixture.repository, "old") == false)
        #expect(await branchExists(fixture.repository, "main"))
    }

    @Test("deleting an unmerged branch declines the window's second confirmation and reports it")
    func branchDeleteUnmerged() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        try await fixture.repository.run(["checkout", "-q", "-b", "side"])
        try await commitFile(fixture.repository, "b.txt", "b\n", at: 200)
        try await fixture.repository.run(["checkout", "-q", "main"])
        await fixture.session.refreshNow()

        let side = try branch(fixture, "side")
        try GitScripting.branchCollection().delete?(side)
        #expect(await side.whenStored() != nil)
        #expect(await branchExists(fixture.repository, "side"))
    }

    @Test("setting current checks a branch out; false is refused")
    func branchCurrent() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        try await fixture.repository.run(["branch", "other"])
        await fixture.session.refreshNow()
        let current = try property(GitScripting.branchCollection(), "current")
        let other = try branch(fixture, "other")

        #expect(isFailure(thrown { try current.assign(false, to: other, className: "git branch") }, "check out"))
        try current.assign(true, to: other, className: "git branch")
        #expect(await other.whenStored() == nil)
        #expect(try await headName(fixture.repository) == "other")
    }

    @Test("setting name renames a local branch")
    func branchRename() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        try await fixture.repository.run(["branch", "before"])
        await fixture.session.refreshNow()
        let name = try property(GitScripting.branchCollection(), "name")
        let before = try branch(fixture, "before")

        #expect(isFailure(thrown { try name.assign("  ", to: before, className: "git branch") }, "empty"))
        try name.assign("after", to: before, className: "git branch")
        #expect(await before.whenStored() == nil)
        #expect(await branchExists(fixture.repository, "after"))
        #expect(await branchExists(fixture.repository, "before") == false)
        #expect(before.fullName == "refs/heads/after")
    }

    // MARK: Changes

    @Test("setting staged stages and unstages; delete discards an unstaged change and refuses a staged one")
    func changes() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        try fixture.repository.write("changed\n", to: "a.txt")
        await fixture.session.refreshNow()
        let collection = GitScripting.changeCollection()
        let staged = try property(collection, "staged")

        let unstaged = try #require(GitScripting.changes().first)
        try staged.assign(true, to: unstaged, className: "git change")
        #expect(await unstaged.whenStored() == nil)
        #expect(fixture.model.staged.map(\.path) == ["a.txt"])

        let stagedChange = try #require(GitScripting.changes().first { $0.staged })
        #expect(isFailure(thrown { try collection.delete?(stagedChange) }, "unstage it first"))
        try staged.assign(false, to: stagedChange, className: "git change")
        #expect(await stagedChange.whenStored() == nil)
        #expect(fixture.model.staged.isEmpty)

        let again = try #require(GitScripting.changes().first { !$0.staged })
        try collection.delete?(again)
        #expect(await again.whenStored() == nil)
        #expect(try String(contentsOf: fixture.repository.root.appendingPathComponent("a.txt"), encoding: .utf8)
            == "a\n")
        #expect(isFailure(thrown { try collection.delete?(again) }, "gone"))
    }

    // MARK: The runner and its presenter

    @Test("a write while the window acts is refused at once as busy")
    func busyRefusal() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        try fixture.repository.write("changed\n", to: "a.txt")
        await fixture.session.refreshNow()

        let first = try GitScriptRunner.run(
            .workingCopy(.stageAll), in: fixture.session, className: "git repository", operation: "staged")
        #expect(thrown {
            _ = try GitScriptRunner.run(.fetch, in: fixture.session, className: "git repository", operation: "fetched")
        } == .failed(class: "git repository", operation: "fetched", reason: GitScriptRunner.busy))
        #expect(await first.value == nil)
        #expect(fixture.session.presenter == nil, "the window's own presenter is back")
    }

    @Test("the script's presenter answers in order and records what it cannot answer")
    func presenterAnswers() async {
        let presenter = GitScriptPresenter(GitScriptAnswers(texts: [["one"]]))
        let request = GitTextRequest(title: "New Branch", message: "", fields: [], actionTitle: "Create")
        #expect(await presenter.askForText(request) == ["one"])
        #expect(await presenter.askForText(request) == nil)
        #expect(presenter.failure?.contains("New Branch") == true)

        let confirming = GitScriptPresenter(GitScriptAnswers())
        let confirmation = GitConfirmation(
            title: "Delete", message: "Really?", actionTitle: "Delete", isDestructive: true)
        #expect(await confirming.confirm(confirmation))
        #expect(await confirming.confirm(confirmation) == false)
        #expect(confirming.failure?.contains("does not answer") == true)

        let rebasing = GitScriptPresenter(GitScriptAnswers())
        #expect(await rebasing.editRebase(GitRebasePlan(onto: "main", entries: [])) == nil)
        #expect(rebasing.failure?.contains("interactive rebase") == true)
    }

    @Test("the pull request form takes the script's draft, filling what it left empty")
    func presenterPullRequestForm() async {
        let none = GitScriptPresenter(GitScriptAnswers())
        #expect(await none.createPullRequest(head: "topic", defaultTitle: "T", defaultBody: "B", bases: []) == nil)
        #expect(none.failure != nil)

        let draft = GitPullRequestDraft(title: "", body: "", base: "main", draft: true)
        let filled = GitScriptPresenter(GitScriptAnswers(draft: draft))
        let answer = await filled.createPullRequest(head: "topic", defaultTitle: "T", defaultBody: "B", bases: [])
        #expect(answer?.title == "T")
        #expect(answer?.body == "B")
        #expect(answer?.base == "main")
        #expect(answer?.draft == true)
    }

    // MARK: Commands

    @Test("commit, stash, pop stash, undo and create pull request refuse what the window would")
    func commandRefusals() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        let entry = fixture.entry

        let noMessage = command(GitCommitCommand.self)
        #expect(noMessage.request(in: entry) == nil)
        #expect(noMessage.scriptErrorNumber == Int(errAEEventFailed))
        #expect(noMessage.scriptErrorString?.contains("commit message") == true)

        let nothingStaged = command(GitCommitCommand.self, arguments: ["Message": "m"])
        #expect(nothingStaged.request(in: entry) == nil)
        #expect(nothingStaged.scriptErrorString?.contains("nothing is staged") == true)

        let stash = command(GitStashCommand.self)
        #expect(stash.request(in: entry) == nil)
        #expect(stash.scriptErrorString?.contains("no changes") == true)

        let pop = command(GitPopStashCommand.self)
        #expect(pop.request(in: entry) == nil)
        #expect(pop.scriptErrorString?.contains("no stash") == true)

        let pullRequest = command(GitCreatePullRequestCommand.self, arguments: ["Title": "t"])
        #expect(pullRequest.request(in: entry) == nil)
        #expect(pullRequest.scriptErrorString?.contains(GitPullRequestCommand.unavailable) == true)
    }

    @Test("commit runs through the funnel and answers the new commit")
    func commitCommand() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        try fixture.repository.write("changed\n", to: "a.txt")
        try await fixture.repository.run(["add", "--", "a.txt"])
        await fixture.session.refreshNow()
        let commit = command(GitCommitCommand.self, arguments: ["Message": "scripted"])

        let (request, answers) = try #require(commit.request(in: fixture.entry))
        let task = try GitScriptRunner.run(
            request, in: fixture.session, className: "git repository", operation: commit.operation, answers: answers)
        #expect(await task.value == nil)
        let made = try #require(commit.result(in: fixture.entry) as? ScriptableGitCommit)
        #expect(made.subject == "scripted")
    }

    @Test("stash takes the script's message, and pop stash brings the change back")
    func stashAndPop() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        try fixture.repository.write("changed\n", to: "a.txt")
        await fixture.session.refreshNow()

        let stash = command(GitStashCommand.self, arguments: ["Message": "kept"])
        let (stashRequest, stashAnswers) = try #require(stash.request(in: fixture.entry))
        let stashTask = try GitScriptRunner.run(stashRequest, in: fixture.session, className: "git repository",
                                                operation: stash.operation, answers: stashAnswers)
        #expect(await stashTask.value == nil)
        let list = try await fixture.repository.run(["stash", "list"])
        #expect(list.contains("kept"))
        #expect(fixture.model.unstaged.isEmpty)

        let pop = command(GitPopStashCommand.self)
        let (popRequest, popAnswers) = try #require(pop.request(in: fixture.entry))
        let popTask = try GitScriptRunner.run(popRequest, in: fixture.session, className: "git repository",
                                              operation: pop.operation, answers: popAnswers)
        #expect(await popTask.value == nil)
        #expect(fixture.model.unstaged.map(\.path) == ["a.txt"])
    }

    @Test("a command's target is a repository, a branch, a change or an id")
    func commandTargets() async throws {
        let fixture = try await makeFixture()
        defer { fixture.tearDown() }
        #expect(GitCommandTarget.entry(fixture.repositoryElement)?.id == fixture.id)
        #expect(GitCommandTarget.entry(try branch(fixture, "main"))?.id == fixture.id)
        #expect(GitCommandTarget.entry(fixture.id.uuidString)?.id == fixture.id)
        #expect(GitCommandTarget.entry("\(fixture.id.uuidString):refs/heads/main")?.id == fixture.id)
        #expect(GitCommandTarget.entry(UUID().uuidString) == nil)
    }
}
