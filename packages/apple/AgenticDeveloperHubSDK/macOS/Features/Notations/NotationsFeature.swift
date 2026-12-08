import AppKit
import os
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase

/// Notations as an app feature: Notes ▸ Notations, the window's restore, the
/// `notations_*` tools, and the reconcile passes that archive a merged
/// branch's notes and delete archived ones past the retention setting.
///
/// A pass runs at launch, every hour, and for one project whenever that
/// project's window becomes key. The host says which project a window shows
/// and how to bring a notation's project forward; everything else is here.
@MainActor
public final class NotationsFeature: AppFeature {

    /// The windows scripts name (`open window`, `close window`, `list windows`).
    public override var scriptWindows: [ScriptWindow] {
        [.single("notations", controller: { NotationsWindowController.current },
                 present: { [weak self] in self?.showWindow() })]
    }

    public enum CommandID {
        public static let showWindow = "notations.showWindow"
    }

    /// How often the background pass runs while the app is up.
    public static let reconcileInterval: TimeInterval = 60 * 60

    public let store: any NotationsStoring

    /// Every notation as last read, for Cocoa Scripting, which asks
    /// synchronously. Read at `start()` and again after each change.
    public private(set) var scriptingSnapshot: [Notation] = []

    private let reconciler: NotationsReconciler
    private let toolSource: NotationsToolSource
    private let settings: SettingsStore
    private let registerTools: @MainActor (any ChatToolSource) -> Void
    private let goToProject: @MainActor (Notation) -> Void
    private let projectIDForWindow: @MainActor (NSWindow) -> UUID?
    private let projectAtPath: @MainActor @Sendable (String) -> NotationsPlace?
    private let resolver: NotationResolver
    /// One wrapper per notation id, so the object a script's specifier
    /// resolves to is the one `elements()` lists (the router's `delete`
    /// checks membership by identity).
    private var scriptables: [UUID: ScriptableNotation] = [:]
    /// Notations a script made whose row the store has not written yet, kept
    /// in `scriptingSnapshot` across a refresh until it has.
    private var pendingMade: [UUID: Notation] = [:]
    /// A made notation's id as the script saw it, to the id the store gave
    /// the row (the store chooses a new row's id).
    private var madeIDs: [UUID: UUID] = [:]
    /// Why a made notation was not stored, by the id the script saw, for a
    /// `make` that asks after its save has already finished.
    private var madeFailures: [UUID: String] = [:]
    /// `make` commands waiting for a made notation's save (`whenStored`).
    private var madeWaiters: [UUID: [CheckedContinuation<ScriptingError?, Never>]] = [:]
    /// State writes a script set that the save queue has not run yet, by the
    /// id the script saw, and the `set` commands waiting for them.
    private var pendingStateWrites: [UUID: Int] = [:]
    private var stateWaiters: [UUID: [CheckedContinuation<ScriptingError?, Never>]] = [:]
    /// Between `stop()` and the next `start()`: every waiter is answered
    /// `quitting` and none is parked, since nothing would answer it.
    private var isStopped = false
    private static let quitting = ScriptingError.failed(class: "notation", operation: "save", reason: "quitting")
    /// Why the last of a notation's pending state writes failed, for the
    /// `set` waiting on it; cleared once nothing is pending.
    private var stateFailures: [UUID: ScriptingError] = [:]
    private var timer: Timer?
    private var keyObserver: NSObjectProtocol?
    private var toolsRegistered = false
    private var changesTask: Task<Void, Never>?
    private var snapshotGeneration = 0

    nonisolated private static let logger = Logger(subsystem: "com.agenticdeveloperhubsdk", category: "Notations")

