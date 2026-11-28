import CoreServices
import Foundation
import Testing
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// Stands in for FSEvents: records `start` and fires whatever change set a test hands it.
private final class FakeWatcher: GitRepositoryWatching {
    private(set) var started = false
    private(set) var stopped = false
    private var onChange: (@Sendable (Set<GitRepositoryChange>) -> Void)?

    func start(onChange: @escaping @Sendable (Set<GitRepositoryChange>) -> Void) {
        started = true
        self.onChange = onChange
    }

    func stop() {
        stopped = true
        onChange = nil
    }

    func fire(_ changes: Set<GitRepositoryChange>) {
        onChange?(changes)
    }
}

/// Collects `onChange` calls from the real watcher's debounce, which arrive on the main queue.
private final class ChangeRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [Set<GitRepositoryChange>] = []

    func record(_ changes: Set<GitRepositoryChange>) {
        lock.withLock { recorded.append(changes) }
    }

    var calls: [Set<GitRepositoryChange>] {
        lock.withLock { recorded }
    }
}

@Suite("GitRepositoryModel and its watcher")
@MainActor
struct GitRepositoryModelTests {
    private static let epoch = 1_767_268_800
    private let client = GitClient(configuration: .tests)

    private func makeModel(_ repository: GitTestRepository) -> (GitRepositoryModel, FakeWatcher) {
        let watcher = FakeWatcher()
        return (GitRepositoryModel(root: repository.root, client: client, watcher: watcher), watcher)
    }

    private func commitFile(_ repository: GitTestRepository, _ name: String, at offset: Int) async throws {
        try repository.write("\(name)\n", to: name)
        try await repository.run(["add", "--", name])
        try await repository.commit(name, at: Self.epoch + offset)
    }

    @Test("start starts the watcher and loads refs, history with graph rows, and the working copy")
    func startLoadsRefsHistoryAndStatus() async throws {
        let repository = try await GitTestRepository.make(prefix: "git-repository-model")
        defer { repository.tearDown() }
        try await commitFile(repository, "one.txt", at: 100)
        try await commitFile(repository, "two.txt", at: 200)
        try await repository.run(["tag", "v1"])
        try repository.write("staged\n", to: "staged.txt")
        try await repository.run(["add", "--", "staged.txt"])
        try repository.write("loose\n", to: "loose.txt")

        let (model, watcher) = makeModel(repository)
        await model.start()

        #expect(watcher.started)
        #expect(model.refs.map(\.name) == ["main", "v1"])
        #expect(model.refs.first?.isHead == true)
        #expect(model.commits.map(\.subject) == ["two.txt", "one.txt"])
        #expect(model.graphRows.count == 2)
        #expect(model.staged == [GitFileChange(path: "staged.txt", status: .added)])
        #expect(model.unstaged == [GitFileChange(path: "loose.txt", status: .untracked)])
        #expect(model.unstaged.first?.isUntracked == true)
        #expect(model.stashes.isEmpty)
        #expect(model.submodules.isEmpty)
        #expect(model.worktrees.count == 1)
    }

    @Test("loadMore pages history and appends graph rows from the same layout")
    func historyPagesAppendGraphRows() async throws {
        let repository = try await GitTestRepository.make(prefix: "git-repository-model")
        defer { repository.tearDown() }
        try await commitFile(repository, "c1.txt", at: 100)
        try await commitFile(repository, "c2.txt", at: 200)
        try await repository.run(["switch", "-c", "side"])
        try await commitFile(repository, "c3.txt", at: 300)
        try await repository.run(["switch", "main"])
        try await commitFile(repository, "c4.txt", at: 400)
        try await repository.run(["merge", "--no-ff", "side", "-m", "c5"],
                                 environment: GitTestRepository.dated(Self.epoch + 500))

        let (model, _) = makeModel(repository)
        await model.start()
        var query = GitLogQuery()
        query.limit = 2
        await model.setQuery(query)
        #expect(model.query == query)
        #expect(model.commits.count == 2)
        await model.loadMore()
        #expect(model.commits.count == 4)
        await model.loadMore()
        #expect(model.commits.count == 5)
        await model.loadMore()
        #expect(model.commits.count == 5)

        let whole = try await client.log(GitLogQuery(), in: repository.root)
        #expect(model.commits.map(\.id) == whole.map(\.id))
        var layout = CommitGraphLayout<String>()
        #expect(model.graphRows == layout.append(whole.map { (id: $0.id, parents: $0.parents) }))
        #expect(model.commit(whole[2].id) == whole[2])
        #expect(model.commit("0000") == nil)
    }

