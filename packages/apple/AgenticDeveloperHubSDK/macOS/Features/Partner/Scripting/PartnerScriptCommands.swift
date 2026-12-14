import AppKit
import AgenticDeveloperHubSDKCore

/// A partner command's target: what a script named, as an object or an id,
/// or what it sent the command to.
@MainActor
enum PartnerCommandTarget {

    static let unavailable = "This app has no Coding Partner."

    /// The object a `responds-to` handler is running its command for, while it runs.
    private static var receiver: AnyObject?

    /// Runs `command` for one receiver. Cocoa refuses a command sent to an object whose class does not
    /// list it with -1708, and calls the handler once per receiver.
    static func perform(_ command: NSScriptCommand, for object: AnyObject) -> Any? {
        let previous = receiver
        receiver = object
        defer { receiver = previous }
        return command.performDefaultImplementation()
    }

    /// What the command acts on: the receiver a handler runs it for, what it was sent to, else its direct
    /// parameter, decoded and evaluated.
    static func directObject(of command: NSScriptCommand) -> Any? {
        if let receiver { return receiver }
        if let receivers = command.evaluatedReceivers, !(receivers is NSApplication) {
            if let list = receivers as? [Any] { if list.count == 1 { return list[0] } } else { return receivers }
        }
        var reference = ScriptDescriptorValue.decode(command.directParameter)
        if let specifier = reference as? NSScriptObjectSpecifier {
            reference = specifier.objectsByEvaluatingSpecifier ?? (specifier as? NSUniqueIDSpecifier)?.uniqueID
        }
        if let list = reference as? [Any], list.count == 1 { reference = list[0] }
        return reference
    }

    /// The attention item's id the command names: an attention item, or its id.
    static func attentionItemID(_ command: NSScriptCommand) -> String? {
        switch directObject(of: command) {
        case let item as ScriptableAttentionItem: return item.itemID
        case let id as String: return id.trimmingCharacters(in: .whitespacesAndNewlines)
        default: return nil
        }
    }

    static func fail(_ command: NSScriptCommand, _ error: ScriptingError) {
        error.report(to: command)
    }

    /// A controller refusal as the script error the command answers with.
    static func scriptingError(_ error: Error, className: String, operation: String) -> ScriptingError {
        if let error = error as? ScriptingError { return error }
        switch error as? PartnerController.ControllerError {
        case .unknownItem(let id): return .noSuchElement(class: className, id: id)
        case .unsupportedAction(let action):
            return .failed(class: className, operation: operation,
                           reason: "its button is not \(action.rawValue).")
        case .alreadyAnswered(let id):
            return .failed(class: className, operation: operation, reason: "item \(id) is already answered.")
        case nil:
            return .failed(class: className, operation: operation, reason: error.localizedDescription)
        }
    }
}

/// The base of every partner command: finds the feature, or fails naming why.
class PartnerScriptCommand: MainActorScriptCommandBase {

    @MainActor
    func perform(_ feature: PartnerCoordinator) -> Any? { nil }

    @MainActor
    override func performMain() -> Any? {
        guard let feature = requireFeature(PartnerCoordinator.self, unavailable: PartnerCommandTarget.unavailable)
        else { return nil }
        return perform(feature)
    }

    /// Suspends the command until `work` ends and answers the partner's state then. The work never spawns
    /// claude itself: a restart starts the partner only as the toolbar's Restart does.
    @MainActor
    func answerStateAfter(_ feature: PartnerCoordinator, _ work: @escaping @MainActor () async throws -> Void,
                          operation: String) {
        suspendExecution()
        let controller = feature.controller
        Task { @MainActor in
            do {
                try await work()
                self.resumeExecution(withResult: controller.state.displayText)
            } catch {
                PartnerCommandTarget.scriptingError(error, className: ScriptablePartner.className, operation: operation)
                    .report(to: self)
                self.resumeExecution(withResult: nil)
            }
        }
    }
}

// MARK: - Partner

/// `show partner`: shows the Coding Partner window without activating the app.
@objc(ShowPartnerCommand)
final class ShowPartnerCommand: PartnerScriptCommand {
    @MainActor override func perform(_ feature: PartnerCoordinator) -> Any? {
        feature.showWindow()
        return nil
    }
}

/// `restart partner`: the toolbar's Restart. Answers the partner's state once it has stopped and started
/// again (or failed to: a disabled partner stays stopped, one with no automation endpoint fails waiting).
@objc(RestartPartnerCommand)
final class RestartPartnerCommand: PartnerScriptCommand {
    @MainActor override func perform(_ feature: PartnerCoordinator) -> Any? {
        let controller = feature.controller
        answerStateAfter(feature, { await controller.restart(guidelinesChanged: true) }, operation: "restart")
        return nil
    }
}