    /// - Parameters:
    ///   - callerPlace: The project and working directory of the pane with
    ///     this id, for the tools that act on "this branch".
    ///   - projectAtPath: The project a directory belongs to.
    ///   - projectIDForWindow: The project a window shows, or `nil` for a
    ///     window that is not a Coding Project window.
    ///   - goToProject: Brings the notation's project window forward,
    ///     opening it if needed.
    public init(
        store: any NotationsStoring,
        commandRegistry: CommandRegistry,
        registerTools: @escaping @MainActor (any ChatToolSource) -> Void,
        callerPlace: @escaping @MainActor @Sendable (String) -> NotationsPlace?,
        projectAtPath: @escaping @MainActor @Sendable (String) -> NotationsPlace?,
        projectIDForWindow: @escaping @MainActor (NSWindow) -> UUID?,
        goToProject: @escaping @MainActor (Notation) -> Void,
        settings: SettingsStore = UserSettings.shared,
        git: NotationsGit = NotationsGit()
    ) {
        self.store = store
        self.settings = settings
        self.registerTools = registerTools
        self.goToProject = goToProject
        self.projectIDForWindow = projectIDForWindow
        self.projectAtPath = projectAtPath
        resolver = NotationResolver(git: git, store: store)
        reconciler = NotationsReconciler(store: store, git: git)
        toolSource = NotationsToolSource(store: store, git: git, callerPlace: callerPlace,
                                         projectAtPath: projectAtPath)
        super.init()
        featureName = "Notations"
        commandRegistry.register(AppCommand(
            id: CommandID.showWindow, title: "Notations", category: "Notes",
            run: { [weak self] in self?.showWindow() }))
        menuContributions = [
            MenuContribution(slot: .notes, title: "Notations", commandID: CommandID.showWindow,
                             registry: commandRegistry, order: 50, key: "")
        ]
    }

    /// The application element key the `.sdef` declares for `notation`.
    public static let scriptingKey = "notations"

    /// The application's `notation` elements, with `make` and `delete`.
    public override func registerScripting(with router: ScriptingRouter) {
        router.register(ScriptableElementCollection(
            key: Self.scriptingKey,
            className: "notation",
            elements: { [weak self] in self?.scriptableNotations ?? [] },
            lookup: { [weak self] in self?.scriptableNotation(uniqueID: $0) },
            make: { [weak self] properties in
                guard let self else { throw ScriptingError.unsupported(class: "notation", operation: "make") }
                return try self.makeScriptedNotation(properties)
            },
            delete: { [weak self] element in
                guard let notation = element as? ScriptableNotation else {
                    throw ScriptingError.unsupported(class: "notation", operation: "delete")
                }
                self?.deleteScriptedNotation(notation.notationID)
            },
            properties: Self.scriptingProperties))
    }

    /// `content` and `state` are a notation's writable properties: setting
    /// `state` to "archived" archives it, to "active" restores it (refused
    /// when its branch already has an active notation). `project path` and
    /// `branch` are accepted by `make` alone, which needs them to place the
    /// new notation; `set` refuses them, as the dictionary declares them
    /// read-only.
    private static var scriptingProperties: [ScriptableProperty] {
        ["uniqueID", "projectName", "createdAt", "modifiedAt", "archivedAt"]
            .map { ScriptableProperty.readOnly($0) }
        + [
            .readWrite("content", as: String.self),
            .readWrite("notationState", as: String.self) { element, value in
                guard let notation = element as? ScriptableNotation,
                      let raw = (value as? String)?.trimmingCharacters(in: .whitespaces).lowercased(),
                      let state = Notation.State(rawValue: raw) else {
                    throw ScriptingError.wrongType(class: "notation", key: "notationState")
                }
                guard let feature = NSApp.scriptingHost?.feature(NotationsFeature.self) else {
                    throw ScriptingError.unsupported(class: "notation", operation: "set state")
                }
                try feature.setScriptedState(state, of: notation.notationID)
            },
            .readWrite("projectPath", as: String.self) { _, _ in
                throw ScriptingError.readOnlyProperty(class: "notation", key: "projectPath")
            },
            .readWrite("branch", as: String.self) { _, _ in
                throw ScriptingError.readOnlyProperty(class: "notation", key: "branch")
            }
        ]
    }

