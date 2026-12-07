import Foundation
import AgenticDeveloperHubSDKDatabase
import AIPluginKit
import os

/// Why the host refused a request.
public enum AgentHostError: Error, LocalizedError, Equatable {
    case agentNotFound(String)
    case agentDisabled(String)
    case sessionNotFound(UUID)
    /// The session already has a turn running.
    case turnInProgress(UUID)
    case invalidAgent(String)
    /// `send` was given text that is empty or only whitespace.
    case emptyMessage

    public var errorDescription: String? {
        switch self {
        case .agentNotFound(let id): return "No agent with id '\(id)'"
        case .agentDisabled(let id): return "The agent '\(id)' is disabled"
        case .sessionNotFound(let id): return "No session with id \(id.uuidString)"
        case .turnInProgress(let id): return "Session \(id.uuidString) already has a turn running"
        case .invalidAgent(let reason): return reason
        case .emptyMessage: return "The message text is empty"
        }
    }
}

/// Hosts a set of agents over one set of tools: stores their definitions and
/// sessions, runs their turns through the model registry's plugins, and
/// streams what happens as `AgentEnvelope`s.
public actor AgentHost {

    /// The caller name a tool sees when an agent's turn runs it.
    public static let agentCaller = "agent"

    /// The only permission set that is not an agent's: the one the gate
    /// applies to external calls (`runTool`, MCP). It is never an agent.
    public static let externalPermissionSet = "external"

    /// How long an approval the gate opens waits for an answer by default.
    public static let defaultApprovalTimeout: Duration = .seconds(120)

    public nonisolated let tools: [any AgentTool]

    /// Holds the approvals the gate opens; attach a presenter here, and answer
    /// through it or through `resolveApproval`.
    public nonisolated let approvals: ApprovalBroker

    /// Every change a tool made, from a turn, an external call or the host's
    /// own user path (which records into it directly).
    public nonisolated let activityLog: ActivityLog

    let store: AgentStore
    /// Tools only undo runs: never offered to a model, never reachable by
    /// `runTool`, never listed.
    let undoTools: [any AgentTool]
    let approvalTimeout: Duration
    /// The definitions the host was built with, exactly as given, for
    /// `defaultAgent(_:)`.
    nonisolated let defaults: [AgentDefinition]
    /// Entries whose undo is running, claimed before the inverse runs.
    var undoing: Set<UUID> = []
    private let registry: ModelRegistry
    private let runtime: DaemonAIChat.PluginRuntime
    private let maxToolRounds: Int

    private var turns: [UUID: (token: UUID, task: Task<Void, Never>)] = [:]
    private var turnStreams: [UUID: AsyncStream<AgentEnvelope>.Continuation] = [:]
    private var tails: [UUID: [UUID: AsyncStream<AgentEnvelope>.Continuation]] = [:]
    private var nextSeq: [UUID: Int] = [:]

    /// - Parameters:
    ///   - database: where the host keeps its tables (roosterd passes `events.sqlite`).
    ///   - defaults: agents inserted when their id is absent; an edited one is
    ///     kept. A default with the reserved id `external` throws `invalidAgent`.
    ///   - maxToolRounds: model round trips a turn may make before it fails;
    ///     a value below 1 is taken as 1.
    ///   - undoTools: tools only `undo` runs (an inverse may need one no model
    ///     should call); they are not in `tools`.
    ///   - approvals: the broker the gate opens approvals on.
    ///   - approvalTimeout: how long each approval waits before it expires.
    public init(
        database: BoundedDatabase,
        registry: ModelRegistry,
        tools: [any AgentTool],
        defaults: [AgentDefinition],
        runtime: DaemonAIChat.PluginRuntime = .live,
        maxToolRounds: Int = 16,
        undoTools: [any AgentTool] = [],
        approvals: ApprovalBroker = ApprovalBroker(),
        approvalTimeout: Duration = AgentHost.defaultApprovalTimeout
    ) throws {
        self.store = try AgentStore(database: database)
        self.activityLog = try ActivityLog(database: database)
        self.registry = registry
        self.tools = tools
        self.undoTools = undoTools
        self.approvals = approvals
        self.approvalTimeout = approvalTimeout
        self.defaults = defaults
        self.runtime = runtime
        self.maxToolRounds = max(1, maxToolRounds)
        if defaults.contains(where: { $0.id == Self.externalPermissionSet }) {
            throw AgentHostError.invalidAgent("The id '\(Self.externalPermissionSet)' is reserved")
        }
        try store.insertDefaults(defaults)
        if try store.agent(Self.externalPermissionSet) != nil {
            // Stored before the id was reserved: hidden, and its sessions never run.
            Self.logger.warning("an agent stored with the reserved id 'external' is ignored")
        }
    }

    // MARK: - Agents

    /// Every agent, by id. The `external` permission set is never one.
    public func agents() throws -> [AgentDefinition] {
        try store.agents().filter { $0.id != Self.externalPermissionSet }
    }

    public func agent(_ id: String) throws -> AgentDefinition? {
        id == Self.externalPermissionSet ? nil : try store.agent(id)
    }

    public func save(_ agent: AgentDefinition) throws {
        if agent.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw AgentHostError.invalidAgent("An agent needs an id")
        }
        if agent.id == Self.externalPermissionSet {
            throw AgentHostError.invalidAgent("The id '\(Self.externalPermissionSet)' is reserved")
        }
        if agent.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw AgentHostError.invalidAgent("An agent needs a name")
        }
        try store.save(agent)
    }

    // MARK: - Sessions

    public func createSession(agentId: String, title: String?) throws -> AgentSessionInfo {
        guard try agent(agentId) != nil else { throw AgentHostError.agentNotFound(agentId) }
        return try store.createSession(agentId: agentId, title: title)
    }

    public func sessions(agentId: String?) throws -> [AgentSessionInfo] {
        try store.sessions(agentId: agentId)
    }

    public func session(_ id: UUID) throws -> AgentSessionDetail? {
        guard let info = try store.session(id) else { return nil }
        return AgentSessionDetail(info: info, messages: try store.messages(id))
    }

    /// Deletes the session and its messages, stopping a running turn and
    /// ending every stream on it. The stopped turn emits and stores nothing more.
    public func deleteSession(_ id: UUID) throws {
        turns.removeValue(forKey: id)?.task.cancel()
        turnStreams.removeValue(forKey: id)?.finish()
        try store.deleteSession(id)
        for continuation in (tails.removeValue(forKey: id) ?? [:]).values {
            continuation.finish()
        }
        nextSeq[id] = nil
    }

    // MARK: - Turns

    /// Stores `text` as the user's message and runs one turn. The stream ends
    /// after its `turn_finished` or `turn_failed`; ending it early does not stop
    /// the turn (`interrupt` does).
    public func send(_ text: String, to session: UUID) throws -> AsyncStream<AgentEnvelope> {
        try send(text, to: session, trigger: nil)
    }

    /// `send`, for a turn something other than a person started: `trigger`
    /// (the arrival's kind, `notice`) picks the agent's `arrivalModel` and is
    /// stamped on the turn's activity entries.
    func send(_ text: String, to session: UUID, trigger: String?) throws -> AsyncStream<AgentEnvelope> {
        // Providers refuse an empty text block, and a stored one would fail every later turn.
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw AgentHostError.emptyMessage }
        guard let info = try store.session(session) else { throw AgentHostError.sessionNotFound(session) }
        // Through `agent(_:)`, so a session of an agent stored as `external`
        // (before the id was reserved) never runs under permissions nobody can reach.
        guard let agent = try agent(info.agentId) else { throw AgentHostError.agentNotFound(info.agentId) }
        guard agent.enabled else { throw AgentHostError.agentDisabled(agent.id) }
        guard turns[session] == nil else { throw AgentHostError.turnInProgress(session) }

        try store.append(AIChatMessage(role: .user, content: text), to: session)
        let (stream, continuation) = AsyncStream<AgentEnvelope>.makeStream()
        turnStreams[session] = continuation
        let token = UUID()
        turns[session] = (token, Task {
            await self.runTurn(session: session, agent: agent, trigger: trigger, token: token)
        })
        return stream
    }

    /// Every event on the session from now on, across turns, until the
    /// session is deleted or the caller stops listening.
    public func events(_ session: UUID) -> AsyncStream<AgentEnvelope> {
        let (stream, continuation) = AsyncStream<AgentEnvelope>.makeStream()
        let key = UUID()
        tails[session, default: [:]][key] = continuation
        continuation.onTermination = { _ in
            Task { await self.removeTail(session: session, key: key) }
        }
        return stream
    }

    /// Stops the session's running turn, which then ends with
    /// `turn_finished` and stop reason `interrupted`. Nothing running is not an error.
    public func interrupt(_ session: UUID) {
        turns[session]?.task.cancel()
    }

    /// Whether a turn still owns the session: false once the turn ended or
    /// the session was deleted.
    func hasTurn(_ session: UUID) -> Bool {
        turns[session] != nil
    }

    // MARK: - Tools

    /// Runs one tool outside any turn, for a client of the host's handlers or
    /// its MCP bridge, after the gate lets it through against `permissionSet`
    /// (the `external` set unless a caller names another). A mutating tool run
    /// that changed something is recorded in the activity log as `external`
    /// and, in a session (`context.sessionId`), reports that activity there.
    public func runTool(
        _ name: String, argumentsJSON: String, context: ToolCallContext,
        permissionSet: String = AgentHost.externalPermissionSet
    ) async throws -> ToolOutcome {
        guard let tool = tools.first(where: { $0.name == name }) else { throw AgentToolError.unknownTool(name) }
        let approval = try await gate(tool, argumentsJSON: argumentsJSON, context: context, actor: .external,
                                      overrides: try permissionOverrides(in: permissionSet))
        let outcome = try await tool.run(argumentsJSON: argumentsJSON, context: context)
        // As in a turn: only a change is reported, so every activity event
        // names an entry the log holds.
        if tool.isMutating, outcome.changed {
            var entry = Self.activity(
                tool: name, argumentsJSON: argumentsJSON, outcome: outcome, context: context, actor: .external)
            entry.approval = approval
            if let sessionId = context.sessionId { emit(.activity(entry), session: sessionId) }
            record(entry)
        }
        return outcome
    }

    // MARK: - The loop

    private func runTurn(session: UUID, agent: AgentDefinition, trigger: String?, token: UUID) async {
        let final: AgentEvent
        do {
            final = try await loop(session: session, agent: agent, trigger: trigger)
        } catch is CancellationError {
            final = .turnFinished(stopReason: Self.interruptedStopReason)
        } catch {
            final = Task.isCancelled
                ? .turnFinished(stopReason: Self.interruptedStopReason)
                : .turnFailed(message: error.localizedDescription)
        }
        // A turn whose session was deleted meanwhile no longer owns it.
        guard turns[session]?.token == token else { return }
        emit(final, session: session)
        turnStreams.removeValue(forKey: session)?.finish()
        turns[session] = nil
    }

    static let interruptedStopReason = "interrupted"

    /// Runs model round trips until the model answers without asking for a
    /// tool; returns the turn's last event. A triggered turn of an agent with
    /// an `arrivalModel` runs on it, with no fallback.
    private func loop(session: UUID, agent: AgentDefinition, trigger: String?) async throws -> AgentEvent {
        let resolved: ResolvedModel
        if trigger != nil, let arrival = agent.arrivalModel {
            guard let found = try registry.resolve(arrival) else {
                return .turnFailed(message: "The arrival model (\(Self.describe(arrival))) is not available: "
                    + "enable an entry for it in the model registry, or clear the agent's arrival model")
            }
            resolved = found
        } else {
            guard let found = try resolveModel(agent.model) else {
                return .turnFailed(message: "No model is available: add and enable one in the model registry")
            }
            resolved = found
        }
        let thinking = Self.thinkingBudget(
            agent: agent.thinkingBudgetTokens, entry: resolved.entry.thinkingBudgetTokens)
        let config = resolved.entry.configuration
        let (loaded, descriptor) = try await runtime.load(config.pluginIdentifier, registry.searchPaths)
        let request = resolved.request(descriptor: descriptor)
        let outputLimit = descriptor.template(id: config.templateId).flatMap {
            registry.catalog.resolve(model: request.model, template: $0).maxOutput
        }
        let specs = tools.map {
            AIToolSpec(name: $0.name, description: $0.description, parametersJSONSchema: Data($0.inputSchemaJSON.utf8))
        }
        let toolContext = ToolCallContext(caller: Self.agentCaller, agentId: agent.id, sessionId: session)
        var plugin: (any AIPlugin)?

        for _ in 0..<maxToolRounds {
            try Task.checkCancellation()
            let history = Self.answeringUnansweredCalls(try store.messages(session).compactMap(\.chatMessage))
            let context = AIChatContext(
                messages: history,
                model: request.model,
                systemPrompt: agent.prompt.isEmpty ? nil : agent.prompt,
                maxTokens: Self.maxTokens(thinking: thinking, outputLimit: outputLimit),
                tools: specs,
                thinkingBudgetTokens: thinking,
                config: request.config)
            let chosen = try plugin ?? Self.choosePlugin(
                loaded, descriptor: descriptor, model: request.model, templateId: config.templateId, context: context)
            plugin = chosen
            let spec = try chosen.buildRequest(context)

            var text = ""
            var uses: [(id: String, name: String, arguments: Data)] = []
            var usage: AIUsage?
            var stopReason: String?
            for try await event in runtime.run(spec, chosen) {
                try Task.checkCancellation()
                switch event {
                case .textDelta(let chunk):
                    text += chunk
                    emit(.textDelta(chunk), session: session)
                case .thinkingDelta(let chunk):
                    emit(.thinkingDelta(chunk), session: session)
                case let .toolUse(id, name, arguments):
                    uses.append((id, name, arguments))
                case .usage(let latest):
                    usage = latest
                case .end(let reason):
                    stopReason = reason
                }
            }
            try Task.checkCancellation()
            if !text.isEmpty {
                try store.append(AIChatMessage(role: .assistant, content: text), to: session)
            }
            if let usage { emit(.usage(usage), session: session) }
            if uses.isEmpty { return .turnFinished(stopReason: stopReason) }

            for use in uses {
                try await call(use, context: toolContext, agent: agent, trigger: trigger)
            }
        }
        return .turnFailed(message: "The agent used tools for \(maxToolRounds) rounds without answering")
    }

    /// Runs one tool the model asked for, once the gate lets it through,
    /// storing the call and its result; a tool that throws, does not exist or
    /// is refused goes back to the model as an error result.
    private func call(
        _ use: (id: String, name: String, arguments: Data), context: ToolCallContext, agent: AgentDefinition,
        trigger: String?
    ) async throws {
        guard let session = context.sessionId else { return }
        try Task.checkCancellation()
        let argumentsJSON = String(bytes: use.arguments, encoding: .utf8) ?? ""
        try store.append(
            AIChatMessage(role: .toolUse, content: "", toolUseId: use.id, toolName: use.name,
                          toolArgumentsJSON: use.arguments),
            to: session)
        emit(.toolStarted(callId: use.id, tool: use.name, argumentsJSON: argumentsJSON), session: session)

        let content: String
        let isError: Bool
        do {
            guard let tool = tools.first(where: { $0.name == use.name }) else {
                throw AgentToolError.unknownTool(use.name)
            }
            // Read on every call, so a change made mid-session applies to the next one.
            let overrides = try store.agent(agent.id)?.toolPermissions ?? agent.toolPermissions
            let approval = try await gate(
                tool, argumentsJSON: argumentsJSON, context: context, actor: .agent, overrides: overrides,
                trigger: trigger, callId: use.id)
            let outcome = try await tool.run(argumentsJSON: argumentsJSON, context: context)
            // Interrupted (or deleted) while the tool ran: leave the tool_use unanswered.
            try Task.checkCancellation()
            content = outcome.resultJSON
            isError = false
            emit(.toolFinished(callId: use.id, tool: use.name, summary: outcome.summary, error: nil), session: session)
            if tool.isMutating, outcome.changed {
                var entry = Self.activity(
                    tool: use.name, argumentsJSON: argumentsJSON, outcome: outcome, context: context, actor: .agent)
                entry.approval = approval
                entry.trigger = trigger
                entry.callId = use.id
                emit(.activity(entry), session: session)
                record(entry)
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // A tool that answers cancellation with an error of its own
            // (URLError.cancelled, a terminated process) is cancelled all the same.
            if Task.isCancelled { throw CancellationError() }
            let message = error.localizedDescription
            content = Self.errorJSON(message)
            isError = true
            emit(.toolFinished(callId: use.id, tool: use.name, summary: "\(use.name) failed", error: message),
                 session: session)
        }
        try store.append(
            AIChatMessage(role: .toolResult, content: content, toolUseId: use.id, toolIsError: isError),
            to: session)
    }

    /// The history with an error result after every tool call that has none —
    /// the call a turn was running when it was interrupted. Providers reject a
    /// tool call left unanswered, so without this one Stop would break the
    /// session for good. The store keeps what really happened; only the request
    /// carries the stand-in.
    static func answeringUnansweredCalls(_ history: [AIChatMessage]) -> [AIChatMessage] {
        let answered = Set(history.compactMap { $0.role == .toolResult ? $0.toolUseId : nil })
        var out: [AIChatMessage] = []
        out.reserveCapacity(history.count)
        for message in history {
            out.append(message)
            guard message.role == .toolUse, let id = message.toolUseId, !answered.contains(id) else { continue }
            out.append(AIChatMessage(role: .toolResult, content: errorJSON(interruptedToolMessage),
                                     toolUseId: id, toolIsError: true))
        }
        return out
    }

    static let interruptedToolMessage = "The tool call was interrupted before it finished."

    // MARK: - Model

    /// The agent's model. A role no enabled entry holds falls back to the
    /// first enabled entry, so an agent works as soon as any model is set up.
    private func resolveModel(_ selector: ModelSelector) throws -> ResolvedModel? {
        if let resolved = try registry.resolve(selector) { return resolved }
        guard case .role = selector, let first = try registry.list().first(where: \.enabled) else { return nil }
        return try registry.resolve(.config(id: first.id, model: nil))
    }

    /// The plugin the turn runs through: the loaded one when its template says
    /// the model takes tools natively and it speaks HTTP, else the loaded one
    /// wrapped so tools are described in the prompt. A subprocess provider
    /// (`claude -p`) never receives native tool definitions.
    static func choosePlugin(
        _ plugin: any AIPlugin, descriptor: AIPluginDescriptor, model: String, templateId: String,
        context: AIChatContext
    ) throws -> any AIPlugin {
        guard !context.tools.isEmpty else { return plugin }
        if descriptor.declaresNativeTools(model: model, templateId: templateId),
           case .http = try plugin.buildRequest(context).transport {
            return plugin
        }
        return PromptedToolCallingPlugin(wrapping: plugin)
    }

    // MARK: - Events

    func emit(_ event: AgentEvent, session: UUID) {
        let seq = nextSeq[session, default: 0]
        nextSeq[session] = seq + 1
        let envelope = AgentEnvelope(sessionId: session, seq: seq, event: event)
        turnStreams[session]?.yield(envelope)
        for continuation in (tails[session] ?? [:]).values {
            continuation.yield(envelope)
        }
    }

    private func removeTail(session: UUID, key: UUID) {
        tails[session]?[key] = nil
        if tails[session]?.isEmpty == true { tails[session] = nil }
    }

    static let logger = Logger(subsystem: "com.mikefullerton.agenticdeveloperhubsdk.agents", category: "AgentHost")

    static func errorJSON(_ message: String) -> String {
        let data = try? JSONSerialization.data(withJSONObject: ["error": message], options: [.sortedKeys])
        return data.map { String(bytes: $0, encoding: .utf8) ?? "" } ?? #"{"error":"tool failed"}"#
    }
}
