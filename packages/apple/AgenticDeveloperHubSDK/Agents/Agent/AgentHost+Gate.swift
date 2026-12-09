import Foundation

/// One tool's permission in one permission set: the effective value, the
/// tool's own default, and whether the set overrides it.
/// One tool's permission in a set. Encodes the default as `default`, the key
/// `GET tools` uses.
public struct ToolPermissionInfo: Codable, Sendable, Equatable {
    public var tool: String
    /// What the gate applies: the set's override, else the tool's default.
    public var permission: ToolPermission
    public var defaultPermission: ToolPermission
    /// Whether the set holds a value for the tool.
    public var overridden: Bool
    public var mutating: Bool

    public init(
        tool: String, permission: ToolPermission, defaultPermission: ToolPermission, overridden: Bool, mutating: Bool
    ) {
        self.tool = tool
        self.permission = permission
        self.defaultPermission = defaultPermission
        self.overridden = overridden
        self.mutating = mutating
    }

    /// `default`, as `GET tools` names the tool's default.
    private enum CodingKeys: String, CodingKey {
        case tool, permission, overridden, mutating
        case defaultPermission = "default"
    }
}

// MARK: - Permissions

extension AgentHost {

    /// Every host tool's permission in `set` (an agent id or `external`), in
    /// tool order. Throws `agentNotFound` for any other set.
    public func permissions(in set: String) throws -> [ToolPermissionInfo] {
        let overrides = try permissionOverrides(in: set)
        return tools.map { Self.permissionInfo($0, overrides: overrides) }
    }

    /// Stores `permission` as the set's override for `tool`, or clears the
    /// override when it is nil, and returns the tool's updated permission.
    /// Throws `agentNotFound` for an unknown set and `AgentToolError.unknownTool`
    /// for a tool the host does not offer (undo-only tools included), storing nothing.
    @discardableResult
    public func setPermission(
        _ permission: ToolPermission?, tool name: String, in set: String
    ) throws -> ToolPermissionInfo {
        var overrides = try permissionOverrides(in: set)
        guard let tool = tools.first(where: { $0.name == name }) else { throw AgentToolError.unknownTool(name) }
        overrides[name] = permission
        if set == Self.externalPermissionSet {
            try store.savePermissionSet(overrides, id: set)
        } else if var agent = try store.agent(set) {
            agent.toolPermissions = overrides
            try store.save(agent)
        } else {
            throw AgentHostError.agentNotFound(set)
        }
        return Self.permissionInfo(tool, overrides: overrides)
    }

    /// The overrides the set holds: the `external` set's stored ones, or the
    /// agent's `toolPermissions`. Throws `agentNotFound` for any other set.
    func permissionOverrides(in set: String) throws -> [String: ToolPermission] {
        if set == Self.externalPermissionSet { return try store.permissionSet(set) }
        guard let agent = try store.agent(set) else { throw AgentHostError.agentNotFound(set) }
        return agent.toolPermissions
    }

    static func permissionInfo(_ tool: any AgentTool, overrides: [String: ToolPermission]) -> ToolPermissionInfo {
        let override = overrides[tool.name]
        return ToolPermissionInfo(
            tool: tool.name,
            permission: override ?? tool.permissionDefault,
            defaultPermission: tool.permissionDefault,
            overridden: override != nil,
            mutating: tool.isMutating)
    }

    // MARK: - The gate