    /// Every notation as last read, one wrapper per id.
    public var scriptableNotations: [ScriptableNotation] {
        scriptingSnapshot.map { scriptable($0.id) }
    }

    /// `notation id "…"`, by the id the store gave it or, for one a script
    /// made, the id `make` answered.
    public func scriptableNotation(uniqueID: String) -> ScriptableNotation? {
        guard let given = UUID(uuidString: uniqueID) else { return nil }
        let id = madeIDs[given] ?? given
        guard scriptedNotation(id) != nil else { return nil }
        return scriptable(id)
    }

    /// `make new notation with properties {project path: "…", branch: "…",
    /// content: "…"}`; a `state` is refused, as a new notation is active.
    /// The project is the registered one holding the path;
    /// a branch that already has an active notation is refused, as the store
    /// keeps one per branch. The notation is in the snapshot at once and
    /// written through the save queue, so a script can read it, set it and
    /// delete it straight away.
    func makeScriptedNotation(_ properties: [String: Any]) throws -> ScriptableNotation {
        guard let path = properties["projectPath"] as? String, !path.isEmpty else {
            throw ScriptingError.unsupported(class: "notation", operation: "make without a project path")
        }
        guard let branch = properties["branch"] as? String, !branch.isEmpty else {
            throw ScriptingError.unsupported(class: "notation", operation: "make without a branch")
        }
        // A new notation is always active; a state given here would be
        // silently dropped, so it is refused. Set it once the notation exists.
        if properties["notationState"] != nil {
            throw ScriptingError.unsupported(class: "notation", operation: "make with a state")
        }
        guard let place = projectAtPath(path) else {
            throw ScriptingError.noSuchElement(class: "project", id: path)
        }
        if scriptingSnapshot.contains(where: {
            $0.projectID == place.projectID && $0.branch == branch && $0.state == .active
        }) {
            throw ScriptingError.unsupported(
                class: "notation", operation: "make: branch \(branch) already has an active notation")
        }
        let content = properties["content"] as? String ?? ""
        let now = Date()
        let made = Notation(
            projectID: place.projectID, projectName: place.projectName, projectPath: place.projectPath,
            branch: branch, forkPoint: "", content: content, createdAt: now, modifiedAt: now)
        snapshotGeneration += 1
        pendingMade[made.id] = made
        scriptingSnapshot.append(made)

        let resolver = resolver, store = store, madeID = made.id
        NotationsSaveQueue.shared.enqueue { [weak self] in
            do {
                let resolved = try await resolver.resolve(
                    branch: branch, projectID: place.projectID, projectName: place.projectName,
                    projectPath: place.projectPath, workingDirectory: place.workingDirectory)
                // The snapshot `make` checked can be stale: a notation the
                // store already holds for the branch is never overwritten.
                if let existing = resolved.notation {
                    let reason = "branch \(branch) already has an active notation (\(existing.id.uuidString))"
                    Self.logger.error("A scripted notation was not saved: \(reason, privacy: .public)")
                    await MainActor.run { self?.finishMade(madeID, stored: nil, failure: reason) }
                    return
                }
                // Read at write time: a script may have set the content since.
                let latest = await MainActor.run { self?.scriptedNotation(madeID)?.content } ?? content
                let stored = try await store.save(id: nil, key: resolved.key, content: latest)
                await MainActor.run { self?.finishMade(madeID, stored: stored) }
            } catch {
                let reason = error.localizedDescription
                Self.logger.error("A scripted notation could not be saved: \(reason, privacy: .public)")
                await MainActor.run { self?.finishMade(madeID, stored: nil, failure: reason) }
            }
        }
        return scriptable(made.id)
    }

