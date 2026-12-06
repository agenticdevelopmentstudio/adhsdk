import Foundation

// MARK: - Undo

extension AgentHost {

    /// Undoes an activity entry by running its inverse, without the gate,
    /// because undo is the user's action. The inverse is found among `tools`
    /// and `undoTools`. On success the undo is recorded as an entry of its own
    /// (`undoOf` the original, reason `Undo: <summary>`, its own inverse) and the
    /// original is then marked undone by it.
    ///
    /// The entry is claimed before the inverse runs, so a second undo while one
    /// is in flight throws `alreadyUndone` without running anything. A failed
    /// inverse records and marks nothing; a classified tool error maps to
    /// `targetNotFound` or `conflict`, any other error propagates unchanged.
    /// Either way the claim is released, so the undo can be retried.
    public func undo(_ entryId: UUID, by context: ToolCallContext) async throws -> UndoResult {
        guard let original = try activityLog.entry(entryId) else { throw ActivityError.notFound }
        guard original.undoneAt == nil, !undoing.contains(entryId) else { throw ActivityError.alreadyUndone }
        guard let inverse = original.inverse else { throw ActivityError.notInvertible }
        undoing.insert(entryId)
        defer { undoing.remove(entryId) }

        guard let tool = (tools + undoTools).first(where: { $0.name == inverse.tool }) else {
            throw AgentToolError.unknownTool(inverse.tool)
        }
        let outcome: ToolOutcome
        do {
            outcome = try await tool.run(argumentsJSON: inverse.argumentsJSON, context: context)
        } catch let error as any ClassifiedToolError {
            switch error.toolFailureKind {
            case .notFound: throw ActivityError.targetNotFound(error.localizedDescription)
            case .conflict: throw ActivityError.conflict(error.localizedDescription)
            }
        }

        let undo = ActivityEntry(
            actor: context.agentId == nil ? .user : .agent,
            agentId: context.agentId ?? context.caller,
            sessionId: context.sessionId,
            tool: inverse.tool,
            argumentsJSON: inverse.argumentsJSON,
            reason: "Undo: \(original.summary)",
            summary: outcome.summary,
            inverse: outcome.inverse,
            undoOf: original.id)
        try activityLog.record(undo)
        let undoneAt = Date()
        guard try activityLog.markUndone(original.id, by: undo.id, at: undoneAt) else {
            throw ActivityError.alreadyUndone
        }
        var undone = original
        undone.undoneAt = undoneAt
        undone.undoneBy = undo.id
        return UndoResult(undone: undone, undo: undo)
    }
}
