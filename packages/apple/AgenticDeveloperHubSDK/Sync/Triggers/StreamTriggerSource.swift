import Foundation

/// What the backend's change stream can tell the Sync module. Mirrors the
/// client package's `SyncStreamSignal`; Sync depends on neither the client
/// nor its types, so the host maps one to the other.
public enum SyncStreamWake: Sendable, Equatable {
    case stale
    case ready
}

/// Turns a server change stream into `.remoteChange` kicks.
///
/// Connects and yields a kick per `stale`. A connection is *productive* when
/// it delivered a signal or stayed open longer than `stableAfter`; one resets
/// the backoff, and a productive clean close reconnects after 1s. An error,
/// or a clean close that was not productive (a server or proxy answering 200
/// and hanging up at once), backs off exponentially: 1s doubling to a 60s
/// cap, plus jitter. An error `isUnauthorized` accepts gets that backoff the
/// first time, so a host that renews its credential on a 401 can retry with
/// the new one; a second in a row parks for `unauthorizedDelay`, so a client
/// whose credential is dead stops hammering the server. On `ready`, meaning
/// the server has no change hub, it waits 10 minutes before trying again,
/// relying on polling meanwhile.
public final class StreamTriggerSource: SyncTriggerSource, @unchecked Sendable {
    public typealias Connect = @Sendable () async throws -> AsyncThrowingStream<SyncStreamWake, Error>
    public typealias Sleep = @Sendable (Duration) async throws -> Void

    public let kicks: AsyncStream<SyncKickReason>
    private let task: Task<Void, Never>
    private let continuation: AsyncStream<SyncKickReason>.Continuation

    public static let reconnectDelay: Duration = .seconds(1)
    public static let maxBackoff: Duration = .seconds(60)
    public static let readyDelay: Duration = .seconds(600)
    public static let stableAfter: Duration = .seconds(30)
    public static let unauthorizedDelay: Duration = .seconds(600)

    /// - Parameters:
    ///   - jitter: extra delay added to each error backoff (default: up to 25%).
    ///   - sleep: injectable for tests; defaults to `Task.sleep`.
    ///   - now: clock used to decide whether a connection "stayed open".
    ///   - isUnauthorized: whether an error from `connect` or the stream means
    ///     the credential was refused (default: never).
    public init(
        connect: @escaping Connect,
        jitter: @escaping @Sendable (Duration) -> Duration = { base in
            base * Double.random(in: 0...0.25)
        },
        sleep: @escaping Sleep = { try await Task.sleep(for: $0) },
        now: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now },
        isUnauthorized: @escaping @Sendable (any Error) -> Bool = { _ in false }
    ) {
        let (stream, continuation) = AsyncStream.makeStream(of: SyncKickReason.self)
        self.kicks = stream
        self.continuation = continuation
        self.task = Task {
            var backoff = StreamTriggerSource.reconnectDelay
            var unauthorizedStreak = 0
            while !Task.isCancelled {
                let started = now()
                var delivered = false
                var failed = false
                var sawReady = false
                var unauthorized = false
                do {
                    let signals = try await connect()
                    for try await signal in signals {
                        delivered = true
                        switch signal {
                        case .stale: continuation.yield(.remoteChange)
                        case .ready: sawReady = true
                        }
                        if sawReady { break }
                    }
                } catch {
                    failed = true
                    unauthorized = isUnauthorized(error)
                }
                guard !Task.isCancelled else { break }
                let productive = delivered || (now() - started) > StreamTriggerSource.stableAfter
                if productive {
                    backoff = StreamTriggerSource.reconnectDelay
                }
                unauthorizedStreak = unauthorized ? unauthorizedStreak + 1 : 0
                let wait: Duration
                if sawReady {
                    wait = StreamTriggerSource.readyDelay
                } else if unauthorizedStreak > 1 {
                    wait = StreamTriggerSource.unauthorizedDelay
                } else if failed || !productive {
                    wait = backoff + jitter(backoff)
                    backoff = min(backoff * 2, StreamTriggerSource.maxBackoff)
                } else {
                    wait = StreamTriggerSource.reconnectDelay
                }
                do { try await sleep(wait) } catch { break }
            }
            continuation.finish()
        }
    }

    public func stop() {
        task.cancel()
        continuation.finish()
    }

    // The task captures no `self`, so stopping here cannot extend its lifetime.
    deinit {
        stop()
    }
}