    /// The store has written a made notation (`stored`), or failed to
    /// (`nil`, and the notation is gone). The stored id is recorded even when
    /// a script deleted the notation while its save was pending: that
    /// delete, later in the save queue, needs it to remove the written row.
    /// The stored notation takes the made one's place in the snapshot at
    /// once, and a read already in flight is dropped, so a script reading it
    /// by the id `make` answered finds it before the next refresh lands.
    /// `failure` says why it was not stored; a `make` waiting on it
    /// (`whenStored`) gets it as its error.
    func finishMade(_ madeID: UUID, stored: Notation?, failure: String? = nil) {
        if let stored { madeIDs[madeID] = stored.id }
        let failure = stored == nil ? (failure ?? "the store did not write it") : nil
        if let waiters = madeWaiters.removeValue(forKey: madeID) {
            // The make that asked is answered, so nothing needs the reason
            // kept for a later ask.
            for waiter in waiters { waiter.resume(returning: Self.madeError(failure)) }
        } else if let failure {
            madeFailures[madeID] = failure
        }
        guard let pending = pendingMade.removeValue(forKey: madeID) else { return }
        snapshotGeneration += 1
        scriptables[madeID] = nil
        let index = scriptingSnapshot.firstIndex { $0.id == madeID }
        let shown = index.map { scriptingSnapshot[$0] }
        scriptingSnapshot.removeAll { $0.id == madeID }
        if var stored, !scriptingSnapshot.contains(where: { $0.id == stored.id }) {
            // A script's write since the save read the content is queued
            // behind it (`noteScriptedContent`), as is a state it set
            // (`setScriptedState`); show what the script set.
            stored.content = pending.content
            if let shown {
                stored.state = shown.state
                stored.archivedAt = shown.archivedAt
            }
            scriptingSnapshot.insert(stored, at: min(index ?? scriptingSnapshot.count, scriptingSnapshot.count))
        }
        Task { await self.refreshScriptingSnapshot() }
    }

    /// `delete notation id "…"`: archives the notation if it is active, then
    /// deletes it. Gone from the snapshot at once; the store's writes go
    /// through the save queue, after any save still pending for it.
    func deleteScriptedNotation(_ id: UUID) {
        snapshotGeneration += 1
        scriptingSnapshot.removeAll { $0.id == id }
        scriptables[id] = nil
        let wasPending = pendingMade.removeValue(forKey: id) != nil
        let store = store
        NotationsSaveQueue.shared.enqueue { [weak self] in
            // A made notation's row has the id the store gave it, known once
            // its save (earlier in this queue) has run.
            let target = await MainActor.run { self?.madeIDs[id] } ?? id
            if wasPending, target == id { return }
            do {
                _ = try await store.archive(id: target)
                _ = try await store.deleteArchived(id: target)
            } catch {
                Self.logger.error("A scripted notation could not be deleted: \(error.localizedDescription)")
            }
        }
    }

    /// `set state of notation id "…" to "archived"` (or `"active"`). The
    /// snapshot changes at once; the store's write goes through the save
    /// queue, after any save still pending for it, and the `set` command
    /// waits for it (`whenStored`), so a store that refuses (one that cannot
    /// restore, or a branch that already has an active notation for the same
    /// fork point) is the script's error, and the refresh puts the snapshot
    /// back. Restoring is refused at once when the snapshot already holds an
    /// active notation for the same project, branch and fork point, the
    /// store's own rule.
    func setScriptedState(_ state: Notation.State, of id: UUID) throws {
        guard let index = scriptingSnapshot.firstIndex(where: { $0.id == id }) else {
            throw ScriptingError.noSuchElement(class: "notation", id: id.uuidString)
        }
        let current = scriptingSnapshot[index]
        guard current.state != state else { return }
        if state == .active, scriptingSnapshot.contains(where: {
            $0.id != id && $0.projectID == current.projectID && $0.branch == current.branch
                && $0.forkPoint == current.forkPoint && $0.state == .active
        }) {
            throw ScriptingError.unsupported(
                class: "notation", operation: "restore: branch \(current.branch) already has an active notation")
        }
        snapshotGeneration += 1
        let now = Date()
        scriptingSnapshot[index].state = state
        scriptingSnapshot[index].archivedAt = state == .archived ? now : nil
        pendingStateWrites[id, default: 0] += 1
        let store = store
        NotationsSaveQueue.shared.enqueue { [weak self] in
            let target = await MainActor.run { self?.madeIDs[id] } ?? id
            var failure: ScriptingError?
            do {
                let changed: Bool
                switch state {
                case .archived: changed = try await store.archive(id: target, at: now)
                case .active: changed = try await store.restore(id: target, at: now)
                }
                if !changed {
                    failure = .failed(class: "notation", operation: "set to \(state.rawValue)",
                                      reason: "the store holds it in another state, or no longer holds it")
                }
            } catch {
                Self.logger.error("A scripted notation state could not be set: \(error.localizedDescription)")
                failure = .failed(class: "notation", operation: "set to \(state.rawValue)",
                                  reason: error.localizedDescription)
            }
            await self?.refreshScriptingSnapshot()
            await MainActor.run { self?.finishStateWrite(id, failure: failure) }
        }
    }

