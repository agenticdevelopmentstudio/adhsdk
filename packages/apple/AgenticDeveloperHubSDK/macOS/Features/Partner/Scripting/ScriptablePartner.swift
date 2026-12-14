import AppKit
import AgenticDeveloperHubSDKCore

/// The Coding Partner for Cocoa Scripting: the application's `partner`
/// property. `enabled` is the Settings switch; `state` and `queued count` are
/// what the partner's tab card shows. The permission settings (`permission
/// mode`, `allowed tools`) are named in the dictionary so a script that tries
/// them is refused by name: they decide what the partner's claude may do
/// unasked, which stays the owner's to set in Settings.
@MainActor
@objc(ScriptablePartner)
public final class ScriptablePartner: NSObject {

    /// Not `partner`: that is the application property, and a class of the same name would compile
    /// `enabled of partner` against the class instead of the property.
    static let className = "coding partner"

    private weak var feature: PartnerCoordinator?

    init(feature: PartnerCoordinator) {
        self.feature = feature
        super.init()
    }

    @objc var isEnabled: Bool {
        get { feature?.settings.get(UserSettings.partnerEnabled) ?? false }
        set { feature?.settings.set(newValue, for: UserSettings.partnerEnabled) }
    }

    @objc var partnerState: String { feature?.controller.state.displayText ?? "" }
    @objc var queuedCount: Int { feature?.controller.queuedCount ?? 0 }

    /// Refused, read or write: see the type's comment.
    @objc var permissionMode: String? {
        get { Self.refusePermissions("read the permission mode"); return nil }
        set { _ = newValue; Self.refusePermissions("set the permission mode") }
    }

    /// Refused, read or write: see the type's comment.
    @objc var allowedTools: [String]? {
        get { Self.refusePermissions("read the allowed tools"); return nil }
        set { _ = newValue; Self.refusePermissions("set the allowed tools") }
    }

    private static func refusePermissions(_ operation: String) {
        ScriptingError.unsupported(class: className, operation: operation).report(to: NSScriptCommand.current())
    }

    @objc func handleScriptCommand(_ command: NSScriptCommand) -> Any? {
        PartnerCommandTarget.perform(command, for: self)
    }

    /// `properties of partner` leaves the permission settings out, so it reads what a
    /// script may read rather than failing on the first refused one.
    public override nonisolated var scriptingProperties: [String: Any]? {
        get {
            let result = ScriptingValueBox<[String: Any]?>(nil)
            MainActor.assumeIsolated {
                result.value = ["isEnabled": isEnabled, "partnerState": partnerState, "queuedCount": queuedCount]
            }
            return result.value
        }
        set { super.scriptingProperties = newValue }
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationPropertySpecifier(key: PartnerCoordinator.ScriptingKey.partner)
    }
}

/// One attention item: `attention item id "…"`. Read fresh from the store on
/// every access; its buttons are the commands `begin discussion`, `resolve`
/// and `confirm`, `show session` and `open reference`.
@MainActor
@objc(ScriptableAttentionItem)
public final class ScriptableAttentionItem: NSObject {

    static let className = "attention item"

    let itemID: String
    private let store: PartnerStore

    init(itemID: String, store: PartnerStore) {
        self.itemID = itemID
        self.store = store
        super.init()
    }

    var item: AttentionItem? { try? store.attentionItem(id: itemID) }

    @objc var uniqueID: String { itemID }
    @objc var attentionKind: String { item?.kind.rawValue ?? "" }
    @objc var text: String { item?.text ?? "" }
    /// The reference as the card labels it: a url, a path or a session, empty for none.
    @objc var reference: String { item.flatMap { AttentionCard.referenceLabel($0.reference) } ?? "" }
    @objc var attentionState: String { item?.state.rawValue ?? "" }
    @objc var createdBy: String { item?.createdBy ?? "" }
    @objc var createdAt: Date? { item?.createdAt }
    @objc var modifiedAt: Date? { item?.updatedAt }
    @objc var completedAt: Date? { item?.completedAt }
    /// The card's button now: discuss, resolved, confirm, sending or done.
    @objc var button: String {
        guard let item else { return "" }
        return Self.buttonName(AttentionPaneModel.cardAction(for: item))
    }

