import AgenticDeveloperHubSDKCore
import AppKit

/// The writable Git collections, `git branch` and `git change`: each write is
/// one request through the window's funnel, answered by `GitScriptRunner`.
extension GitScripting {

    static func trimmed(_ value: Any?) -> String {
        (value as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Branches

    static func branchCollection() -> ScriptableElementCollection {
        let className = Class.branch
        return ScriptableElementCollection(
            key: Key.branches, className: className,
            elements: { branches() },
            lookup: { id in
                guard let (entry, fullName) = split(id) else { return nil }
                return ScriptableGitBranch.branches(of: entry).first { $0.fullName == fullName }
            },
            make: makeBranch,
            delete: deleteBranch,
            properties: ["uniqueID", "fullName", "kind", "upstream", "ahead", "behind", "remote", "target"]
                .map { ScriptableProperty.readOnly($0) } + [
                makeOnly("startPoint", as: String.self, className: className),
                // Given at `make`; set later, it renames a local branch, as Rename… does.
                .readWrite("name", as: String.self, apply: renameBranch),
                .readWrite("current", as: Bool.self, apply: checkOutBranch)
            ])
    }

    private static func branchFailure(_ operation: String, _ reason: String) -> ScriptingError {
        .failed(class: Class.branch, operation: operation, reason: reason)
    }

    /// The branch an element names and the ref it is now, or why it cannot be changed.
    private static func liveBranch(_ element: AnyObject, _ operation: String) throws
        -> (ScriptableGitBranch, GitScripting.Entry, GitRef) {
        guard let branch = element as? ScriptableGitBranch, let entry = branch.entry,
              let ref = branch.currentRef else {
            throw branchFailure(operation, "the branch is gone.")
        }
        return (branch, entry, ref)
    }

    /// `make new git branch … with properties {name:, start point:}`: New
    /// Branch at HEAD, or Create Branch from the start point; either checks
    /// the new branch out.
    private static func makeBranch(_ properties: [String: Any]) throws -> AnyObject {
        guard let entry = entry(for: properties[ScriptingRouter.makeContainerKey]) else {
            throw branchFailure("made", noWindow)
        }
        let name = trimmed(properties["name"])
        guard !name.isEmpty else { throw branchFailure("made", "give the branch a “name”.") }
        var request = GitWindowSession.Request.newBranch
        let start = trimmed(properties["startPoint"])
        if !start.isEmpty {
            // A short name can name a local branch, a tag and a remote branch at once
            // (`main` and `origin/main`'s `main`); git resolves it to the local branch
            // first, so the script's start point is the one git would pick: the full
            // name given, else refs/heads, else whatever else matches.
            let matches = entry.session.model.refs.filter { $0.name == start || $0.fullName == start }
            guard let ref = matches.first(where: { $0.fullName == start })
                    ?? matches.first(where: { $0.kind == .localBranch })
                    ?? matches.first else {
                throw branchFailure("made", "no branch or tag is named “\(start)”.")
            }
            request = .ref(.createBranch(from: ref))
        }
        let pending = try GitScriptRunner.run(
            request, in: entry.session, className: Class.branch, operation: "made",
            answers: GitScriptAnswers(texts: [[name]]))
        return ScriptableGitBranch(entry: entry, madeNamed: name, pending: pending)
    }

    /// `delete git branch …`: Delete, refusing the checked-out branch; an
    /// unmerged branch's second confirmation is declined and reported.
    private static func deleteBranch(_ element: AnyObject) throws {
        let (branch, entry, ref) = try liveBranch(element, "deleted")
        guard !ref.isHead else {
            throw branchFailure("deleted", "it is checked out; check out another branch first.")
        }
        branch.pending = try GitScriptRunner.run(
            .ref(.delete(ref)), in: entry.session, className: Class.branch, operation: "deleted")
    }

    private static func renameBranch(_ element: AnyObject, _ value: Any) throws {
        let (branch, entry, ref) = try liveBranch(element, "renamed")
        guard ref.kind == .localBranch else {
            throw branchFailure("renamed", "only a local branch can be renamed.")
        }
        let name = trimmed(value)
        guard !name.isEmpty else { throw branchFailure("renamed", "the name is empty.") }
        guard name != ref.name else { return }
        let rename = try GitScriptRunner.run(
            .ref(.rename(ref)), in: entry.session, className: Class.branch, operation: "renamed",
            answers: GitScriptAnswers(texts: [[name]]))
        // The element follows the new name only once git has renamed the branch: a
        // refused rename leaves it on the branch that still exists, not on a name
        // that names nothing.
        branch.pending = Task { @MainActor [weak branch] in
            let error = await rename.value
            if error == nil { branch?.renamed(to: name) }
            return error
        }
    }

    private static func checkOutBranch(_ element: AnyObject, _ value: Any) throws {
        let (branch, entry, ref) = try liveBranch(element, "changed")
        guard value as? Bool == true else {
            throw branchFailure(
                "changed", "check out another branch instead; a repository always has one checked out.")
        }
        guard !ref.isHead else { return }
        branch.pending = try GitScriptRunner.run(
            .ref(.checkout(ref)), in: entry.session, className: Class.branch, operation: "checked out")
    }

    // MARK: - Changes

    static func changeCollection() -> ScriptableElementCollection {
        ScriptableElementCollection(
            key: Key.changes, className: Class.change,
            elements: { changes() },
            lookup: { id in changes().first { $0.uniqueID == id } },
            delete: discardChange,
            properties: ["uniqueID", "gitPath", "status", "conflicted"].map { ScriptableProperty.readOnly($0) } + [
                .readWrite("staged", as: Bool.self, apply: stageChange)
            ])
    }

    private static func liveChange(_ element: AnyObject, _ operation: String) throws
        -> (ScriptableGitChange, GitScripting.Entry) {
        guard let change = element as? ScriptableGitChange, let entry = change.entry, change.isPresent else {
            throw ScriptingError.failed(class: Class.change, operation: operation, reason: "the change is gone.")
        }
        return (change, entry)
    }

    /// `delete git change …`: Discard, for an unstaged change only.
    private static func discardChange(_ element: AnyObject) throws {
        let (change, entry) = try liveChange(element, "discarded")
        guard !change.staged else {
            throw ScriptingError.failed(
                class: Class.change, operation: "discarded", reason: "it is staged; unstage it first.")
        }
        change.pending = try GitScriptRunner.run(
            .workingCopy(.discard([change.path])), in: entry.session, className: Class.change,
            operation: "discarded")
    }

    /// `set staged of git change … to true|false`: Stage or Unstage.
    private static func stageChange(_ element: AnyObject, _ value: Any) throws {
        let (change, entry) = try liveChange(element, "changed")
        let wanted = value as? Bool ?? true
        guard wanted != change.staged else { return }
        let intent: GitWorkingCopyIntent = wanted ? .stage([change.path]) : .unstage([change.path])
        change.pending = try GitScriptRunner.run(
            .workingCopy(intent), in: entry.session, className: Class.change,
            operation: wanted ? "staged" : "unstaged")
    }
}
