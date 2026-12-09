import Foundation

/// Who made the call an approval is about.
public enum ApprovalActor: String, Codable, Sendable, Equatable {
    /// An agent's turn.
    case agent
    /// An external caller running a tool directly (`runTool`, MCP).
    case external
}

/// Where an approval stands. A request is `pending` until it resolves and never
/// leaves a resolved status.
public enum ApprovalStatus: String, Codable, Sendable, Equatable {
    case pending, approved, denied, expired
}

/// The fields of an approval its opener supplies; the broker adds the id, the
/// times and the status.
public struct ApprovalDraft: Sendable, Equatable {
    public var actor: ApprovalActor
    public var agentId: String?
    public var caller: String
    public var sessionId: UUID?
    public var tool: String
    public var argumentsJSON: String
    public var reason: String?

    public init(
        actor: ApprovalActor, agentId: String?, caller: String, sessionId: UUID?,
        tool: String, argumentsJSON: String, reason: String?
    ) {
        self.actor = actor
        self.agentId = agentId
        self.caller = caller
        self.sessionId = sessionId
        self.tool = tool
        self.argumentsJSON = argumentsJSON
        self.reason = reason
    }
}

/// A tool call waiting for, or past, a person's decision.
///
/// Wire JSON is snake-cased: `id`, `created_at`, `expires_at`, `actor`,
/// `agent_id`, `caller`, `session_id`, `tool`, `arguments` (the arguments as a
/// JSON string, as on `tool_started`), `reason`, `status`, `resolved_at`,
/// `resolved_by`. Optional values are omitted when nil.
public struct ApprovalRequest: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var createdAt: Date
    public var expiresAt: Date
    public var actor: ApprovalActor
    public var agentId: String?
    public var caller: String
    public var sessionId: UUID?
    public var tool: String
    public var argumentsJSON: String
    public var reason: String?
    public var status: ApprovalStatus
    public var resolvedAt: Date?
    /// Who answered; nil for an expired request.
    public var resolvedBy: String?

    public init(
        id: UUID = UUID(), createdAt: Date, expiresAt: Date, actor: ApprovalActor, agentId: String?,
        caller: String, sessionId: UUID?, tool: String, argumentsJSON: String, reason: String?,
        status: ApprovalStatus = .pending, resolvedAt: Date? = nil, resolvedBy: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.actor = actor
        self.agentId = agentId
        self.caller = caller
        self.sessionId = sessionId
        self.tool = tool
        self.argumentsJSON = argumentsJSON
        self.reason = reason
        self.status = status
        self.resolvedAt = resolvedAt
        self.resolvedBy = resolvedBy
    }

    init(draft: ApprovalDraft, id: UUID, createdAt: Date, expiresAt: Date) {
        self.init(
            id: id, createdAt: createdAt, expiresAt: expiresAt, actor: draft.actor, agentId: draft.agentId,
            caller: draft.caller, sessionId: draft.sessionId, tool: draft.tool,
            argumentsJSON: draft.argumentsJSON, reason: draft.reason)
    }

    private enum CodingKeys: String, CodingKey {
        case id, actor, caller, tool, reason, status
        case createdAt = "created_at"
        case expiresAt = "expires_at"
        case agentId = "agent_id"
        case sessionId = "session_id"
        case argumentsJSON = "arguments"
        case resolvedAt = "resolved_at"
        case resolvedBy = "resolved_by"
    }
}

/// Shows approvals to a person and takes them away again. The broker calls
/// `present` when a request opens and `withdraw` when it resolves by any route
/// (approve, deny, expiry, a cancelled waiter); the request's status says how.
/// Calls arrive in order, one at a time, off the broker, so a presenter may
/// call back into the broker.
public protocol ApprovalPresenter: Sendable {
    func present(_ request: ApprovalRequest) async
    func withdraw(_ request: ApprovalRequest) async
}

/// Why `resolve` or `wait` refused.
public enum ApprovalError: Error, Equatable, Sendable {
    /// The broker holds no request with this id (never opened, or resolved
    /// longer ago than the retained 256).
    case notFound(UUID)
    /// The request already holds the other decision.
    case conflict(ApprovalRequest)
    /// The request expired before the answer arrived.
    case expired(ApprovalRequest)
}

