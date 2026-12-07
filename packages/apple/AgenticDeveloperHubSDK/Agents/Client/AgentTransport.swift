// Agents/Client/AgentTransport.swift
import Foundation

/// The carrier between an `AgentClient` and the agent host's routes: one
/// HTTP-shaped request call and the two live streams.
///
/// A transport hides how the routes are reached (HTTP and SSE, XPC and push
/// channels, a script in a test), so the screens and `AgentChatSession` are
/// written once. It never interprets a reply: every answer the host gives,
/// 4xx and 5xx included, comes back as an `AgentTransportReply`, and a
/// transport throws only when no answer could be had (the daemon is not
/// running, the connection dropped).
///
/// Recipe: `cookbook/ai/agents/agent-client.md`.
public protocol AgentTransport: Sendable {

    /// Sends one request and returns the host's answer.
    ///
    /// - Parameters:
    ///   - method: `GET`, `POST`, `PUT` or `DELETE`, in upper case.
    ///   - path: The route's segments below the mount point, unencoded and
    ///     with no slash in any segment, for example
    ///     `["agent","agents","notifications"]` or `["models","resolve"]`. The
    ///     transport joins and encodes them and adds the mount.
    ///   - query: Query items, unencoded.
    ///   - body: The JSON body, or nil.
    ///
    /// For `POST agent/sessions/<id>/messages` the call returns as soon as the
    /// host accepted the turn (200 for an HTTP stream the transport does not
    /// wait to read, 202 over XPC); the turn's envelopes arrive through
    /// `events(session:)`.
    func request(method: String, path: [String], query: [String: String], body: Data?) async throws
        -> AgentTransportReply

    /// The envelopes of one session as they happen, with no replay. Finishes
    /// when the consumer cancels or the connection ends.
    func events(session: UUID) -> AsyncStream<AgentEnvelope>

    /// Every activity entry the host records or undoes, for every session, as
    /// it happens, with no replay. Finishes when the consumer cancels or the
    /// connection ends.
    func activityFeed() -> AsyncStream<ActivityFeedItem>
}

/// One answer from the host: its status and its undecoded body.
public struct AgentTransportReply: Sendable, Equatable {
    public var status: Int
    public var body: Data

    public init(status: Int, body: Data) {
        self.status = status
        self.body = body
    }
}
