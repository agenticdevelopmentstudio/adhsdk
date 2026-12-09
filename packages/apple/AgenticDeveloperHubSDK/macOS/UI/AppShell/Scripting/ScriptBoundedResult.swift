import Foundation
import Synchronization

/// An async operation the main thread can wait for synchronously, for at most
/// a limit: what Cocoa Scripting needs when a feature's store answers
/// asynchronously, since Cocoa Scripting asks for every element and every
/// value at once, on the main thread.
///
/// The operation runs in a detached task, never on the main actor, so a main
/// thread blocked in `wait(limit:)` cannot stop it from finishing. That holds
/// only while nothing on the operation's path needs the main actor: a GRDB
/// store's reads and writes qualify, a `@MainActor` model does not (use
/// `suspendExecution()` and a main-actor task for those).
///
/// ```swift
/// let visits = ScriptBoundedResult { try await store.recent(limit: 500, before: nil, excludingLocalFiles: false) }
/// switch visits.wait(limit: .seconds(5)) { … }
/// ```
public final class ScriptBoundedResult<Value: Sendable>: Sendable {
    private let state = Mutex<Result<Value, any Error>?>(nil)
    private let finished = DispatchSemaphore(value: 0)
    private let task: Task<Value, any Error>

    /// Starts `operation` at once, off the main actor.
    public init(_ operation: @escaping @Sendable () async throws -> Value) {
        task = Task.detached(operation: operation)
        Task.detached { [self] in
            let result = await task.result
            state.withLock { $0 = result }
            finished.signal()
        }
    }

    /// The outcome, waiting at most `limit` for it; nil when it outlasts the
    /// limit (the operation goes on).
    public func wait(limit: Duration) -> Result<Value, any Error>? {
        if let result = state.withLock({ $0 }) { return result }
        let (seconds, attoseconds) = limit.components
        let nanoseconds = max(0, Int(seconds) * 1_000_000_000 + Int(attoseconds / 1_000_000_000))
        guard finished.wait(timeout: .now() + .nanoseconds(nanoseconds)) == .success else { return nil }
        // Put the signal back for whoever waits next.
        finished.signal()
        return state.withLock { $0 }
    }

    /// The value, or a `ScriptingError.failed` naming `className` and
    /// `operation` when the operation threw or outlasted `limit` (by default
    /// ten seconds: well under the Apple Event's two minutes, long enough for
    /// a busy store).
    public func value(
        limit: Duration = .seconds(10), className: String, operation: String
    ) throws -> Value {
        switch wait(limit: limit) {
        case .success(let value)?:
            return value
        case .failure(let error)?:
            throw ScriptingError.failed(class: className, operation: operation, reason: error.localizedDescription)
        case nil:
            throw ScriptingError.failed(
                class: className, operation: operation, reason: "the store did not answer in time.")
        }
    }

    /// Cancels the operation; a wait then answers its cancellation.
    public func cancel() {
        task.cancel()
    }
}
