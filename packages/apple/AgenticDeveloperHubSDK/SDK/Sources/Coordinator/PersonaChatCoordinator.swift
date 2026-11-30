import Foundation
import OSLog

/// Implements the `persona-chat-coordinator` ingredient.
/// See `docs/specs/ingredients/persona-chat-coordinator.md` — the requirement
/// ids in the comments below (`ci-*`) refer to that spec, and the conformance
/// vectors (`pcc-*`) are the tests. The TypeScript coordinator
/// (`packages/web/packages/chat/src/backends/PersonaChatBackend.ts`) is derived
/// from the same spec; the two are meant to read alike, and a change to the
/// behaviour of one belongs in the spec and then in both.
///
/// adh orchestrates the turn: it resolves the persona from its slug, assembles
/// the prompt, reads and writes history, calls the provider, and streams the
/// reply back. This actor holds no history, no prompt, and no credentials.

/// Turn phase, for the status line. Not a transcript event
/// (ci-status-out-of-band).
public enum TurnStatus: String, Sendable {
    case thinking
    case responding
    case retrying
}

/// A response in the shape the coordinator needs: a status code, and a body it
/// can read incrementally.
///
/// Chunks rather than lines, deliberately. `URLSession.AsyncBytes.lines`
/// collapses the blank line that SSE uses to separate blocks, so a coordinator
/// built on it silently loses every block boundary.
public struct AuthorizedResponse: Sendable {
    public let statusCode: Int
    public let body: AsyncThrowingStream<Data, any Error>

    public init(statusCode: Int, body: AsyncThrowingStream<Data, any Error>) {
        self.statusCode = statusCode
        self.body = body
    }
}

/// Credential-attaching transport, INJECTED by the host. Importing an auth
/// module here would close an `auth -> chat -> auth` cycle in every consumer
/// that builds auth on top of chat.
public typealias Authorize = @Sendable (URLRequest) async throws -> AuthorizedResponse

public enum PersonaChatError: Error, CustomStringConvertible {
    case destroyed
    case attachmentsUnsupported
    case widgetsUnsupported
    case conversationFailed(status: Int)

    public var description: String {
        switch self {
        case .destroyed:
            return "PersonaChatCoordinator has been destroyed."
        case .attachmentsUnsupported:
            return "PersonaChatCoordinator does not support attachments."
        case .widgetsUnsupported:
            return "PersonaChatCoordinator does not support widgets."
        case let .conversationFailed(status):
            return "Couldn't start the conversation (\(status))."
        }
    }
}

public struct PersonaChatCoordinatorOptions: Sendable {
    /// Persona to converse with. adh resolves everything else from this.
    public var personaSlug: String
    /// Root of the adh chat API, e.g. `https://adh.example.com/api`.
    public var baseURL: URL
    public var authorize: Authorize
    /// Overrides the persona's configured model when set.
    public var model: String?
    /// Identifies the persona in emitted events. Defaults to `personaSlug`.
    public var participantID: String?
    /// Receives turn-phase transitions. Cleared with `nil` when a turn ends.
    public var onStatus: (@Sendable (TurnStatus?) -> Void)?
    /// Identifies this device to adh (1...64 characters). Sending it is what
    /// makes adh offer device tools to the persona.
    public var deviceID: String?
    /// Runs the tools adh asks this device to run. With none set, every
    /// request is answered with a `no_handler` failure.
    public var deviceTools: DeviceToolHandler?
    /// Runs the role tasks adh delegates to this device. With none set, every
    /// request is answered with a `no_handler` failure.
    public var deviceDelegate: DeviceDelegateHandler?

    public init(
        personaSlug: String,
        baseURL: URL,
        authorize: @escaping Authorize,
        model: String? = nil,
        participantID: String? = nil,
        onStatus: (@Sendable (TurnStatus?) -> Void)? = nil,
        deviceID: String? = nil,
        deviceTools: DeviceToolHandler? = nil,
        deviceDelegate: DeviceDelegateHandler? = nil
    ) {
        self.personaSlug = personaSlug
        self.baseURL = baseURL
        self.authorize = authorize
        self.model = model
        self.participantID = participantID
        self.onStatus = onStatus
        self.deviceID = deviceID
        self.deviceTools = deviceTools
        self.deviceDelegate = deviceDelegate
    }