    /// The one gate every tool call passes, a model's and an external one,
    /// reads included. `auto` returns; `never` throws `refused`; `ask` opens an
    /// approval and waits: approved returns, denied throws `denied`, expired
    /// throws `approvalTimedOut`. A turn's approval is announced on its session
    /// (`approval_requested`, then `approval_resolved`); an external one is not.
    /// When the waiting task is cancelled the approval expires and the call
    /// ends as cancelled, never as timed out.
    ///
    /// Answers the approval behind a call it lets through: nil for `auto`, the
    /// request with outcome `approved` for an `ask`. A denied or timed-out
    /// `ask` is recorded in the activity log (`recordRefusedAsk`) before it
    /// throws; a `never` refusal and a cancelled wait are not.
    @discardableResult
    func gate(
        _ tool: any AgentTool, argumentsJSON: String, context: ToolCallContext, actor: ApprovalActor,
        overrides: [String: ToolPermission], trigger: String? = nil, callId: String? = nil
    ) async throws -> ActivityApproval? {
        switch overrides[tool.name] ?? tool.permissionDefault {
        case .auto:
            return nil
        case .never:
            throw AgentToolError.refused(tool: tool.name)
        case .ask:
            break
        }
        let session = actor == .agent ? context.sessionId : nil
        let draft = ApprovalDraft(
            actor: actor, agentId: context.agentId, caller: context.caller, sessionId: session,
            tool: tool.name, argumentsJSON: argumentsJSON, reason: Self.reason(in: argumentsJSON))
        let opened = await approvals.open(draft, timeout: approvalTimeout)
        if let session { emit(.approvalRequested(opened), session: session) }
        let resolved: ApprovalRequest
        do {
            resolved = try await approvals.wait(opened.id)
        } catch {
            // Only `notFound`: the request left the broker's retention before
            // this waiter resumed, which only an expiry long past can cause.
            // The broker resolved it as expired, so the session hears that.
            if let session { emitResolved(Self.expired(opened), session: session) }
            if Task.isCancelled { throw CancellationError() }
            recordRefusedAsk(
                RefusedAsk(tool: tool, argumentsJSON: argumentsJSON, context: context, actor: actor,
                           trigger: trigger, callId: callId),
                approval: ActivityApproval(requestId: opened.id.uuidString, outcome: .expired, answeredBy: nil))
            throw AgentToolError.approvalTimedOut(tool: tool.name)
        }
        // Every resolution reaches the session, so a client never keeps a
        // card for a request that can no longer be answered.
        if let session { emitResolved(resolved, session: session) }
        // A cancelled waiter gets its request back expired: an interrupt, a
        // trigger deadline or a deleted session, not a timeout.
        if Task.isCancelled { throw CancellationError() }
        let refused = RefusedAsk(
            tool: tool, argumentsJSON: argumentsJSON, context: context, actor: actor, trigger: trigger, callId: callId)
        let requestId = resolved.id.uuidString
        switch resolved.status {
        case .approved:
            return ActivityApproval(requestId: requestId, outcome: .approved, answeredBy: resolved.resolvedBy)
        case .denied:
            let approval = ActivityApproval(requestId: requestId, outcome: .denied, answeredBy: resolved.resolvedBy)
            recordRefusedAsk(refused, approval: approval)
            throw AgentToolError.denied(tool: tool.name)
        case .expired, .pending:
            let approval = ActivityApproval(requestId: requestId, outcome: .expired, answeredBy: nil)
            recordRefusedAsk(refused, approval: approval)
            throw AgentToolError.approvalTimedOut(tool: tool.name)
        }
    }

    /// A gated call whose `ask` was denied or timed out, as the log records it.
    struct RefusedAsk {
        var tool: any AgentTool
        var argumentsJSON: String
        var context: ToolCallContext
        var actor: ApprovalActor
        var trigger: String?
        var callId: String?
    }

    /// Records a denied or timed-out `ask`: the call's actor, its reason, the
    /// tool's `describe(arguments:)` as the summary (it never ran, so it has
    /// no outcome), no inverse (so undo answers `notInvertible`) and the
    /// approval. Reports it on the session as an `activity` event, as a
    /// change is reported: a turn's while the turn is alive, an external
    /// call's when it names a session.
    private func recordRefusedAsk(_ refused: RefusedAsk, approval: ActivityApproval) {
        let context = refused.context
        let entry = ActivityEntry(
            actor: refused.actor == .agent ? .agent : .external,
            agentId: context.agentId ?? context.caller,
            sessionId: context.sessionId,
            tool: refused.tool.name,
            argumentsJSON: refused.argumentsJSON,
            reason: Self.reason(in: refused.argumentsJSON),
            summary: refused.tool.describe(arguments: refused.argumentsJSON),
            approval: approval,
            trigger: refused.trigger,
            callId: refused.callId)
        if let session = context.sessionId, refused.actor == .external || hasTurn(session) {
            emit(.activity(entry), session: session)
        }
        record(entry)
    }

    /// Emits `approval_resolved` on the session, unless the session was
    /// deleted meanwhile (its turn no longer registered), which ends every
    /// stream on it and must not start a new event count.
    private func emitResolved(_ request: ApprovalRequest, session: UUID) {
        guard hasTurn(session) else { return }
        emit(.approvalResolved(request), session: session)
    }

    /// `request` as the broker expires it: `expired`, resolved now.
    private static func expired(_ request: ApprovalRequest) -> ApprovalRequest {
        var copy = request
        copy.status = .expired
        copy.resolvedAt = AgentsJSON.now()
        return copy
    }

    // MARK: - Approvals

    /// The approvals still waiting for an answer, oldest first.
    public nonisolated func pendingApprovals() async -> [ApprovalRequest] {
        await approvals.pending()
    }

    /// A pending approval, or one of the broker's recently resolved ones.
    public nonisolated func approval(_ id: UUID) async -> ApprovalRequest? {
        await approvals.request(id)
    }

    /// Answers an approval: the same decision again returns it unchanged; the
    /// other decision throws `conflict`, a late answer `expired`, an unknown id
    /// `notFound`.
    @discardableResult
    public nonisolated func resolveApproval(
        _ id: UUID, approve: Bool, by resolver: String
    ) async throws(ApprovalError) -> ApprovalRequest {
        try await approvals.resolve(id, approve: approve, by: resolver)
    }
}
