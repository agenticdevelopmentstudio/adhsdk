// Tests/AgenticDeveloperHubSDKAgentsTests/Client/ScriptedAgentTransport.swift
//
// A transport for the client and chat-session suites: it records every
// request, answers from per-route replies (then a queue, then 404), and lets
// a test push envelopes and feed items.
import Foundation
import Synchronization
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKAgents

struct RecordedRequest: Sendable, Equatable {
    var method: String
    var path: [String]
    var query: [String: String]
    var body: Data?

    /// The body as a JSON object, for comparing without key order.
    var bodyObject: NSDictionary? {
        body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? NSDictionary }
    }
}

struct TransportDown: Error, LocalizedError {
    var errorDescription: String? { "Connection refused" }
}

final class ScriptedAgentTransport: AgentTransport {

    enum Answer: Sendable {
        case reply(AgentTransportReply)
        case fail(any Error)
    }

    private struct State {
        var requests: [RecordedRequest] = []
        var routes: [String: Answer] = [:]
        var queue: [Answer] = []
        var holds: [String: (gate: AsyncStream<Void>, open: AsyncStream<Void>.Continuation)] = [:]
        /// The gates of held requests that came in, until `release` opens them:
        /// every request held on a key, so a second hold armed while the first
        /// request still waits never strands it.
        var waiting: [String: [AsyncStream<Void>.Continuation]] = [:]
        var arrived: Set<String> = []
    }

    private let state = Mutex(State())
    private let envelopeStream: AsyncStream<AgentEnvelope>
    private let envelopeSink: AsyncStream<AgentEnvelope>.Continuation
    private let feedStream: AsyncStream<ActivityFeedItem>
    private let feedSink: AsyncStream<ActivityFeedItem>.Continuation

    init() {
        (envelopeStream, envelopeSink) = AsyncStream<AgentEnvelope>.makeStream()
        (feedStream, feedSink) = AsyncStream<ActivityFeedItem>.makeStream()
    }

    var requests: [RecordedRequest] { state.withLock { $0.requests } }

    /// Answers `method` on `path` (joined with `/`) every time.
    func route(_ method: String, _ path: [String], _ answer: Answer) {
        state.withLock { $0.routes["\(method) \(path.joined(separator: "/"))"] = answer }
    }

    func route<Value: Encodable>(_ method: String, _ path: [String], status: Int = 200, json value: Value) {
        let body = (try? AgentsJSON.encode(value)) ?? Data()
        route(method, path, .reply(AgentTransportReply(status: status, body: body)))
    }

    /// Answers the next request no route covers.
    func enqueue(_ answer: Answer) {
        state.withLock { $0.queue.append(answer) }
    }

    func enqueue(status: Int, body: String = "") {
        enqueue(.reply(AgentTransportReply(status: status, body: Data(body.utf8))))
    }

    /// Holds the next request to `method` on `path` until `release` is called
    /// for it; `arrived` says when that request has come in.
    func holdNext(_ method: String, _ path: [String]) {
        let key = "\(method) \(path.joined(separator: "/"))"
        let (gate, open) = AsyncStream<Void>.makeStream()
        state.withLock {
            $0.holds[key] = (gate, open)
            $0.arrived.remove(key)
        }
    }

    func arrived(_ method: String, _ path: [String]) -> Bool {
        state.withLock { $0.arrived.contains("\(method) \(path.joined(separator: "/"))") }
    }

    /// Opens every hold on `method` and `path`: the one still armed and every
    /// held request that came in.
    func release(_ method: String, _ path: [String]) {
        let key = "\(method) \(path.joined(separator: "/"))"
        // Before the request came in its hold is still in `holds`: its gate is
        // opened but the hold stays, so the request still records `arrived`
        // when it comes, then goes straight through. After, it is in `waiting`.
        state.withLock {
            $0.holds[key]?.open.finish()
            for gate in $0.waiting.removeValue(forKey: key) ?? [] { gate.finish() }
        }
    }

    func push(_ envelope: AgentEnvelope) { envelopeSink.yield(envelope) }
    func push(_ item: ActivityFeedItem) { feedSink.yield(item) }

    func request(method: String, path: [String], query: [String: String], body: Data?) async throws
        -> AgentTransportReply {
        let key = "\(method) \(path.joined(separator: "/"))"
        let hold = state.withLock { state -> AsyncStream<Void>? in
            guard let hold = state.holds.removeValue(forKey: key) else { return nil }
            state.waiting[key, default: []].append(hold.open)
            state.arrived.insert(key)
            return hold.gate
        }
        if let hold {
            for await _ in hold {}
        }
        let answer = state.withLock { state -> Answer in
            state.requests.append(RecordedRequest(method: method, path: path, query: query, body: body))
            if let routed = state.routes["\(method) \(path.joined(separator: "/"))"] { return routed }
            if !state.queue.isEmpty { return state.queue.removeFirst() }
            let body = Data(#"{"error":"not_found","message":"none"}"#.utf8)
            return .reply(AgentTransportReply(status: 404, body: body))
        }
        switch answer {
        case .reply(let reply): return reply
        case .fail(let error): throw error
        }
    }

    func events(session: UUID) -> AsyncStream<AgentEnvelope> { envelopeStream }
    func activityFeed() -> AsyncStream<ActivityFeedItem> { feedStream }
}

/// Reads a chat session's events in order, skipping `sessionStatus` but
/// remembering the latest one.
struct ChatEventReader {
    private var iterator: AsyncStream<ChatEvent>.Iterator
    private(set) var status: ChatSessionStatus?

    init(_ stream: AsyncStream<ChatEvent>) {
        iterator = stream.makeAsyncIterator()
    }

    mutating func next() async -> ChatEvent? {
        while let event = await iterator.next() {
            if case .sessionStatus(let status) = event {
                self.status = status
                continue
            }
            return event
        }
        return nil
    }

    /// The next `count` events.
    mutating func take(_ count: Int) async -> [ChatEvent] {
        var events: [ChatEvent] = []
        while events.count < count, let event = await next() { events.append(event) }
        return events
    }

    /// Events up to and including the first that matches.
    mutating func until(_ match: (ChatEvent) -> Bool) async -> [ChatEvent] {
        var events: [ChatEvent] = []
        while let event = await next() {
            events.append(event)
            if match(event) { break }
        }
        return events
    }

    /// Reads until a status matching `match` has been seen.
    mutating func untilStatus(_ match: (ChatSessionStatus) -> Bool) async {
        if let status, match(status) { return }
        while let event = await iterator.next() {
            if case .sessionStatus(let status) = event {
                self.status = status
                if match(status) { return }
            }
        }
    }
}
