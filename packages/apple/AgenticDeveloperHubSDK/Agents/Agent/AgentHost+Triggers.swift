import Foundation

// MARK: - Triggers

extension AgentHost {

    /// Runs `agentId` on something that arrived, in a new session of its own
    /// titled `Arrival: <title>`, in `mode` or else the agent's stored `arrival`.
    /// An unknown or disabled agent, or the mode `off`, is skipped and creates
    /// no session. `after` starts the turn and returns at once. `before` waits
    /// up to the agent's stored `deadlineSeconds`; at the deadline (at once when
    /// it is 0 or less) it interrupts the turn, which expires any approval the
    /// turn is waiting on, and returns `timedOut`. Never throws: an error
    /// starting the run is `failed`. The turn runs on the agent's
    /// `arrivalModel` when it has one, and its activity entries carry
    /// `input.kind` as their `trigger`.
    public func trigger(agentId: String, input: TriggerInput, mode: ArrivalMode? = nil) async -> TriggerOutcome {
        let agent: AgentDefinition
        do {
            guard let stored = try self.agent(agentId) else { return .skipped("No agent with id '\(agentId)'") }
            agent = stored
        } catch {
            return .failed(error.localizedDescription)
        }
        guard agent.enabled else { return .skipped("The agent '\(agentId)' is disabled") }
        let chosen = mode ?? agent.arrival
        if chosen == .off { return .skipped("The agent '\(agentId)' does not act on arrivals") }

        let session: UUID
        let stream: AsyncStream<AgentEnvelope>
        do {
            let title = AgentSessionInfo.arrivalTitlePrefix + input.title
            session = try createSession(agentId: agent.id, title: title).id
            stream = try send(Self.arrivalMessage(input), to: session, trigger: input.kind)
        } catch {
            return .failed(error.localizedDescription)
        }
        switch chosen {
        case .after, .off:
            return .started(session)
        case .before:
            return await decide(session: session, stream: stream, deadlineSeconds: agent.deadlineSeconds)
        }
    }

    /// The enabled agents whose `arrival` is not `off`, read from the store,
    /// so a synchronous caller can decide whether to hold an arrival.
    public nonisolated func arrivalAgents() throws -> [AgentDefinition] {
        try store.agents().filter { $0.enabled && $0.arrival != .off && $0.id != Self.externalPermissionSet }
    }

    /// The user message of an arrival run: what arrived, as given, and the
    /// rule that every change carries a reason.
    static func arrivalMessage(_ input: TriggerInput) -> String {
        """
        Something new arrived (kind: \(input.kind)).

        Payload:
        \(input.payloadJSON)

        Decide what to do with it using your tools. Give a reason on every change you make.
        """
    }

    /// Waits for the turn on `stream` to end, for at most `deadlineSeconds`,
    /// capped at `AgentDefinition.maxDeadlineSeconds`. `save` stores the value
    /// as given, and `Duration.seconds` traps on one too large to represent,
    /// so the cap is applied here, where the value becomes a sleep. A value
    /// that is not above 0 (NaN included) interrupts at once.
    private func decide(
        session: UUID, stream: AsyncStream<AgentEnvelope>, deadlineSeconds: Double
    ) async -> TriggerOutcome {
        guard deadlineSeconds > 0 else {
            interrupt(session)
            return .timedOut(session)
        }
        let deadline = min(deadlineSeconds, AgentDefinition.maxDeadlineSeconds)
        // Each child says which it is, so a stream that ended early (a deleted
        // session) is never taken for the deadline.
        let first = await withTaskGroup(of: Race.self) { group in
            group.addTask { await Self.outcome(of: stream, session: session).map(Race.finished) ?? .ended }
            group.addTask {
                try? await Task.sleep(for: .seconds(deadline))
                return .deadline
            }
            let first = await group.next() ?? .deadline
            group.cancelAll()
            return first
        }
        switch first {
        case .finished(let outcome):
            return outcome
        case .ended:
            return .failed(Self.sessionEndedMessage)
        case .deadline:
            // Whatever the turn produces from here on is never used.
            interrupt(session)
            return .timedOut(session)
        }
    }

    /// What `before` reports when the turn's stream ends with no outcome:
    /// the session was deleted while the turn ran.
    static let sessionEndedMessage = "The session ended before the turn finished"

    /// Which child of `decide`'s race finished first.
    private enum Race: Sendable {
        case finished(TriggerOutcome)
        case ended
        case deadline
    }

    /// The outcome the turn's stream ends with, its text deltas joined; nil
    /// when the stream ends (or the wait is cancelled) without one.
    private static func outcome(of stream: AsyncStream<AgentEnvelope>, session: UUID) async -> TriggerOutcome? {
        var text = ""
        for await envelope in stream {
            switch envelope.event {
            case .textDelta(let chunk):
                text += chunk
            case .turnFinished(let stopReason):
                return .decided(TriggerDecision(sessionId: session, stopReason: stopReason, text: text))
            case .turnFailed(let message):
                return .failed(message)
            default:
                continue
            }
        }
        return nil
    }
}