/// `new partner session`: New Conversation, without its confirmation sheet. Answers the state after.
@objc(NewPartnerSessionCommand)
final class NewPartnerSessionCommand: PartnerScriptCommand {
    @MainActor override func perform(_ feature: PartnerCoordinator) -> Any? {
        let controller = feature.controller
        answerStateAfter(feature, { try await controller.startNewSession() }, operation: "start a new session")
        return nil
    }
}

/// `clear partner transcript`: empties the stored transcript and the chat showing it. The partner's own
/// conversation (its claude session) is untouched; `new partner session` is what forgets it.
@objc(ClearPartnerTranscriptCommand)
final class ClearPartnerTranscriptCommand: PartnerScriptCommand {
    @MainActor override func perform(_ feature: PartnerCoordinator) -> Any? {
        do {
            try feature.controller.store.clearTranscript()
        } catch {
            PartnerCommandTarget.fail(self, .failed(class: ScriptablePartner.className,
                                                    operation: "clear the transcript",
                                                    reason: error.localizedDescription))
            return nil
        }
        feature.controller.chatSession.clearTranscript()
        return nil
    }
}

/// `purge done`: deletes every done attention item now, as the daily purge does to those past the retention
/// days. Answers how many went.
@objc(PurgeDoneAttentionCommand)
final class PurgeDoneAttentionCommand: PartnerScriptCommand {
    @MainActor override func perform(_ feature: PartnerCoordinator) -> Any? {
        do {
            return try feature.controller.store.purgeDone(completedBefore: Date().addingTimeInterval(1))
        } catch {
            PartnerCommandTarget.fail(self, .failed(class: ScriptableAttentionItem.className, operation: "purge",
                                                    reason: error.localizedDescription))
            return nil
        }
    }
}

// MARK: - Attention items

/// A command on one attention item, named as an object or by its id.
class AttentionItemScriptCommand: PartnerScriptCommand {

    var operation: String { "act on" }

    @MainActor
    func perform(_ feature: PartnerCoordinator, itemID: String) throws -> Any? { nil }

    @MainActor override func perform(_ feature: PartnerCoordinator) -> Any? {
        guard let id = PartnerCommandTarget.attentionItemID(self), !id.isEmpty else {
            PartnerCommandTarget.fail(self, .noSuchElement(class: ScriptableAttentionItem.className, id: ""))
            return nil
        }
        do {
            return try perform(feature, itemID: id)
        } catch {
            PartnerCommandTarget.scriptingError(error, className: ScriptableAttentionItem.className,
                                                operation: operation).report(to: self)
            return nil
        }
    }

    @MainActor
    func item(_ feature: PartnerCoordinator, _ id: String) throws -> AttentionItem {
        guard let item = try feature.controller.store.attentionItem(id: id) else {
            throw ScriptingError.noSuchElement(class: ScriptableAttentionItem.className, id: id)
        }
        return item
    }

    /// The window's split view, made if needed and never shown here.
    @MainActor
    func split(_ feature: PartnerCoordinator) -> PartnerSplitViewController {
        PartnerWindowController.ensureCurrent(controller: feature.controller).splitViewController
    }
}

/// `begin discussion <attention item>`: the card's Discuss. Shows the window, puts the quoted item in the
/// composer and makes the next line sent the reply to it; answers the quoted text.
@objc(BeginDiscussionCommand)
final class BeginDiscussionCommand: AttentionItemScriptCommand {
    override var operation: String { "begin a discussion" }

    @MainActor override func perform(_ feature: PartnerCoordinator, itemID: String) throws -> Any? {
        let item = try item(feature, itemID)
        let action = AttentionPaneModel.cardAction(for: item)
        guard action == .discuss else {
            let button = ScriptableAttentionItem.buttonName(action)
            throw ScriptingError.failed(class: ScriptableAttentionItem.className, operation: operation,
                                        reason: "its button is \(button), not discuss.")
        }
        feature.showWindow()
        return try split(feature).beginDiscussion(itemID: itemID)
    }
}

extension AttentionItemScriptCommand {
    /// Refuses unless the item's card shows `expected`, so a script presses only the button the owner sees:
    /// a Confirm on an open question would answer it in the owner's voice.
    @MainActor func requireButton(_ expected: AttentionPaneModel.CardAction, _ feature: PartnerCoordinator,
                                  _ itemID: String) throws {
        try Self.requireButton(expected, of: try item(feature, itemID), operation: operation)
    }

