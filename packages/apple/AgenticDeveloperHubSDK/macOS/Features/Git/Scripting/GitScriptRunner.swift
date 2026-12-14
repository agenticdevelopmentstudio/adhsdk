import AgenticDeveloperHubSDKCore
import AppKit

/// What a script hands the questions an action asks: the text answers, in
/// order (a branch name, a stash message), the pull request form's draft, and
/// how many confirmations it says yes to.
struct GitScriptAnswers {
    var texts: [[String]] = []
    var draft: GitPullRequestDraft?
    /// The confirmations answered yes; any after them are answered no and
    /// become the script's error. One by default: the script's own command is
    /// the first confirmation, never a second one such as deleting an unmerged
    /// branch, which the window asks again for.
    var confirmations = 1
}

/// The presenter an action runs with while a script drives it: it answers from
/// `GitScriptAnswers`, shows nothing, and keeps the failure the window would
/// have shown, for the script's error.
@MainActor
final class GitScriptPresenter: GitActionPresenting {
    private var answers: GitScriptAnswers
    /// The failure the action would have shown, as the script reads it.
    private(set) var failure: String?

    init(_ answers: GitScriptAnswers) {
        self.answers = answers
    }

    func confirm(_ request: GitConfirmation) async -> Bool {
        guard answers.confirmations > 0 else {
            record([request.title, request.message].filter { !$0.isEmpty }.joined(separator: " ")
                + " A script does not answer this; nothing was done.")
            return false
        }
        answers.confirmations -= 1
        return true
    }

    func askForText(_ request: GitTextRequest) async -> [String]? {
        guard !answers.texts.isEmpty else {
            record("\(request.title) needs an answer the script did not give.")
            return nil
        }
        return answers.texts.removeFirst()
    }

    func showFailure(title: String, message: String) {
        record("\(title): \(message)")
    }

    func editRebase(_ plan: GitRebasePlan) async -> GitRebasePlan? {
        record("An interactive rebase cannot be scripted.")
        return nil
    }

    func createPullRequest(head: String, defaultTitle: String, defaultBody: String,
                           bases: [String]) async -> GitPullRequestDraft? {
        guard var draft = answers.draft else {
            record("The pull request form needs a title the script did not give.")
            return nil
        }
        if draft.title.isEmpty { draft.title = defaultTitle }
        if draft.body.isEmpty { draft.body = defaultBody }
        return draft
    }

    private func record(_ message: String) {
        if failure == nil { failure = message }
    }
}

/// Runs a script's request through the window's funnel, `GitWindowSession.perform(_:)`,
/// with a `GitScriptPresenter` in place of the window's for as long as it runs.
@MainActor
enum GitScriptRunner {

    static let busy = "the Git window is busy with another action; try again when it ends."

    /// Starts `request` in `session` and answers a task that ends with it: nil
    /// when it succeeded, else the failure it would have shown. Throws at once
    /// when the window is already acting, which `perform` would ignore.
    static func run(
        _ request: GitWindowSession.Request, in session: GitWindowSession,
        className: String, operation: String, answers: GitScriptAnswers = GitScriptAnswers()
    ) throws -> Task<ScriptingError?, Never> {
        guard !session.isActing else {
            throw ScriptingError.failed(class: className, operation: operation, reason: busy)
        }
        let presenter = GitScriptPresenter(answers)
        let original = session.presenter
        session.presenter = presenter
        session.perform(request)
        let action = session.actionTask
        return Task { @MainActor in
            await action?.value
            // The window's own presenter is back before the refresh settles, so nothing the
            // user starts meanwhile is answered by the script's.
            if session.presenter === presenter { session.presenter = original }
            // The action's own reload can be overtaken by the watcher's; answer once the
            // model shows the result, so the script's next read sees it.
            await session.model.settled()
            return presenter.failure.map { .failed(class: className, operation: operation, reason: $0) }
        }
    }

    /// Runs `request` for a command: suspends it, and resumes it with `result`
    /// once the action ends, or with the action's failure as its error.
    static func run(
        _ request: GitWindowSession.Request, in session: GitWindowSession, for command: NSScriptCommand,
        className: String = GitScripting.Class.repository, operation: String,
        answers: GitScriptAnswers = GitScriptAnswers(), result: @escaping @MainActor () -> Any? = { nil }
    ) {
        let task: Task<ScriptingError?, Never>
        do {
            task = try run(request, in: session, className: className, operation: operation, answers: answers)
        } catch let error as ScriptingError {
            error.report(to: command)
            return
        } catch {
            return
        }
        command.suspendExecution()
        Task { @MainActor in
            if let error = await task.value {
                error.report(to: command)
                command.resumeExecution(withResult: nil)
            } else {
                command.resumeExecution(withResult: result())
            }
        }
    }
}