    static func buttonName(_ action: AttentionPaneModel.CardAction) -> String {
        switch action {
        case .discuss: return "discuss"
        case .resolved: return "resolved"
        case .confirm: return "confirm"
        case .sending: return "sending"
        case .done: return "done"
        }
    }

    @objc func handleScriptCommand(_ command: NSScriptCommand) -> Any? {
        PartnerCommandTarget.perform(command, for: self)
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: PartnerCoordinator.ScriptingKey.attentionItems) { self.uniqueID }
    }
}

/// One code review the partner ran, queued or declined: `code review id "…"`.
/// Read-only; `show review` shows the session that ran it.
@MainActor
@objc(ScriptableCodeReview)
public final class ScriptableCodeReview: NSObject {

    static let className = "code review"

    let reviewID: String
    private let store: PartnerStore

    init(reviewID: String, store: PartnerStore) {
        self.reviewID = reviewID
        self.store = store
        super.init()
    }

    private var review: PartnerReview? { try? store.review(id: reviewID) }

    @objc var uniqueID: String { reviewID }
    @objc var projectName: String { review?.repoName ?? "" }
    @objc var projectPath: String { review?.repoPath ?? "" }
    @objc var sha: String { review?.sha ?? "" }
    @objc var branch: String { review?.branch ?? "" }
    @objc var subject: String { review?.subject ?? "" }
    @objc var authorName: String { review?.author ?? "" }
    @objc var commitDate: Date? { review?.committedAt }
    @objc var reviewState: String { review?.state.rawValue ?? "" }
    @objc var summary: String { review?.summary ?? "" }
    @objc var skipReason: String { review?.skipReason ?? "" }
    @objc var startedAt: Date? { review?.startedAt }
    @objc var finishedAt: Date? { review?.finishedAt }
    @objc var sessionID: String { review?.sessionID ?? "" }

    @objc func handleScriptCommand(_ command: NSScriptCommand) -> Any? {
        PartnerCommandTarget.perform(command, for: self)
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: PartnerCoordinator.ScriptingKey.reviews) { self.uniqueID }
    }
}

/// One of the partner's jobs: `job id "…"`. `enabled`, `schedule` and
/// `guidelines` are writable (a built-in job's name is not); `make` adds a
/// job of the script's own and `delete` removes one, never a built-in job.
@MainActor
@objc(ScriptablePartnerJob)
public final class ScriptablePartnerJob: NSObject {

    static let className = "job"

    let jobID: String
    private weak var feature: PartnerCoordinator?

    init(jobID: String, feature: PartnerCoordinator) {
        self.jobID = jobID
        self.feature = feature
        super.init()
    }

    var job: PartnerJob? { feature?.scriptedJob(id: jobID) }

    @objc var uniqueID: String { jobID }
    @objc var name: String { job?.name ?? "" }
    @objc var isEnabled: Bool { job?.isEnabled ?? false }
    /// Seconds between runs; 0 when the job runs only when asked.
    @objc var schedule: Int { job?.scheduleSeconds ?? 0 }
    @objc var guidelines: String { job?.guidelines ?? "" }
    @objc var isBuiltIn: Bool { job?.isBuiltIn ?? false }
    @objc var stepCount: Int { job?.steps.count ?? 0 }

    @objc func handleScriptCommand(_ command: NSScriptCommand) -> Any? {
        PartnerCommandTarget.perform(command, for: self)
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: PartnerCoordinator.ScriptingKey.jobs) { self.uniqueID }
    }
}

// MARK: - The feature's scripting

extension PartnerCoordinator {

    /// The application keys the partner's fragment declares.
    public enum ScriptingKey {
        public static let partner = "codingPartner"
        public static let attentionItems = "partnerAttentionItems"
        public static let reviews = "partnerReviews"
        public static let jobs = "partnerJobs"
    }

    /// The application's `partner`, for `value(forScriptingKey:)`.
    func scriptingValue(forKey key: String) -> Any? {
        key == ScriptingKey.partner ? ScriptablePartner(feature: self) : nil
    }