    @Test("refs(at:) joins refs to the commit they target")
    func refsAtCommitJoinsByTarget() async throws {
        let repository = try await GitTestRepository.make(prefix: "git-repository-model")
        defer { repository.tearDown() }
        try await commitFile(repository, "one.txt", at: 100)
        let first = try await repository.sha("HEAD")
        try await commitFile(repository, "two.txt", at: 200)
        let tip = try await repository.sha("HEAD")
        try await repository.run(["tag", "v1"])
        try await repository.run(["tag", "-a", "v2", "-m", "two"],
                                 environment: GitTestRepository.dated(Self.epoch + 200))
        try await repository.run(["branch", "old", first])

        let (model, _) = makeModel(repository)
        await model.start()

        #expect(model.refs(at: tip).map(\.name) == ["main", "v1", "v2"])
        #expect(model.refs(at: first).map(\.name) == ["old"])
        #expect(model.refs(at: "0000").isEmpty)
    }

    @Test("a refs change from the watcher after an outside checkout refreshes the refs")
    func externalBranchSwitchRefreshes() async throws {
        let repository = try await GitTestRepository.make(prefix: "git-repository-model")
        defer { repository.tearDown() }
        try await commitFile(repository, "one.txt", at: 100)

        let (model, watcher) = makeModel(repository)
        await model.start()
        #expect(model.refs.map(\.name) == ["main"])

        try await repository.run(["checkout", "-b", "x"])
        var token: AnyObject?
        typealias Waiter = CheckedContinuation<Set<GitRepositoryChange>, Never>
        let changes = await withCheckedContinuation { (continuation: Waiter) in
            var resumed = false
            token = model.observe { changes in
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: changes)
            }
            watcher.fire([.refs])
        }
        _ = token