    /// Builds the transport from a credential source: every request carries
    /// `Authorization: Bearer <token>` when the source has one.
    public init(
        personaSlug: String,
        baseURL: URL,
        credentials: any PersonaChatCredentials,
        session: URLSession = .shared,
        model: String? = nil,
        participantID: String? = nil,
        onStatus: (@Sendable (TurnStatus?) -> Void)? = nil,
        deviceID: String? = nil,
        deviceTools: DeviceToolHandler? = nil,
        deviceDelegate: DeviceDelegateHandler? = nil
    ) {
        self.init(
            personaSlug: personaSlug,
            baseURL: baseURL,
            authorize: PersonaChatCoordinator.urlSessionAuthorize(
                session: session,
                bearerToken: { await credentials.bearerToken() }
            ),
            model: model,
            participantID: participantID,
            onStatus: onStatus,
            deviceID: deviceID,
            deviceTools: deviceTools,
            deviceDelegate: deviceDelegate
        )
    }
}

public actor PersonaChatCoordinator: Backend {
    public nonisolated let inboundEvents: AsyncStream<InboundEvent>

    private nonisolated let events: AsyncStream<InboundEvent>.Continuation
    private nonisolated let participantID: String
    private nonisolated let conversationsURL: URL
    /// Cancellation lives outside the actor on purpose; see `destroy`.
    private nonisolated let control = TurnControl()
    /// How many device tools and delegations are still running; for tests.
    nonisolated var runningDeviceCalls: Int { control.runningTools }

    private let options: PersonaChatCoordinatorOptions
    private var conversationID: String?
    /// Open invocations, oldest first, keyed by command name (ci-invocation-ids).
    private var openInvocations: [String: [String]] = [:]

    public init(options: PersonaChatCoordinatorOptions) {
        self.options = options
        self.participantID = options.participantID ?? options.personaSlug
        self.conversationsURL = options.baseURL
            .appendingPathComponent("v1")
            .appendingPathComponent("chats")
        let (stream, continuation) = AsyncStream<InboundEvent>.makeStream(
            of: InboundEvent.self,
            bufferingPolicy: .unbounded
        )
        self.inboundEvents = stream
        self.events = continuation
    }

    /// Submit a message and start its turn. Returns immediately with the
    /// `localID`; the reply arrives on `inboundEvents`.
    ///
    /// No history is sent (ci-no-history) — adh owns it. That is why the
    /// `Backend` contract has no history parameter to begin with.
    public func send(text: String, attachments: [any Attachment]) async throws -> String {
        // Reuse after destroy fails fast rather than silently reconnecting
        // onto a conversation the caller believes is gone.
        guard !control.destroyed else { throw PersonaChatError.destroyed }
        guard attachments.isEmpty else {
            // adh's chat endpoint carries a message and nothing else. Dropping
            // attachments silently would send a message the user believes had
            // a file on it.
            throw PersonaChatError.attachmentsUnsupported
        }

        let localID = UUID().uuidString
        // Detached from the caller: the turn outlives the `send` that started
        // it, so tying it to the caller's task would cancel the reply the
        // moment the sender's work finished.
        // `weak`: the control block holds this task and the actor holds the
        // control block, so a strong capture would keep the coordinator alive
        // for as long as a turn it is no longer wanted for.
        let turn = Task { [weak self] in
            guard let self else { return }
            await self.runTurn(text: text, localID: localID)
        }
        guard control.adopt(turn) else {
            turn.cancel()
            throw PersonaChatError.destroyed
        }
        return localID
    }

    /// adh has no typing channel for the local participant; nothing to report.
    public func setLocalTyping(_ isTyping: Bool) async throws {}

    public func submitWidgetResponse(_ response: any WidgetResponse) async throws {
        throw PersonaChatError.widgetsUnsupported
    }

    /// Cancel any in-flight turn and close the event stream. Authoritative:
    /// the cancellation handle is ours, never the caller's
    /// (ci-destroy-authoritative).
    ///
    /// `nonisolated` so teardown is immediate and ordered. Hopping onto the
    /// actor first would let a queued `send` start a turn after the caller
    /// believed the coordinator was gone.
    public nonisolated func destroy() {
        // The turn and every device tool still running: a tool outliving the
        // coordinator could still prompt the user, read the device, and post
        // the result with the user's credentials to a conversation the host
        // believes is gone.
        for task in control.destroy() { task.cancel() }
        // Emitted here rather than left to the turn's own cleanup: cancellation
        // is asynchronous, and the stream below closes now. A consumer still
        // rendering would otherwise keep a half-typed draft on screen forever.
        events.yield(.draftCleared(participantID: participantID))
        events.finish()
    }

    /// Create the backing conversation once, then reuse it
    /// (ci-lazy-conversation, ci-conversation-reuse).
    private func ensureConversation() async throws -> String {
        if let conversationID { return conversationID }

        var request = URLRequest(url: conversationsURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        // adh resolves model as persona.model || conversation.model, so
        // passing the persona's model keeps an unset persona.model working
        // (ci-conversation-pinning).
        request.httpBody = try JSONEncoder().encode(
            CreateConversationBody(personaSlug: options.personaSlug, model: options.model)
        )

        let response = try await options.authorize(request)
        guard (200..<300).contains(response.statusCode) else {
            throw PersonaChatError.conversationFailed(status: response.statusCode)
        }
        var body = Data()
        for try await chunk in response.body { body.append(chunk) }
        let created = try JSONDecoder().decode(CreatedConversation.self, from: body)
        conversationID = created.id
        return created.id
    }

    /// Drive one turn end to end. Every exit path clears the status line and
    /// the draft, so an aborted or failed turn never leaves the UI pinned
    /// mid-reply.
    private func runTurn(text: String, localID: String) async {
        let status = options.onStatus
        var committed = false
        defer {
            // A stream that ended without `done` left a draft behind. Truncated
            // replies must not commit as though complete (ci-no-commit-on-abort).
            if !committed { emit(.draftCleared(participantID: participantID)) }
            openInvocations.removeAll()
            report(nil, via: status)
        }

        report(.thinking, via: status)

        let id: String
        do {
            id = try await ensureConversation()
        } catch {
            // Nothing reached adh, so this is the message's failure, not the
            // transport's (ci-transport-vs-message).
            emit(.messageFailed(
                localID: localID,
                reason: describe(error, fallback: "Couldn't start the conversation.")
            ))
            return
        }

        var request = URLRequest(
            url: conversationsURL.appendingPathComponent(id).appendingPathComponent("messages")
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.httpBody = try? JSONEncoder().encode(SendMessageBody(message: text, deviceID: options.deviceID))

        let response: AuthorizedResponse
        do {
            response = try await options.authorize(request)
        } catch {
            emit(.messageFailed(
                localID: localID,
                reason: describe(error, fallback: "The chat request failed.")
            ))
            return
        }

        committed = await consumeStream(response.body, chatID: id, localID: localID, status: status)
    }

    /// Read SSE blocks and translate them. Returns whether the turn committed
    /// a message, so the caller knows whether a draft is still outstanding.
    private func consumeStream(
        _ body: AsyncThrowingStream<Data, any Error>,
        chatID: String,
        localID: String,
        status: (@Sendable (TurnStatus?) -> Void)?
    ) async -> Bool {
        var parser = SSEParser()
        // adh streams fragments; `draftUpdated.text` is the accumulation
        // (ci-accumulate), so we hold the running text here.
        var accumulated = ""
        var responded = false

        do {
            for try await chunk in body {
                for block in parser.consume(chunk) {
                    switch block.event {
                    // Connection heartbeat, not a transcript event (ci-drop-open).
                    case "open":
                        break

                    // Out-of-band progress. A retry is not something that
                    // happened in the conversation (ci-status-out-of-band).
                    case "status":
                        if decode(StatusPayload.self, block.data)?.phase == "retrying" {
                            report(.retrying, via: status)
                        }

                    case "token":
                        let fragment = decode(TokenPayload.self, block.data)?.text ?? ""
                        if !responded {
                            responded = true
                            report(.responding, via: status)
                        }
                        accumulated += fragment
                        emit(.draftUpdated(
                            participantID: participantID,
                            text: accumulated,
                            attachments: []
                        ))

                    case "tool_call_started":
                        guard let started = decode(ToolStartedPayload.self, block.data) else { break }
                        emit(.commandInvoked(
                            participantID: participantID,
                            invocation: openInvocation(
                                commandName: started.name,
                                argumentsJSON: started.arguments ?? ""
                            )
                        ))

                    case "tool_call_completed":
                        guard let completed = decode(ToolCompletedPayload.self, block.data) else { break }
                        // A completion for a call we never saw start is dropped
                        // rather than invented.
                        guard let invocationID = closeInvocation(commandName: completed.name) else { break }
                        let result = completed.result ?? ""
                        emit(.commandCompleted(
                            participantID: participantID,
                            result: CoordinatorCommandResult(
                                invocationID: invocationID,
                                ok: completed.ok,
                                resultJSON: completed.ok ? result : nil,
                                errorMessage: completed.ok ? nil : result,
                                completedAt: Date()
                            )
                        ))

                    // The persona wants a tool run on this device. adh holds the
                    // turn open for the result, so it runs beside the stream
                    // rather than inside the read loop. A malformed payload is
                    // ignored: there is no call id to answer.
                    case "device_tool_call":
                        guard let call = decode(DeviceToolCall.self, block.data) else { break }
                        dispatchDeviceToolCall(call, chatID: chatID)

                    // The coordinator delegated to a role whose model runs on
                    // this device. Handled like a device tool call: off the
                    // read loop, answered through the same route. A block
                    // with no call id or provider kind cannot be answered, so
                    // it is ignored, and logged so the unanswered call is
                    // diagnosable.
                    case "device_delegate":
                        do {
                            let call = try JSONDecoder().decode(DeviceDelegateCall.self, from: Data(block.data.utf8))
                            dispatchDeviceDelegate(call, chatID: chatID)
                        } catch {
                            Self.logger.error("Ignored a device_delegate block that did not decode: \(String(describing: error), privacy: .public)")
                        }

                    case "done":
                        // Commit exactly once, then clear the draft
                        // (ci-commit-once). An empty reply still commits, so
                        // the transcript records that the turn happened.
                        emit(.messageReceived(CoordinatorMessage(
                            id: nil,
                            localID: UUID().uuidString,
                            senderID: participantID,
                            text: accumulated,
                            timestamp: Date(),
                            attachments: [],
                            deliveryStatus: .delivered
                        )))
                        emit(.draftCleared(participantID: participantID))
                        return true

                    case "error":
                        // adh answers 200 and reports failure in-band, so status
                        // codes prove nothing (ci-in-band-errors).
                        emit(.messageFailed(
                            localID: localID,
                            reason: decode(ErrorPayload.self, block.data)?.message ?? "Chat failed."
                        ))
                        return false

                    // Unknown events are ignored so adh can add some without
                    // breaking older clients (ci-unknown-events).
                    default:
                        break
                    }
                }
            }
        } catch {
            // A cancellation lands here too; the turn simply ends without
            // committing.
            if !control.destroyed {
                emit(.transportError(message: describe(error, fallback: "The chat stream failed.")))
            }
        }
        return false
    }

    /// Run a device tool off the stream loop and post its result. A failed
    /// post is logged and dropped: adh settles an unanswered call itself, and
    /// the turn's own events still decide how the turn ends. A refusal (any
    /// non-2xx status) is logged with its status and body so a rejected
    /// result is diagnosable rather than silent.
    ///
    /// The task belongs to `control`, so `destroy()` cancels it like the turn
    /// (ci-destroy-authoritative), and a tool that finishes after `destroy()`
    /// posts nothing.
    private nonisolated func dispatchDeviceToolCall(_ call: DeviceToolCall, chatID: String) {
        let handler = options.deviceTools
        let authorize = options.authorize
        let url = conversationsURL.appendingPathComponent(chatID).appendingPathComponent("tool_results")
        let control = self.control
        control.runTool {
            let result: DeviceToolResult
            if let handler {
                result = await handler(call)
            } else {
                result = .failure(
                    error: "This device has no handler for tool \"\(call.name)\".",
                    code: "no_handler"
                )
            }
            guard !Task.isCancelled, !control.destroyed,
                  let body = DeviceToolResultBody.encode(callID: call.callID, result: result)
            else { return }
            await Self.postToolResult(body, callID: call.callID, kind: "device tool call", url: url, authorize: authorize)
        }
    }

    /// Run a delegated role task off the stream loop and post its answer,
    /// with the usage it reports, to the same `tool_results` route. Failures
    /// and refusals are handled as for a device tool.
    private nonisolated func dispatchDeviceDelegate(_ call: DeviceDelegateCall, chatID: String) {
        let handler = options.deviceDelegate
        let authorize = options.authorize
        let url = conversationsURL.appendingPathComponent(chatID).appendingPathComponent("tool_results")
        let control = self.control
        control.runTool {
            let answer: DeviceDelegateAnswer
            if let handler {
                answer = await handler(call)
            } else {
                answer = .failure(
                    error: "This device has no handler for delegated role \"\(call.role)\".",
                    code: "no_handler"
                )
            }
            if Task.isCancelled || control.destroyed {
                Self.postCancelledUsage(answer.usage, callID: call.callID, url: url, authorize: authorize)
                return
            }
            guard let body = DeviceToolResultBody.encode(
                callID: call.callID,
                result: answer.result,
                usage: answer.usage
            ) else { return }
            await Self.postToolResult(body, callID: call.callID, kind: "device delegation", url: url, authorize: authorize)
        }
    }

    /// Usage outlives `destroy()`: the tokens were spent whether or not the
    /// host still wants the answer, so a delegation that finishes after
    /// `destroy()` (or whose task was cancelled) posts a `cancelled` failure
    /// carrying its usage, and drops its answer. With no usage nothing is
    /// posted. The post runs detached, so the cancellation does not abort it
    /// and teardown never waits on it; it is best effort, logged like any
    /// other post.
    private static func postCancelledUsage(
        _ usage: [DeviceUsageEntry],
        callID: String,
        url: URL,
        authorize: @escaping Authorize
    ) {
        guard !usage.isEmpty,
              let body = DeviceToolResultBody.encode(
                  callID: callID,
                  result: .failure(error: "The delegation was cancelled.", code: "cancelled"),
                  usage: usage
              )
        else { return }
        Task.detached {
            await postToolResult(body, callID: callID, kind: "cancelled device delegation", url: url, authorize: authorize)
        }
    }

    /// POST one encoded `tool_results` body, logging a refusal or a failure.
    private static func postToolResult(
        _ body: Data,
        callID: String,
        kind: String,
        url: URL,
        authorize: Authorize
    ) async {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = body
        let logger = Self.logger
        do {
            let response = try await authorize(request)
            var reply = Data()
            for try await chunk in response.body {
                if reply.count < DeviceToolResultBody.maxLoggedReplyBytes { reply.append(chunk) }
            }
            if let detail = DeviceToolResultBody.rejectionDetail(status: response.statusCode, body: reply) {
                logger.error("adh refused the result for \(kind, privacy: .public) \(callID, privacy: .public) with status \(response.statusCode, privacy: .public): \(detail, privacy: .private)")
            }
        } catch {
            logger.error("Posting the result for \(kind, privacy: .public) \(callID, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Assign a fresh id per invocation (ci-invocation-ids). adh's
    /// `tool_call_completed` carries a name and no id, so correlation is by
    /// name and arrival order — oldest open call of that name wins.
    private func openInvocation(commandName: String, argumentsJSON: String) -> CommandInvocation {
        let id = UUID().uuidString
        openInvocations[commandName, default: []].append(id)
        return CoordinatorCommandInvocation(
            id: id,
            commandName: commandName,
            invokerID: participantID,
            // CommandInvoker is user | other; the persona is not the local user.
            invokerKind: .other,
            argumentsJSON: argumentsJSON,
            requestedAt: Date()
        )
    }

    private func closeInvocation(commandName: String) -> String? {
        guard var open = openInvocations[commandName], !open.isEmpty else { return nil }
        let id = open.removeFirst()
        if open.isEmpty { openInvocations.removeValue(forKey: commandName) }
        else { openInvocations[commandName] = open }
        return id
    }

    private nonisolated func emit(_ event: InboundEvent) {
        events.yield(event)
    }

    /// Reports a turn-phase transition through both channels: the existing
    /// `onStatus` callback (kept for its existing callers) and the
    /// out-of-band `statusChanged` event (ci-status-out-of-band).
    private nonisolated func report(_ status: TurnStatus?, via callback: (@Sendable (TurnStatus?) -> Void)?) {
        callback?(status)
        emit(.statusChanged(
            participantID: participantID,
            status: status.map { ChatStatus(kind: ChatStatusKind($0)) }
        ))
    }

    private nonisolated func decode<T: Decodable>(_ type: T.Type, _ data: String) -> T? {
        guard let raw = data.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(type, from: raw)
    }

    private nonisolated func describe(_ error: any Error, fallback: String) -> String {
        if error is CancellationError { return fallback }
        // `any Error` bridges to `NSError` on Apple platforms, and `NSError`
        // itself conforms to `CustomStringConvertible` — so `error as?
        // CustomStringConvertible` always succeeds, for every error, not just
        // ours. That silently skipped the `NSError.localizedDescription`
        // fallback below for every non-`PersonaChatError`, surfacing whatever
        // raw Swift dump `String(describing:)` produces (a verbose
        // `DecodingError` case, say) instead of the friendlier message this
        // function exists to prefer. Naming the concrete type we actually
        // authored a description for fixes both the warning and the bug.
        if let personaError = error as? PersonaChatError {
            return personaError.description
        }
        let text = (error as NSError).localizedDescription
        return text.isEmpty ? fallback : text
    }
}

public extension PersonaChatCoordinator {
    /// `URLSession`-backed transport with no credentials attached. A host that
    /// needs auth wraps this rather than the coordinator reaching for a
    /// credential store it should not know about.
    static func urlSessionAuthorize(session: URLSession = .shared) -> Authorize {
        urlSessionAuthorize(session: session, bearerToken: nil)
    }

    /// As above, attaching `Authorization: Bearer <token>` whenever
    /// `bearerToken` yields one.
    static func urlSessionAuthorize(
        session: URLSession = .shared,
        bearerToken: (@Sendable () async -> String?)?
    ) -> Authorize {
        { original in
            var request = original
            if let token = await bearerToken?() {
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }
            let (bytes, response) = try await session.bytes(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let body = AsyncThrowingStream<Data, any Error> { continuation in
                let pump = Task {
                    var line = Data()
                    do {
                        for try await byte in bytes {
                            line.append(byte)
                            // Chunked by line, keeping the newline: SSE's block
                            // separator is a blank line, and it has to survive.
                            if byte == 0x0A {
                                continuation.yield(line)
                                line.removeAll(keepingCapacity: true)
                            }
                        }
                        if !line.isEmpty { continuation.yield(line) }
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
                continuation.onTermination = { _ in pump.cancel() }
            }
            return AuthorizedResponse(statusCode: status, body: body)
        }
    }
}

/// The in-flight turn, the running device tools and the destroyed flag,
/// reachable without the actor.
///
/// `destroy` has to be able to cancel a turn NOW, from any context, including
/// one holding no async capability at all — a `deinit`, a SwiftUI
/// `onDisappear`. Actor isolation would make it a request to cancel rather
/// than a cancellation.
private final class TurnControl: @unchecked Sendable {
    private let lock = NSLock()
    private var task: Task<Void, Never>?
    private var tools: [UUID: Task<Void, Never>] = [:]
    private var isDestroyed = false

    var destroyed: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isDestroyed
    }

    /// Take ownership of a turn. Returns `false` if the coordinator was
    /// destroyed first, in which case the turn must not run.
    func adopt(_ task: Task<Void, Never>) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if isDestroyed { return false }
        self.task = task
        return true
    }

    /// Start a device tool as a task this control owns, unless the coordinator
    /// is already destroyed. The task is created under the lock, so it can
    /// never finish and release itself before it was recorded.
    func runTool(_ body: @escaping @Sendable () async -> Void) {
        lock.lock()
        defer { lock.unlock() }
        guard !isDestroyed else { return }
        let id = UUID()
        tools[id] = Task { [weak self] in
            await body()
            self?.releaseTool(id)
        }
    }

    private func releaseTool(_ id: UUID) {
        lock.lock()
        defer { lock.unlock() }
        tools.removeValue(forKey: id)
    }

    /// Marks the coordinator destroyed and hands back everything still
    /// running, the turn and each device tool, for the caller to cancel.
    func destroy() -> [Task<Void, Never>] {
        lock.lock()
        defer { lock.unlock() }
        isDestroyed = true
        let inFlight = (task.map { [$0] } ?? []) + Array(tools.values)
        task = nil
        tools.removeAll()
        return inFlight
    }

    /// How many device tools are still running; for tests.
    var runningTools: Int {
        lock.lock()
        defer { lock.unlock() }
        return tools.count
    }
}

private struct CoordinatorMessage: Message {
    let id: String?
    let localID: String
    let senderID: String
    let text: String
    let timestamp: Date?
    let attachments: [any Attachment]
    let deliveryStatus: MessageDeliveryStatus
}

private struct CoordinatorCommandInvocation: CommandInvocation {
    let id: String
    let commandName: String
    let invokerID: String
    let invokerKind: CommandInvoker
    let argumentsJSON: String
    let requestedAt: Date
}

private struct CoordinatorCommandResult: CommandResult {
    let invocationID: String
    let ok: Bool
    let resultJSON: String?
    let errorMessage: String?
    let completedAt: Date
}

private struct CreateConversationBody: Encodable {
    /// The `/v1/chats` discriminator: a persona conversation, not a direct message.
    let type = "persona"
    let personaSlug: String
    let model: String?

    enum CodingKeys: String, CodingKey {
        case type
        case personaSlug = "persona_slug"
        case model
    }
}

private struct SendMessageBody: Encodable {
    let message: String
    /// Omitted when nil; its presence is what makes adh offer device tools.
    let deviceID: String?

    enum CodingKeys: String, CodingKey {
        case message
        case deviceID = "device_id"
    }
}

/// The `tool_results` request body, snake_case, within adh's limits.
///
/// adh validates with zod, whose `string().max(n)` counts JavaScript string
/// length: UTF-16 code units, not characters. The limits below are in that
/// unit, so an error full of emoji is cut short enough to be accepted.
enum DeviceToolResultBody {
    static let maxBytes = 65_536
    static let maxErrorUTF16 = 4000
    static let maxCodeUTF16 = 64
    /// How much of a refusal's body is kept for the log.
    static let maxLoggedReplyBytes = 1024

    /// `text` cut to at most `limit` UTF-16 code units, on a character
    /// boundary, so neither a surrogate pair nor a grapheme is split.
    static func truncated(_ text: String, toUTF16 limit: Int) -> String {
        guard text.utf16.count > limit else { return text }
        var units = 0
        var kept = ""
        for character in text {
            let width = character.utf16.count
            if units + width > limit { break }
            units += width
            kept.append(character)
        }
        return kept
    }

    /// What to log when adh refused a posted result: the start of its reply,
    /// or nil when the status is 2xx and the result was taken.
    static func rejectionDetail(status: Int, body: Data) -> String? {
        guard !(200..<300).contains(status) else { return nil }
        let text = String(decoding: body.prefix(maxLoggedReplyBytes), as: UTF8.self)
        return text.isEmpty ? "(empty reply)" : text
    }

    /// adh takes at most this many usage entries for one delegation.
    static let maxUsageEntries = 32

    /// The body for `result`. `usage` is sent only for a delegation and only
    /// when it has entries; a tool call passes none, since adh refuses usage
    /// on one. Each entry is brought within adh's limits
    /// (`DeviceUsageEntry.sanitized`), and one that cannot be is dropped and
    /// logged, so bad usage never costs the answer. Entries past
    /// `maxUsageEntries` are folded in (`capped(_:)`), so the total is kept.
    static func encode(callID: String, result: DeviceToolResult, usage: [DeviceUsageEntry] = []) -> Data? {
        let valid = usage.compactMap(\.sanitized)
        if valid.count < usage.count {
            let dropped = usage.count - valid.count
            PersonaChatCoordinator.logger.error("Dropped \(dropped, privacy: .public) usage entries for \(callID, privacy: .public) that adh would refuse: an unknown provider kind or an empty model")
        }
        let (usage, unmatched) = capped(valid)
        if valid.count > maxUsageEntries {
            let folded = valid.count - maxUsageEntries
            PersonaChatCoordinator.logger.notice("Folded \(folded, privacy: .public) usage entries past \(maxUsageEntries, privacy: .public) into the kept ones for \(callID, privacy: .public); \(unmatched, privacy: .public) had no kept entry of the same provider and model and went into the last")
        }
        if let data = serialize(callID: callID, result: result, usage: usage) { return data }
        // Too large, or the payload was not valid JSON: say so instead of
        // leaving the persona waiting. The usage was still spent, so it goes too.
        // The wording names no tool: a delegation's answer lands here as well.
        let fallback = DeviceToolResult.failure(
            error: "The result was too large or not valid JSON.",
            code: "result_too_large"
        )
        return serialize(callID: callID, result: fallback, usage: usage)
    }

    /// `usage` cut to `maxUsageEntries` without losing spend: the first
    /// `maxUsageEntries` are kept, and each entry past them is summed into
    /// the last kept entry with the same provider kind and model, or into the
    /// last entry when none has them. `unmatched` counts those last ones,
    /// whose tokens are then priced at the last entry's model.
    static func capped(_ usage: [DeviceUsageEntry]) -> (entries: [DeviceUsageEntry], unmatched: Int) {
        guard usage.count > maxUsageEntries else { return (usage, 0) }
        var kept = Array(usage.prefix(maxUsageEntries))
        var unmatched = 0
        for extra in usage.dropFirst(maxUsageEntries) {
            let match = kept.lastIndex {
                $0.providerKind == extra.providerKind && $0.model == extra.model
            }
            if match == nil { unmatched += 1 }
            let target = match ?? kept.count - 1
            kept[target] = kept[target].adding(extra)
        }
        return (kept, unmatched)
    }

    private static func serialize(callID: String, result: DeviceToolResult, usage: [DeviceUsageEntry]) -> Data? {
        var inner: [String: Any] = ["ok": result.ok]
        if let json = result.dataJSON {
            guard let value = try? JSONSerialization.jsonObject(with: json, options: [.fragmentsAllowed]) else {
                return nil
            }
            inner["data"] = value
        }
        if let error = result.error { inner["error"] = truncated(error, toUTF16: maxErrorUTF16) }
        if let code = result.code { inner["code"] = truncated(code, toUTF16: maxCodeUTF16) }
        // The limit applies to the serialized result alone.
        guard let innerData = try? JSONSerialization.data(withJSONObject: inner),
              innerData.count <= maxBytes
        else { return nil }
        var body: [String: Any] = ["call_id": callID, "result": inner]
        if !usage.isEmpty { body["usage"] = usage.map(\.wireObject) }
        return try? JSONSerialization.data(withJSONObject: body)
    }
}

private struct CreatedConversation: Decodable {
    let id: String
}

private struct TokenPayload: Decodable {
    let text: String?
}

private struct ToolStartedPayload: Decodable {
    let name: String
    let arguments: String?
}

private struct ToolCompletedPayload: Decodable {
    let name: String
    let ok: Bool
    let result: String?
}

private struct ErrorPayload: Decodable {
    let message: String?
}

private struct StatusPayload: Decodable {
    let phase: String?
}

extension PersonaChatCoordinator: Loggable {
    public static nonisolated let logger = makeLogger()
}