    @MainActor
    static func requireButton(_ expected: AttentionPaneModel.CardAction, of item: AttentionItem,
                              operation: String) throws {
        let action = AttentionPaneModel.cardAction(for: item)
        guard action == expected else {
            throw ScriptingError.failed(class: ScriptableAttentionItem.className, operation: operation,
                                        reason: "its button is \(ScriptableAttentionItem.buttonName(action)), "
                                            + "not \(ScriptableAttentionItem.buttonName(expected)).")
        }
    }
}

/// `resolve <attention item>`: the card's Resolved.
@objc(ResolveAttentionCommand)
final class ResolveAttentionCommand: AttentionItemScriptCommand {
    override var operation: String { "resolve" }

    @MainActor override func perform(_ feature: PartnerCoordinator, itemID: String) throws -> Any? {
        try requireButton(.resolved, feature, itemID)
        try split(feature).pressButton(.resolved, itemID: itemID)
        return nil
    }
}

/// `confirm <attention item>`: the card's Confirm.
@objc(ConfirmAttentionCommand)
final class ConfirmAttentionCommand: AttentionItemScriptCommand {
    override var operation: String { "confirm" }

    @MainActor override func perform(_ feature: PartnerCoordinator, itemID: String) throws -> Any? {
        try requireButton(.confirm, feature, itemID)
        try split(feature).pressButton(.confirm, itemID: itemID)
        return nil
    }
}

/// `show session <attention item>`: the card's Show session, for an item that names one.
@objc(ShowAttentionSessionCommand)
final class ShowAttentionSessionCommand: AttentionItemScriptCommand {
    override var operation: String { "show its session" }

    @MainActor override func perform(_ feature: PartnerCoordinator, itemID: String) throws -> Any? {
        let item = try item(feature, itemID)
        guard let session = AttentionCard.sessionID(item.reference), !session.isEmpty else {
            throw ScriptingError.failed(class: ScriptableAttentionItem.className, operation: operation,
                                        reason: "it names no session.")
        }
        feature.showWindow()
        split(feature).openReference(item.reference)
        return nil
    }
}

/// `open reference <attention item>`: clicking the card's reference: a session's tab, an http(s) page or a
/// showable file opened in its own app, any other path revealed in Finder.
@objc(OpenAttentionReferenceCommand)
final class OpenAttentionReferenceCommand: AttentionItemScriptCommand {
    override var operation: String { "open its reference" }

    @MainActor override func perform(_ feature: PartnerCoordinator, itemID: String) throws -> Any? {
        let item = try item(feature, itemID)
        guard !item.reference.isEmpty else {
            throw ScriptingError.failed(class: ScriptableAttentionItem.className, operation: operation,
                                        reason: "it has no reference.")
        }
        if AttentionCard.sessionID(item.reference) != nil { feature.showWindow() }
        split(feature).openReference(item.reference)
        return nil
    }
}

// MARK: - Reviews and jobs

/// `show review <code review>`: the Git window's Open in Coding Partner: the window, on the session that
/// ran the review, or on the partner.
@objc(ShowCodeReviewCommand)
final class ShowCodeReviewCommand: PartnerScriptCommand {
    @MainActor override func perform(_ feature: PartnerCoordinator) -> Any? {
        let id: String
        switch PartnerCommandTarget.directObject(of: self) {
        case let review as ScriptableCodeReview: id = review.reviewID
        case let text as String: id = text
        default:
            PartnerCommandTarget.fail(self, .noSuchElement(class: ScriptableCodeReview.className, id: ""))
            return nil
        }
        guard (try? feature.controller.store.review(id: id)) != nil else {
            PartnerCommandTarget.fail(self, .noSuchElement(class: ScriptableCodeReview.className, id: id))
            return nil
        }
        feature.showReview(id: id)
        return nil
    }
}

/// `run job <job>`: queues one run of an enabled job, as its timer would; it runs once the partner is idle.
@objc(RunPartnerJobCommand)
final class RunPartnerJobCommand: PartnerScriptCommand {
    @MainActor override func perform(_ feature: PartnerCoordinator) -> Any? {
        let id: String
        switch PartnerCommandTarget.directObject(of: self) {
        case let job as ScriptablePartnerJob: id = job.jobID
        case let text as String: id = text
        default:
            PartnerCommandTarget.fail(self, .noSuchElement(class: ScriptablePartnerJob.className, id: ""))
            return nil
        }
        guard let job = feature.scriptedJob(id: id) else {
            PartnerCommandTarget.fail(self, .noSuchElement(class: ScriptablePartnerJob.className, id: id))
            return nil
        }
        guard job.isEnabled else {
            PartnerCommandTarget.fail(self, .failed(class: ScriptablePartnerJob.className, operation: "run",
                                                    reason: "it is disabled; set its enabled to true first."))
            return nil
        }
        feature.enqueueScriptedRun(of: job)
        return feature.controller.queuedCount
    }
}