        #expect(changes == [.refs])
        #expect(model.refs.first { $0.name == "x" }?.isHead == true)
        #expect(model.refs.first { $0.name == "main" }?.isHead == false)
    }

    @Test("an orphan gitlink fails only the submodule list: refs, stashes and worktrees still load")
    func orphanGitlinkKeepsTheOtherRefSources() async throws {
        let repository = try await GitTestRepository.make(prefix: "git-repository-model")
        defer { repository.tearDown() }
        try await commitFile(repository, "one.txt", at: 100)
        let tip = try await repository.sha("HEAD")
        // A gitlink with no .gitmodules entry: `git submodule status` exits non-zero on it.
        // The .gitmodules (naming some other submodule) has to exist, or the client knows
        // there are no submodules without asking git.
        try repository.write("[submodule \"other\"]\n\tpath = other\n\turl = ./other\n", to: ".gitmodules")
        try await repository.run(["add", ".gitmodules"])
        try await repository.run(["update-index", "--add", "--cacheinfo", "160000,\(tip),vendor/orphan"])
        try await repository.commit("orphan", at: Self.epoch + 200)
        try await repository.run(["tag", "v1"])
        try repository.write("stashed\n", to: "one.txt")
        try await repository.run(["stash", "push", "-m", "kept"],
                                 environment: GitTestRepository.dated(Self.epoch + 300))
        await #expect(throws: GitClientError.self) { try await client.submodules(in: repository.root) }

        let (model, _) = makeModel(repository)
        var notified: [Set<GitRepositoryChange>] = []
        let token = model.observe { notified.append($0) }
        await model.start()
        _ = token

        #expect(model.refs.map(\.name) == ["main", "v1"])
        #expect(model.stashes.count == 1)
        #expect(model.worktrees.count == 1)
        #expect(model.submodules.isEmpty)
        #expect(model.refs(at: try await repository.sha("HEAD")).map(\.name) == ["main", "v1"])
        #expect(notified.contains { $0.contains(.refs) })
    }

    @Test("an unborn repository loads an empty history and lists its files")
    func unbornRepositoryLoadsEmptyHistory() async throws {
        let repository = try await GitTestRepository.make(prefix: "git-repository-model")
        defer { repository.tearDown() }
        try repository.write("a\n", to: "a b.txt")

        let (model, _) = makeModel(repository)
        await model.start()

        #expect(model.commits.isEmpty)
        #expect(model.graphRows.isEmpty)
        #expect(model.refs.isEmpty)
        #expect(model.staged.isEmpty)
        #expect(model.unstaged == [GitFileChange(path: "a b.txt", status: .untracked)])
        await model.loadMore()
        #expect(model.commits.isEmpty)
    }

    @Test("a repository deleted underneath keeps its last state and nothing throws")
    func deletedRepositoryKeepsLastStateAndDoesNotThrow() async throws {
        let repository = try await GitTestRepository.make(prefix: "git-repository-model")
        defer { repository.tearDown() }
        try await commitFile(repository, "one.txt", at: 100)
        try repository.write("changed\n", to: "one.txt")

        let (model, _) = makeModel(repository)
        await model.start()
        let refs = model.refs
        let commits = model.commits
        let rows = model.graphRows
        let unstaged = model.unstaged
        #expect(unstaged == [GitFileChange(path: "one.txt", status: .modified)])

        var notified: [Set<GitRepositoryChange>] = []
        let token = model.observe { notified.append($0) }
        repository.tearDown()
        await model.refresh([.refs, .history, .workingCopy, .operation])
        _ = token

        #expect(model.refs == refs)
        #expect(model.commits == commits)
        #expect(model.graphRows == rows)
        #expect(model.unstaged == unstaged)
        #expect(notified.isEmpty)
    }

    @Test("an operation change from the watcher after an outside conflicting merge loads the operation state")
    func externalMergeLoadsOperationState() async throws {
        let repository = try await GitTestRepository.make(prefix: "git-repository-model")
        defer { repository.tearDown() }
        try repository.write("base\n", to: "a.txt")
        try await repository.run(["add", "a.txt"])
        try await repository.commit("base", at: Self.epoch + 100)
        try await repository.run(["switch", "-q", "-c", "topic"])
        try repository.write("topic\n", to: "a.txt")
        try await repository.run(["add", "a.txt"])
        try await repository.commit("topic", at: Self.epoch + 200)
        try await repository.run(["switch", "-q", "main"])
        try repository.write("main\n", to: "a.txt")
        try await repository.run(["add", "a.txt"])
        try await repository.commit("main", at: Self.epoch + 300)
        let theirs = try await repository.sha("topic")

        let (model, watcher) = makeModel(repository)
        await model.start()
        #expect(model.operationState == .none)

        await #expect(throws: GitTestRepository.CommandFailed.self) {
            try await repository.run(["merge", "--no-edit", "topic"])
        }
        var token: AnyObject?
        typealias Waiter = CheckedContinuation<Set<GitRepositoryChange>, Never>
        let changes = await withCheckedContinuation { (continuation: Waiter) in
            var resumed = false
            token = model.observe { changes in
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: changes)
            }
            watcher.fire([.operation])
        }
        _ = token

        #expect(changes.contains(.operation))
        #expect(model.operationState == .merging(head: theirs))
    }

    @Test("the watcher sorts paths into kinds of change")
    func watcherClassifiesPaths() {
        let classify = GitRepositoryWatcher.classify(relativePath:)
        #expect(classify(".git/HEAD") == [.refs, .history])
        #expect(classify(".git/refs/heads/main") == [.refs, .history])
        #expect(classify(".git/refs/stash") == [.refs, .history])
        #expect(classify(".git/packed-refs") == [.refs, .history])
        #expect(classify(".git/index") == [.workingCopy])
        #expect(classify(".git/MERGE_HEAD") == [.operation])
        #expect(classify(".git/CHERRY_PICK_HEAD") == [.operation])
        #expect(classify(".git/rebase-merge") == [.operation])
        #expect(classify(".git/rebase-merge/done") == [.operation])
        #expect(classify(".git/rebase-apply/next") == [.operation])
        #expect(classify(".git/REVERT_HEAD") == [.operation])
        #expect(classify(".git/sequencer") == [.operation])
        #expect(classify(".git/sequencer/todo") == [.operation])
        #expect(classify(".git/REVERT_HEAD.lock").isEmpty)
        #expect(classify(".git/worktrees/other") == [.refs])
        #expect(classify(".git/worktrees/other/HEAD") == [.refs])
        #expect(classify(".git/worktrees/other/index").isEmpty)
        #expect(classify(".git/worktrees/other/HEAD.lock").isEmpty)
        #expect(classify(".git/objects/ab/cdef").isEmpty)
        #expect(classify(".git/index.lock").isEmpty)
        #expect(classify(".git/refs/heads/main.lock").isEmpty)
        #expect(classify(".git/config").isEmpty)
        #expect(classify(".git/logs/HEAD").isEmpty)
        #expect(classify(".git").isEmpty)
        #expect(classify("src/a.swift") == [.workingCopy])
        #expect(classify(".gitignore") == [.workingCopy])
        #expect(classify(".github/workflows/ci.yml") == [.workingCopy])
        #expect(classify("dir/HEAD") == [.workingCopy])
        #expect(classify("") == [.workingCopy])
    }

    @Test("the watcher writes git-directory and common-directory paths as .git/<path>")
    func watcherRelativePaths() {
        let relative = { (path: String) in
            GitRepositoryWatcher.relativePath(of: path, root: "/r/wt", gitDirectory: "/r/main/.git/worktrees/wt",
                                              commonDirectory: "/r/main/.git")
        }
        #expect(relative("/r/main/.git/worktrees/wt/HEAD") == ".git/HEAD")
        #expect(relative("/r/main/.git/worktrees/wt/index") == ".git/index")
        #expect(relative("/r/main/.git/refs/heads/x") == ".git/refs/heads/x")
        #expect(relative("/r/wt/src/a b.swift") == "src/a b.swift")
        #expect(relative("/r/wt") == "")
        #expect(relative("/r/wtx/a") == nil)
        #expect(relative("/elsewhere") == nil)
    }

    @Test("a file system watcher keeps each root once and drops a root inside another")
    func fileSystemWatcherDistinctRoots() {
        #expect(FileSystemWatcher.distinctRoots(["/r/wt", "/r/wt/.git", "/r/wt/.git"]) == ["/r/wt"])
        #expect(FileSystemWatcher.distinctRoots(["/r/wt", "/r/main/.git/worktrees/wt", "/r/main/.git"])
            == ["/r/wt", "/r/main/.git"])
        #expect(FileSystemWatcher.distinctRoots(["/r/wt", "/r/wtx"]) == ["/r/wt", "/r/wtx"])
    }

    @Test("the watcher reports the union of a burst once, after the quiet period")
    func watcherDebouncesIntoOneUnion() async throws {
        let watcher = GitRepositoryWatcher(root: URL(fileURLWithPath: "/r/wt"),
                                           gitDirectory: URL(fileURLWithPath: "/r/wt/.git"),
                                           commonDirectory: URL(fileURLWithPath: "/r/wt/.git"))
        let recorder = ChangeRecorder()
        watcher.onChange = { recorder.record($0) }
        watcher.receive(paths: ["/r/wt/.git/index"])
        watcher.receive(paths: ["/r/wt/.git/objects/ab/cd", "/r/wt/.git/index.lock"])
        watcher.receive(paths: ["/r/wt/.git/refs/heads/main"])
        try await Task.sleep(for: .milliseconds(100))
        #expect(recorder.calls.isEmpty)
        try await waitForCalls(recorder, count: 1)
        #expect(recorder.calls == [[.workingCopy, .refs, .history]])

        watcher.receive(paths: ["/r/wt/.git/config"])
        try await Task.sleep(for: .seconds(GitRepositoryWatcher.defaultQuietPeriod * 2))
        #expect(recorder.calls.count == 1)
    }

    @Test("a rescan of the repository, or of a directory above it, reports every kind of change once")
    func watcherReportsEverythingForARescan() async throws {
        let watcher = GitRepositoryWatcher(root: URL(fileURLWithPath: "/r/wt"),
                                           gitDirectory: URL(fileURLWithPath: "/r/main/.git/worktrees/wt"),
                                           commonDirectory: URL(fileURLWithPath: "/r/main/.git"),
                                           quietPeriod: Self.shortQuietPeriod)
        let recorder = ChangeRecorder()
        watcher.onChange = { recorder.record($0) }

        // fseventsd dropped the git directory's events: as an ordinary path it means nothing.
        watcher.receive(rescanOf: ["/r/main/.git/worktrees/wt/"])
        try await waitForCalls(recorder, count: 1)
        #expect(recorder.calls == [[.refs, .history, .workingCopy, .operation]])

        // A rescan of the whole volume, as after a kernel drop, covers the repository too.
        watcher.receive(rescanOf: ["/"])
        try await waitForCalls(recorder, count: 2)
        #expect(recorder.calls.count == 2)
        #expect(recorder.calls.last == [.refs, .history, .workingCopy, .operation])

        // One inside the working tree is still a rescan of part of it, but only
        // of the working copy: refs, history and operations live in the git directories.
        watcher.receive(rescanOf: ["/r/wt/src/"])
        try await waitForCalls(recorder, count: 3)
        #expect(recorder.calls.count == 3)
        #expect(recorder.calls.last == [.workingCopy])

        // The working tree's own root may cover anything in it: everything again.
        watcher.receive(rescanOf: ["/r/wt"])
        try await waitForCalls(recorder, count: 4)
        #expect(recorder.calls.count == 4)
        #expect(recorder.calls.last == [.refs, .history, .workingCopy, .operation])

        // A sibling whose name only starts the same, or anywhere else, is not the repository.
        watcher.receive(rescanOf: ["/r/wtx/", "/elsewhere/"])
        try await Task.sleep(for: .seconds(Self.shortQuietPeriod * 4))
        #expect(recorder.calls.count == 4)
    }

    @Test("a rescan under an in-tree build folder reloads only the working copy")
    func watcherReloadsOnlyTheWorkingCopyForABuildFolderRescan() async throws {
        let watcher = GitRepositoryWatcher(root: URL(fileURLWithPath: "/r/wt"),
                                           gitDirectory: URL(fileURLWithPath: "/r/wt/.git"),
                                           commonDirectory: URL(fileURLWithPath: "/r/wt/.git"),
                                           quietPeriod: Self.shortQuietPeriod)
        let recorder = ChangeRecorder()
        watcher.onChange = { recorder.record($0) }

        watcher.receive(rescanOf: ["/r/wt/build/", "/r/wt/build/Products/"])
        try await waitForCalls(recorder, count: 1)
        #expect(recorder.calls == [[.workingCopy]])

        // Inside the in-tree git directory is still everything.
        watcher.receive(rescanOf: ["/r/wt/.git/refs/"])
        try await waitForCalls(recorder, count: 2)
        #expect(recorder.calls.last == [.refs, .history, .workingCopy, .operation])
    }

    @Test("a file system watcher asks for the root-changed events its rescan flags count on")
    func fileSystemWatcherWatchesItsRoots() {
        #expect(FileSystemWatcher.createFlags & FSEventStreamCreateFlags(kFSEventStreamCreateFlagWatchRoot) != 0)
        #expect(FileSystemWatcher.rescanFlags & FSEventStreamEventFlags(kFSEventStreamEventFlagRootChanged) != 0)
        #expect(FileSystemWatcher.createFlags & FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents) != 0)
    }

    @Test("a watcher over many roots can drop WatchRoot, which holds a descriptor per path component")
    func fileSystemWatcherCanSkipWatchingRoots() {
        let flags = FileSystemWatcher.createFlags(watchingRoots: false)
        #expect(flags & FSEventStreamCreateFlags(kFSEventStreamCreateFlagWatchRoot) == 0)
        #expect(flags & FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents) != 0)
        #expect(FileSystemWatcher.createFlags(watchingRoots: true) == FileSystemWatcher.createFlags)
    }

    @Test("a file system watcher sends rescans to their own handler, and every path to one without")
    func fileSystemWatcherPartitionsRescans() {
        let rescan = FSEventStreamEventFlags(
            kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagUserDropped)
        let plain = FSEventStreamEventFlags(kFSEventStreamEventFlagItemModified | kFSEventStreamEventFlagItemIsFile)
        let split = FileSystemWatcher.partition(
            paths: ["/r/a", "/r/.git/objects/x", "/r/", "/r/b"], flags: [plain, rescan, rescan, plain],
            excludedPrefixes: ["/r/.git/objects"], separatingRescans: true
        )
        #expect(split.changed == ["/r/a", "/r/b"])
        #expect(split.rescan == ["/r/"])

        let together = FileSystemWatcher.partition(
            paths: ["/r/a", "/r/"], flags: [plain, rescan], excludedPrefixes: [], separatingRescans: false
        )
        #expect(together.changed == ["/r/a", "/r/"])
        #expect(together.rescan.isEmpty)
    }

    @Test("the real watcher reports refs for a branch switch in a repository under the temporary directory")
    func realWatcherReportsCheckoutUnderTemporaryDirectory() async throws {
        // The temporary directory is under /var -> /private/var: FSEvents reports the
        // /private spelling, so this fails unless the roots are canonicalised to match.
        let repository = try await GitTestRepository.make(prefix: "git-repository-watcher")
        defer { repository.tearDown() }
        try await commitFile(repository, "one.txt", at: 100)
        let gitDirectory = repository.url(".git")
        let watcher = GitRepositoryWatcher(root: repository.root, gitDirectory: gitDirectory,
                                           commonDirectory: gitDirectory)
        defer { watcher.stop() }
        let recorder = ChangeRecorder()
        watcher.start { recorder.record($0) }

        // FSEvents goes through fseventsd, which on a loaded machine runs seconds
        // behind: events from creating the repository (`.git/HEAD`, `.git/refs`)
        // can arrive after the stream starts and would pass this test without the
        // checkout. A sentinel the watcher reports as an operation marks the point
        // the stream has caught up to; only reports after it count.
        let sentinel = gitDirectory.appendingPathComponent("sequencer")
        try FileManager.default.createDirectory(at: sentinel, withIntermediateDirectories: true)
        try "sentinel\n".write(to: sentinel.appendingPathComponent("todo"), atomically: false, encoding: .utf8)
        try await waitForReport(from: recorder, after: 0) { $0.contains(.operation) }
        try FileManager.default.removeItem(at: sentinel)
        let caughtUp = recorder.calls.count

        try await repository.run(["checkout", "-b", "x"])
        try await waitForReport(from: recorder, after: caughtUp) { $0.contains(.refs) }
        #expect(recorder.calls.dropFirst(caughtUp).contains { $0.contains(.refs) })
    }

    /// The quiet period for watcher tests that are not about its length.
    static let shortQuietPeriod: TimeInterval = 0.05

    /// Waits until the recorder holds `count` reports. The bound is only a backstop
    /// for a watcher that never reports; a passing run returns once the report lands.
    private func waitForCalls(_ recorder: ChangeRecorder, count: Int) async throws {
        let deadline = Date().addingTimeInterval(10)
        while recorder.calls.count < count, Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// Waits until a report after the first `skip` satisfies `matches`. The bound is
    /// only a backstop for a watcher that never reports: fseventsd's latency under
    /// load is not bounded, and a passing run returns as soon as the report lands.
    private func waitForReport(from recorder: ChangeRecorder, after skip: Int,
                               matching matches: (Set<GitRepositoryChange>) -> Bool) async throws {
        let deadline = Date().addingTimeInterval(60)
        while !recorder.calls.dropFirst(skip).contains(where: matches), Date() < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    @Test("the git and common directories the deferred watcher asks for are read one call each, whole")
    func deferredWatcherReadsEachDirectoryWhole() async throws {
        // A newline in the repository's own path, which one call naming both options
        // and splitting its output on newlines misread.
        let repository = try await GitTestRepository.make(prefix: "git-repository\nmodel")
        defer { repository.tearDown() }
        try await commitFile(repository, "one.txt", at: 100)

        let gitDirectory = try await client.gitDirectory(of: repository.root)
        let common = try await client.commonDirectory(of: repository.root)

        let realGit = repository.url(".git").resolvingSymlinksInPath().path
        #expect(realGit.contains("\n"))
        #expect(gitDirectory.resolvingSymlinksInPath().path == realGit)
        #expect(common.resolvingSymlinksInPath().path == realGit)
    }

    /// The fakes a deferred watcher made, in order.
    @MainActor
    private final class MadeWatchers {
        var all: [FakeWatcher] = []
    }

    /// A deferred watcher over `repository` whose watchers are fakes, kept in the box returned.
    private func deferredWatcher(_ repository: GitTestRepository) -> (GitDeferredRepositoryWatcher, MadeWatchers) {
        let made = MadeWatchers()
        let watcher = GitDeferredRepositoryWatcher(root: repository.root, client: client) { _, _, _ in
            let fake = FakeWatcher()
            made.all.append(fake)
            return fake
        }
        return (watcher, made)
    }

    @Test("a deferred watcher stopped and started again before git answers makes one watcher",
          arguments: [true, false])
    func deferredWatcherRestartMakesOne(stopsBetween: Bool) async throws {
        let repository = try await GitTestRepository.make(prefix: "git-deferred-restart")
        defer { repository.tearDown() }
        let (watcher, made) = deferredWatcher(repository)

        watcher.start { _ in }
        let first = watcher.beginTask
        if stopsBetween { watcher.stop() }
        watcher.start { _ in }
        let second = watcher.beginTask
        await first?.value
        await second?.value

        #expect(made.all.count == 1)
        #expect(made.all.first?.started == true)
        watcher.stop()
    }

    @Test("starting a deferred watcher that is already watching stops the old watcher first")
    func deferredWatcherRestartStopsOld() async throws {
        let repository = try await GitTestRepository.make(prefix: "git-deferred-replace")
        defer { repository.tearDown() }
        let (watcher, made) = deferredWatcher(repository)

        watcher.start { _ in }
        await watcher.beginTask?.value
        watcher.start { _ in }
        await watcher.beginTask?.value

        #expect(made.all.count == 2)
        #expect(made.all.first?.stopped == true)
        #expect(made.all.last?.stopped == false)
        watcher.stop()
    }
}