    /// The attention items, code reviews and jobs, for `registerScripting(with:)`.
    func registerPartnerScripting(with router: ScriptingRouter) {
        let store = controller.store
        router.register(ScriptableElementCollection(
            key: ScriptingKey.attentionItems,
            className: ScriptableAttentionItem.className,
            elements: {
                // Done items too, however old: a script may read what the pane has already let go.
                ((try? store.attentionItems(includeDoneCompletedAfter: .distantPast)) ?? [])
                    .map { ScriptableAttentionItem(itemID: $0.id, store: store) }
            },
            lookup: { id in
                (try? store.attentionItem(id: id)) == nil ? nil : ScriptableAttentionItem(itemID: id, store: store)
            },
            properties: ["uniqueID", "attentionKind", "text", "reference", "attentionState", "createdBy",
                         "createdAt", "modifiedAt", "completedAt", "button"].map { .readOnly($0) }))
        router.register(ScriptableElementCollection(
            key: ScriptingKey.reviews,
            className: ScriptableCodeReview.className,
            elements: {
                ((try? store.reviews(state: nil)) ?? []).map { ScriptableCodeReview(reviewID: $0.id, store: store) }
            },
            lookup: { id in
                (try? store.review(id: id)) == nil ? nil : ScriptableCodeReview(reviewID: id, store: store)
            },
            properties: ["uniqueID", "projectName", "projectPath", "sha", "branch", "subject", "authorName",
                         "commitDate", "reviewState", "summary", "skipReason", "startedAt", "finishedAt",
                         "sessionID"].map { .readOnly($0) }))
        router.register(ScriptableElementCollection(
            key: ScriptingKey.jobs,
            className: ScriptablePartnerJob.className,
            elements: { [weak self] in
                guard let self else { return [] }
                return self.controller.jobs().map { ScriptablePartnerJob(jobID: $0.id, feature: self) }
            },
            lookup: { [weak self] id in
                guard let self, self.scriptedJob(id: id) != nil else { return nil }
                return ScriptablePartnerJob(jobID: id, feature: self)
            },
            make: { [weak self] properties in
                guard let self else { throw ScriptingError.unsupported(class: "job", operation: "make") }
                return try self.makeScriptedJob(properties)
            },
            delete: { [weak self] element in
                guard let self, let job = element as? ScriptablePartnerJob else {
                    throw ScriptingError.unsupported(class: "job", operation: "delete")
                }
                try self.deleteScriptedJob(id: job.jobID)
            },
            properties: Self.jobScriptingProperties))
    }