    /// One of `id`'s state writes has run; once none is left, every `set`
    /// waiting on it is answered with the last failure, if there was one.
    func finishStateWrite(_ id: UUID, failure: ScriptingError?) {
        if let failure { stateFailures[id] = failure }
        let left = (pendingStateWrites[id] ?? 1) - 1
        guard left <= 0 else {
            pendingStateWrites[id] = left
            return
        }
        pendingStateWrites[id] = nil
        let outcome = stateFailures.removeValue(forKey: id)
        for waiter in stateWaiters.removeValue(forKey: id) ?? [] {
            waiter.resume(returning: outcome)
        }
    }

    /// The id the store knows a scripted notation by: the row a made
    /// notation's save wrote, or `id` itself. Read on the save queue, after
    /// that save has run.
    func storedID(forScripted id: UUID) -> UUID {
        madeIDs[id] ?? id
    }

    /// `nil` once a made notation is stored and every state write a script
    /// set on it has run, or the error that kept one out of the store; `nil`
    /// at once for a notation with nothing pending.
    func whenStored(madeID: UUID) async -> ScriptingError? {
        guard !isStopped else { return Self.quitting }
        if pendingMade[madeID] != nil {
            let made = await withCheckedContinuation { madeWaiters[madeID, default: []].append($0) }
            if let made { return made }
        } else if let failure = Self.madeError(madeFailures.removeValue(forKey: madeID)) {
            return failure
        }
        guard pendingStateWrites[madeID] != nil else { return nil }
        return await withCheckedContinuation { stateWaiters[madeID, default: []].append($0) }
    }

    private static func madeError(_ failure: String?) -> ScriptingError? {
        failure.map { .failed(class: "notation", operation: "made", reason: $0) }
    }

    /// The notation as last read, for a script.
    public func scriptedNotation(_ id: UUID) -> Notation? {
        scriptingSnapshot.first { $0.id == id }
    }

    private func scriptable(_ id: UUID) -> ScriptableNotation {
        if let existing = scriptables[id] { return existing }
        let made = ScriptableNotation(
            notationID: id, store: store,
            lookup: { [weak self] in self?.scriptedNotation($0) },
            contentWritten: { [weak self] in self?.noteScriptedContent($1, of: $0) },
            whenStored: { [weak self] in await self?.whenStored(madeID: $0) })
        scriptables[id] = made
        return made
    }

    /// Puts a script's write into `scriptingSnapshot` before the store has
    /// saved it, so the script reads back what it set. A read already in
    /// flight began before the write and is dropped; the save's own change
    /// brings the stored notation.
    func noteScriptedContent(_ content: String, of id: UUID) {
        guard let index = scriptingSnapshot.firstIndex(where: { $0.id == id }) else { return }
        snapshotGeneration += 1
        scriptingSnapshot[index].content = content
        guard pendingMade[id] != nil else { return }
        // A made notation's row has the store's id, not this one, so the
        // wrapper's own save misses it; write it again by the stored id once
        // the make's save (earlier in the queue) has given it.
        pendingMade[id]?.content = content
        let store = store
        NotationsSaveQueue.shared.enqueue { [weak self] in
            guard let target = await MainActor.run(body: { self?.madeIDs[id] }) else { return }
            _ = try? await store.updateContent(id: target, content: content)
        }
    }