/// The broker's sense of time: the wall clock for a request's times, and a
/// sleep until a deadline for its expiry. Tests inject one they advance.
public struct ApprovalClock: Sendable {
    public var now: @Sendable () -> Date
    /// Returns at `deadline`, or throws when the sleeping task is cancelled.
    public var sleep: @Sendable (_ until: Date) async throws -> Void

    public init(now: @escaping @Sendable () -> Date, sleep: @escaping @Sendable (_ until: Date) async throws -> Void) {
        self.now = now
        self.sleep = sleep
    }

    /// The system clock.
    public static let system = ApprovalClock(
        now: { Date() },
        sleep: { deadline in
            let seconds = deadline.timeIntervalSinceNow
            if seconds > 0 { try await Task.sleep(for: .seconds(seconds)) }
        })
}

/// Holds the approvals an `ask` permission opens, in memory only: opens them,
/// lets callers wait on and answer them, expires them at their deadline, and
/// tells the presenter. A restart loses every request.
public actor ApprovalBroker {
    /// How many resolved requests the broker keeps, so a late or repeated
    /// answer gets a precise reply.
    public static let resolvedRetention = 256

    private let clock: ApprovalClock
    private var presenter: (any ApprovalPresenter)?
    private let presenterQueue: AsyncStream<PresenterCall>.Continuation

    /// Pending requests, and their ids oldest first.
    private var pendingByID: [UUID: ApprovalRequest] = [:]
    private var pendingOrder: [UUID] = []
    /// The last `resolvedRetention` resolved requests, and their ids oldest first.
    private var resolvedByID: [UUID: ApprovalRequest] = [:]
    private var resolvedOrder: [UUID] = []
    /// Everyone suspended in `wait`, per request.
    private var waiters: [UUID: [CheckedContinuation<ApprovalRequest, Never>]] = [:]
    /// Each pending request's expiry task.
    private var deadlines: [UUID: Task<Void, Never>] = [:]

    public init(clock: ApprovalClock = .system) {
        self.clock = clock
        let (stream, continuation) = AsyncStream.makeStream(of: PresenterCall.self)
        presenterQueue = continuation
        // One consumer keeps the presenter's calls in order (a withdraw never
        // overtakes its present) without the broker ever awaiting a presenter.
        Task {
            for await call in stream { await call.run() }
        }
    }

    deinit {
        presenterQueue.finish()
    }

    /// Attaches the presenter that later opens and resolutions go to, and
    /// presents to it every request already pending, oldest first, so one
    /// opened before any presenter was attached is shown rather than left to
    /// expire unseen (and later withdrawn without ever being presented).
    public func setPresenter(_ presenter: (any ApprovalPresenter)?) {
        self.presenter = presenter
        for id in pendingOrder {
            if let request = pendingByID[id] { enqueue(.present, request) }
        }
    }

    /// Opens a `pending` request that expires `timeout` from now, and presents it.
    ///
    /// Its times are whole seconds, as the wire carries them
    /// (`AgentsJSON.wholeSecond`): created rounds down, the deadline rounds up,
    /// so a request never expires before `timeout` has passed.
    @discardableResult
    public func open(_ draft: ApprovalDraft, timeout: Duration) -> ApprovalRequest {
        let now = clock.now()
        let request = ApprovalRequest(
            draft: draft, id: UUID(), createdAt: AgentsJSON.wholeSecond(now),
            expiresAt: AgentsJSON.wholeSecond(now.addingTimeInterval(timeout.timeInterval), .up))
        pendingByID[request.id] = request
        pendingOrder.append(request.id)
        let clock = clock
        let id = request.id
        let expiresAt = request.expiresAt
        deadlines[id] = Task { [weak self] in
            do { try await clock.sleep(expiresAt) } catch { return }
            await self?.finish(id, status: .expired, by: nil)
        }
        enqueue(.present, request)
        return request
    }

    /// The request once it resolves: as answered, or as `expired` at its
    /// deadline. When the waiting task is cancelled, the request expires (for
    /// every waiter) and this returns it. Throws only `ApprovalError.notFound`.
    public func wait(_ id: UUID) async throws(ApprovalError) -> ApprovalRequest {
        if let resolved = resolvedByID[id] { return resolved }
        guard let opened = pendingByID[id] else { throw .notFound(id) }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                // Runs on the broker: the request may have resolved, been
                // cancelled or passed its deadline since the check above.
                if let current = pendingByID[id] {
                    guard Task.isCancelled || clock.now() >= current.expiresAt else {
                        waiters[id, default: []].append(continuation)
                        return
                    }
                    finish(id, status: .expired, by: nil)
                }
                let expiredNow = Self.expired(opened, at: AgentsJSON.wholeSecond(clock.now()))
                continuation.resume(returning: resolvedByID[id] ?? expiredNow)
            }
        } onCancel: {
            Task { await self.finish(id, status: .expired, by: nil) }
        }
    }

    /// Answers a request. The same decision again returns it unchanged.
    public func resolve(_ id: UUID, approve: Bool, by resolver: String) throws(ApprovalError) -> ApprovalRequest {
        let decision: ApprovalStatus = approve ? .approved : .denied
        if let current = pendingByID[id], clock.now() >= current.expiresAt {
            finish(id, status: .expired, by: nil)
        }
        if let answered = finish(id, status: decision, by: resolver) {
            return answered
        }
        guard let resolved = resolvedByID[id] else { throw .notFound(id) }
        switch resolved.status {
        case decision: return resolved
        case .expired: throw .expired(resolved)
        default: throw .conflict(resolved)
        }
    }

    /// The requests still pending, oldest first.
    public func pending() -> [ApprovalRequest] {
        pendingOrder.compactMap { pendingByID[$0] }
    }

    /// A pending request, or one of the last `resolvedRetention` resolved.
    public func request(_ id: UUID) -> ApprovalRequest? {
        pendingByID[id] ?? resolvedByID[id]
    }

    // MARK: - Resolution

    /// Moves a pending request to `status`, wakes its waiters and withdraws it.
    /// Nil when it was no longer pending, which leaves everything unchanged.
    @discardableResult
    private func finish(_ id: UUID, status: ApprovalStatus, by resolver: String?) -> ApprovalRequest? {
        guard var request = pendingByID.removeValue(forKey: id) else { return nil }
        pendingOrder.removeAll { $0 == id }
        request.status = status
        request.resolvedAt = AgentsJSON.wholeSecond(clock.now())
        request.resolvedBy = resolver
        retain(request)
        deadlines.removeValue(forKey: id)?.cancel()
        for waiter in waiters.removeValue(forKey: id) ?? [] {
            waiter.resume(returning: request)
        }
        enqueue(.withdraw, request)
        return request
    }

    private func retain(_ request: ApprovalRequest) {
        resolvedByID[request.id] = request
        resolvedOrder.append(request.id)
        while resolvedOrder.count > Self.resolvedRetention {
            resolvedByID.removeValue(forKey: resolvedOrder.removeFirst())
        }
    }

    /// `request` as expired at `date`: what a waiter gets in the one case the
    /// broker no longer holds the request it resolved (evicted from retention
    /// before the waiter resumed), so `wait` stays total rather than trapping.
    private static func expired(_ request: ApprovalRequest, at date: Date) -> ApprovalRequest {
        var copy = request
        copy.status = .expired
        copy.resolvedAt = date
        return copy
    }

    // MARK: - Presenter

    private func enqueue(_ kind: PresenterCall.Kind, _ request: ApprovalRequest) {
        guard let presenter else { return }
        presenterQueue.yield(PresenterCall(kind: kind, request: request, presenter: presenter))
    }

    private struct PresenterCall: Sendable {
        enum Kind: Sendable { case present, withdraw }
        let kind: Kind
        let request: ApprovalRequest
        let presenter: any ApprovalPresenter

        func run() async {
            switch kind {
            case .present: await presenter.present(request)
            case .withdraw: await presenter.withdraw(request)
            }
        }
    }
}

private extension Duration {
    /// The duration in seconds, as a `TimeInterval`.
    var timeInterval: TimeInterval {
        let parts = components
        return TimeInterval(parts.seconds) + TimeInterval(parts.attoseconds) / 1e18
    }
}