    private static var jobScriptingProperties: [ScriptableProperty] {
        ["uniqueID", "isBuiltIn", "stepCount"].map { ScriptableProperty.readOnly($0) } + [
            .readWrite("name", as: String.self) { element, value in
                try scriptedJobWrite(element, operation: "rename") { job in
                    guard !job.isBuiltIn else {
                        throw ScriptingError.unsupported(class: "job", operation: "rename a built-in job")
                    }
                    let name = (value as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else { throw ScriptingError.wrongType(class: "job", key: "name") }
                    job.name = name
                }
            },
            .readWrite("isEnabled", as: Bool.self) { element, value in
                try scriptedJobWrite(element, operation: "set enabled") { $0.isEnabled = value as? Bool ?? false }
            },
            .readWrite("schedule", as: Int.self) { element, value in
                try scriptedJobWrite(element, operation: "set schedule") { job in
                    job.scheduleSeconds = try scriptedSchedule(value)
                }
            },
            .readWrite("guidelines", as: String.self) { element, value in
                try scriptedJobWrite(element, operation: "set guidelines") { $0.guidelines = value as? String ?? "" }
            }
        ]
    }

    /// A schedule a script gave, in seconds: 0 for none, else at least a minute, as the Jobs tab allows.
    static func scriptedSchedule(_ value: Any) throws -> Int? {
        guard let seconds = value as? Int, seconds >= 0 else {
            throw ScriptingError.wrongType(class: "job", key: "schedule")
        }
        guard seconds == 0 || seconds >= 60 else {
            throw ScriptingError.failed(class: "job", operation: "set schedule",
                                        reason: "a schedule is 0 (run only when asked) or at least 60 seconds.")
        }
        return seconds == 0 ? nil : seconds
    }

    private static func scriptedJobWrite(_ element: AnyObject, operation: String,
                                         _ change: (inout PartnerJob) throws -> Void) throws {
        guard let element = element as? ScriptablePartnerJob,
              let feature = NSApp.scriptingHost?.feature(PartnerCoordinator.self) else {
            throw ScriptingError.unsupported(class: "job", operation: operation)
        }
        try feature.updateScriptedJob(id: element.jobID, operation: operation, change)
    }

    /// The job with `id` as the Jobs tab shows it: the stored row with its guidelines file's text.
    func scriptedJob(id: String) -> PartnerJob? {
        guard let job = controller.jobs().first(where: { $0.id == id }) else { return nil }
        return PartnerGuidelinesInstaller(paths: controller.paths).loadGuidelines(jobs: [job]).first
    }

    /// Changes the stored job and writes its guidelines file, as the Jobs tab's editor does; the store's
    /// jobs change brings the running timers in line (`startServices`).
    func updateScriptedJob(id: String, operation: String, _ change: (inout PartnerJob) throws -> Void) throws {
        guard var job = scriptedJob(id: id) else { throw ScriptingError.noSuchElement(class: "job", id: id) }
        let before = job
        try change(&job)
        guard job != before else { return }
        do {
            try controller.store.upsert(job)
            if job.guidelines != before.guidelines {
                try PartnerGuidelinesInstaller(paths: controller.paths).saveGuidelines(jobID: id, text: job.guidelines)
            }
        } catch {
            throw ScriptingError.failed(class: "job", operation: operation, reason: error.localizedDescription)
        }
    }

    /// `make new job with properties {name: "…", guidelines: "…", schedule: 3600, enabled: true}`: a job of
    /// the script's own, with no steps. An enabled job with no schedule is enqueued to run once at once; a
    /// scheduled one runs on its timer, which ticks when it starts.
    func makeScriptedJob(_ properties: [String: Any]) throws -> ScriptablePartnerJob {
        let name = (properties["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw ScriptingError.unsupported(class: "job", operation: "make without a name") }
        for key in ["uniqueID", "isBuiltIn", "stepCount"] where properties[key] != nil {
            throw ScriptingError.readOnlyProperty(class: "job", key: key)
        }
        let schedule = try properties["schedule"].map(Self.scriptedSchedule) ?? nil
        let job = PartnerJob(id: UUID().uuidString, name: name,
                             isEnabled: properties["isEnabled"] as? Bool ?? true,
                             scheduleSeconds: schedule, guidelines: properties["guidelines"] as? String ?? "",
                             steps: [])
        do {
            try controller.store.upsert(job)
            try PartnerGuidelinesInstaller(paths: controller.paths).saveGuidelines(jobID: job.id, text: job.guidelines)
        } catch {
            throw ScriptingError.failed(class: "job", operation: "make", reason: error.localizedDescription)
        }
        if job.isEnabled, job.scheduleSeconds == nil { enqueueScriptedRun(of: job) }
        return ScriptablePartnerJob(jobID: job.id, feature: self)
    }

    /// Queues one run of `job` for the partner, as its timer would; it runs once the partner is idle.
    func enqueueScriptedRun(of job: PartnerJob) {
        controller.enqueue(.tick(jobID: job.id, jobName: job.name, previousTick: nil, summary: nil))
    }

    /// `delete job id "…"`: a job a script or the owner added. A built-in job is refused: Settings can only
    /// reset one to its default.
    func deleteScriptedJob(id: String) throws {
        guard let job = scriptedJob(id: id) else { throw ScriptingError.noSuchElement(class: "job", id: id) }
        guard !job.isBuiltIn else {
            throw ScriptingError.unsupported(class: "job", operation: "delete a built-in job")
        }
        // Its row, its guidelines file and its skill go together, so a deleted job leaves nothing behind.
        do {
            try PartnerGuidelinesInstaller(paths: controller.paths).removeRetiredJob(id: id, store: controller.store)
        } catch {
            throw ScriptingError.failed(class: "job", operation: "delete", reason: error.localizedDescription)
        }
    }
}