    /// Re-reads every notation into `scriptingSnapshot`; a newer read
    /// supersedes one still in flight.
    public func refreshScriptingSnapshot() async {
        snapshotGeneration += 1
        let generation = snapshotGeneration
        let store = store
        let notations: [Notation]
        do {
            notations = try await Task.detached(priority: .utility) { try await store.all() }.value
        } catch {
            Self.logger.error("Notations could not be read for scripting: \(error.localizedDescription)")
            return
        }
        guard generation == snapshotGeneration else { return }
        scriptingSnapshot = notations + pendingMade.values.sorted { $0.createdAt < $1.createdAt }
        let current = Set(scriptingSnapshot.map(\.id))
        scriptables = scriptables.filter { current.contains($0.key) }
    }

    public func showWindow() {
        NotationsWindowController.present(store: store) { [weak self] in self?.goToProject($0) }
    }

    public override func start() throws {
        isStopped = false
        // Registered unopened so the toolkit's restore-on-launch can reopen it.
        NotationsWindowController.ensureCurrent(store: store) { [weak self] in self?.goToProject($0) }
        if !toolsRegistered {
            toolsRegistered = true
            registerTools(toolSource)
        }
        let changes = store.changes
        changesTask = Task { [weak self] in
            await self?.refreshScriptingSnapshot()
            for await _ in changes {
                guard let self else { return }
                await self.refreshScriptingSnapshot()
            }
        }
        reconcile(projectID: nil)
        timer = Timer.scheduledTimer(withTimeInterval: Self.reconcileInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reconcile(projectID: nil) }
        }
        keyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // The key window is the one that just became key; reading it here
            // keeps the non-`Sendable` notification out of the isolated closure.
            MainActor.assumeIsolated {
                guard let self, let window = NSApp.keyWindow,
                      let projectID = self.projectIDForWindow(window) else { return }
                self.reconcile(projectID: projectID)
            }
        }
    }

    /// Posted at quit: every pane and the window write their debounced edit
    /// now and wait for it, before the process ends.
    public static let flushPendingSavesNotification = Notification.Name("NotationsFlushPendingSaves")

    public override func terminate() async {
        NotificationCenter.default.post(name: Self.flushPendingSavesNotification, object: nil)
        await NotationsSaveQueue.shared.drain()
        await super.terminate()
    }

    public override func stop() {
        changesTask?.cancel()
        changesTask = nil
        timer?.invalidate()
        timer = nil
        if let keyObserver { NotificationCenter.default.removeObserver(keyObserver) }
        keyObserver = nil
        // A script still waiting on a save is answered now rather than left
        // to its Apple Event's timeout: once the feature has stopped, no one
        // is left to answer it when the save lands.
        isStopped = true
        for waiter in madeWaiters.values.joined() { waiter.resume(returning: Self.quitting) }
        for waiter in stateWaiters.values.joined() { waiter.resume(returning: Self.quitting) }
        madeWaiters = [:]
        stateWaiters = [:]
        madeFailures = [:]
    }

    /// One pass, off the main actor. `projectID` limits it to one project.
    public func reconcile(projectID: UUID?) {
        let days = settings.get(UserSettings.notationsArchivedRetentionDays)
        let reconciler = reconciler
        Task.detached(priority: .utility) {
            let summary = await reconciler.reconcile(retentionDays: days, projectID: projectID)
            if summary.archived > 0 || summary.deleted > 0 {
                Self.logger.info(
                    "Notations: archived \(summary.archived), deleted \(summary.deleted), skipped \(summary.skipped)")
            }
        }
    }
}
