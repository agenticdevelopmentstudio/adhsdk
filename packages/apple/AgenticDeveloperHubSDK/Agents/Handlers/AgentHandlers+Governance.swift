import Foundation

/// The error codes the governance routes add to `HandlerError`'s.
extension HandlerError {
    /// 403: the gate refused the call, the tool's effective permission is `never`.
    public static let refusedCode = "refused"
    /// 403: an approver denied the request to run the tool.
    public static let deniedCode = "denied"
    /// 408: no answer to the request to run the tool came in time.
    public static let approvalTimedOutCode = "approval_timed_out"
    /// 409: the approval request timed out before the answer arrived.
    public static let expiredCode = "expired"
    /// 409: the activity entry is already undone.
    public static let alreadyUndoneCode = "already_undone"
    /// 409: the activity entry has no inverse.
    public static let notInvertibleCode = "not_invertible"
    /// 404: the thing an undo acts on no longer exists.
    public static let targetNotFoundCode = "target_not_found"
    /// 404: the host ships no default definition for the agent.
    public static let noDefaultCode = "no_default"
    /// 400: the activity feed was asked for on a transport that cannot
    /// stream it (XPC, whose feed is a push channel).
    public static let useActivityChannelCode = "use_activity_channel"
}

// MARK: - Governance routes

/// The routes that govern tool calls: each permission set's overrides, the
/// pending approvals and their answers, and the activity log with its undo.
/// The handlers authenticate nobody; `by` and `caller` label the record only.
extension AgentHandlers {

    // MARK: permissions

    func permissions(_ request: HandlerRequest) async throws -> HandlerResponse {
        let path = request.path
        switch (request.method, path.count) {
        case ("GET", 2):
            return .encoded(try await host.permissions(in: path[1]))
        case ("PUT", 3):
            guard let object = request.jsonObject() else { return HandlerError.badRequest("Expected a JSON object") }
            let permission: ToolPermission?
            switch object["permission"] {
            case is NSNull:
                permission = nil
            case let raw as String where ToolPermission(rawValue: raw) != nil:
                permission = ToolPermission(rawValue: raw)
            default:
                return HandlerError.badRequest("`permission` must be null, \"auto\", \"ask\" or \"never\"")
            }
            do {
                return .encoded(try await host.setPermission(permission, tool: path[2], in: path[1]))
            } catch let error as AgentToolError {
                return Self.response(for: error)
            }
        default:
            return HandlerError.noRoute
        }
    }

    // MARK: approvals

    func approvals(_ request: HandlerRequest) async throws -> HandlerResponse {
        let path = request.path
        if request.method == "GET", path.count == 1 {
            return .encoded(await host.pendingApprovals())
        }
        guard path.count >= 2, path.count <= 3 else { return HandlerError.noRoute }
        let approve: Bool
        switch (request.method, path.count > 2 ? path[2] : nil) {
        case ("GET", nil):
            guard let id = UUID(uuidString: path[1]), let approval = await host.approval(id) else {
                return HandlerError.notFound("No approval request with id '\(path[1])'")
            }
            return .encoded(approval)
        case ("POST", "approve"): approve = true
        case ("POST", "deny"): approve = false
        default: return HandlerError.noRoute
        }
        guard let id = UUID(uuidString: path[1]) else {
            return HandlerError.notFound("No approval request with id '\(path[1])'")
        }
        guard let object = request.jsonObject() else { return HandlerError.badRequest("Expected a JSON object") }
        do throws(ApprovalError) {
            return .encoded(try await host.resolveApproval(id, approve: approve, by: Self.label(object["by"])))
        } catch {
            return Self.response(for: error)
        }
    }

    // MARK: activity

    func activity(_ request: HandlerRequest) async throws -> HandlerResponse {
        let path = request.path
        switch (request.method, path.count) {
        case ("GET", 1):
            return try activityList(request.query)
        case ("GET", 2) where path[1] == "stream":
            // Before `activity/<id>`, so `stream` is never read as an id.
            return .activity(host.activityFeed())
        case ("GET", 2):
            guard let id = UUID(uuidString: path[1]), let entry = try host.activityLog.entry(id) else {
                return HandlerError.notFound("No activity entry with id '\(path[1])'")
            }
            return .encoded(entry)
        case ("POST", 3) where path[2] == "undo":
            guard let id = UUID(uuidString: path[1]) else {
                return HandlerError.notFound(ActivityError.notFound.localizedDescription)
            }
            guard let object = request.jsonObject() else { return HandlerError.badRequest("Expected a JSON object") }
            // Mapped as `POST tools/<name>` maps them: an inverse naming a
            // tool the host no longer has is 404, any other error the inverse
            // throws is 422, never a 500.
            do {
                return .encoded(try await host.undo(id, by: ToolCallContext(caller: Self.label(object["caller"]))))
            } catch let error as ActivityError {
                return Self.response(for: error)
            } catch let error as AgentToolError {
                return Self.response(for: error)
            } catch {
                return HandlerError.unprocessable(error.localizedDescription)
            }
        default:
            return HandlerError.noRoute
        }
    }

    /// `GET activity`: newest first, `limit` (absent or -1 for all) entries,
    /// narrowed to the `agent` and `session` query values when present.
    private func activityList(_ query: [String: String]) throws -> HandlerResponse {
        var limit = -1
        if let raw = query["limit"] {
            guard let value = Int(raw), value >= -1 else {
                return HandlerError.badRequest("`limit` must be an integer of -1 or more")
            }
            limit = value
        }
        var sessionId: UUID?
        if let raw = query["session"] {
            guard let id = UUID(uuidString: raw) else {
                return HandlerError.badRequest("`session` must be a session id")
            }
            sessionId = id
        }
        return .encoded(try host.activityLog.entries(limit: limit, agentId: query["agent"], sessionId: sessionId))
    }

    // MARK: - Errors

    /// An approval answer that did not apply: 404 an unknown request, 409
    /// `conflict` when it holds the other answer, 409 `expired` when it timed out.
    static func response(for error: ApprovalError) -> HandlerResponse {
        switch error {
        case .notFound(let id):
            return HandlerError.notFound("No approval request with id '\(id.uuidString)'")
        case .conflict(let request):
            return HandlerError.conflict("The approval request was already \(request.status.rawValue)")
        case .expired:
            return .error(409, HandlerError.expiredCode, "The approval request expired before the answer arrived")
        }
    }

    /// An undo that did not run: 404 `not_found` or `target_not_found`, 409
    /// `already_undone`, `not_invertible` or `conflict`. (The undo route maps
    /// an `AgentToolError` and any other error as the tools route does.)
    static func response(for error: ActivityError) -> HandlerResponse {
        let message = error.localizedDescription
        switch error {
        case .notFound: return HandlerError.notFound(message)
        case .targetNotFound: return .error(404, HandlerError.targetNotFoundCode, message)
        case .alreadyUndone: return .error(409, HandlerError.alreadyUndoneCode, message)
        case .notInvertible: return .error(409, HandlerError.notInvertibleCode, message)
        case .conflict: return HandlerError.conflict(message)
        }
    }
}
