import Foundation
import os

/// Serializes every read-refresh-write of a saved Claude credential across
/// processes.
///
/// A saved login's refresh token is single use: two processes that each read
/// it, refresh it and write the answer back leave one of them holding a spent
/// token. The app, stenographerd, `steno` and `claude-accounts` all change the
/// same saved items, so a switch and a refresh hold this lock from the read to
/// the write.
public protocol ClaudeCredentialLocking: Sendable {
    /// Runs `body` holding the lock, waiting up to `timeout` for it. Throws
    /// ``ClaudeCredentialLockError`` when it cannot be had; a throw from `body`
    /// passes through after the lock is released.
    func withLock<T: Sendable>(
        timeout: Duration, _ body: @Sendable () async throws -> T
    ) async throws -> T
}

/// Why the lock could not be taken. Both name the lock file, so whoever reads
/// the error can see which file another process is holding.
public enum ClaudeCredentialLockError: Error, LocalizedError, Equatable {
    case timedOut(path: String, waited: Duration)
    case unavailable(path: String, reason: String)

    public var errorDescription: String? {
        switch self {
        case .timedOut(let path, let waited):
            let seconds = Double(waited.components.seconds)
                + Double(waited.components.attoseconds) / 1e18
            return "Timed out after \(Self.format(seconds))s waiting for the Claude accounts lock at "
                + "\(path) — another process is changing saved accounts."
        case .unavailable(let path, let reason):
            return "Couldn't open the Claude accounts lock at \(path): \(reason)."
        }
    }

    private static func format(_ seconds: Double) -> String {
        seconds == seconds.rounded() ? String(Int(seconds)) : String(format: "%.2f", seconds)
    }
}

/// `flock(2)` on one file every process that changes saved accounts can reach.
///
/// The kernel drops an `flock` when its holder's descriptor closes, including
/// when the process dies, so a crashed holder never wedges the others. A
/// waiter polls a non-blocking `flock` until its deadline instead of blocking
/// in the kernel, so a waiting task stays cancellable and the deadline is
/// exact. Re-entrant within one task tree, and only while the hold lasts: a
/// refresh run inside a switch that already holds this file does not wait on
/// itself, but a `Task {}` spawned inside a locked body that runs after the
/// outer `withLock` returned takes the lock for real.
public struct ClaudeCredentialLock: ClaudeCredentialLocking {

    /// `~/Library/Application Support/com.agenticdevelopmentstudio.claude-accounts/credentials.lock`.
    /// Named for the shared store rather than Stenographer, since
    /// `claude-accounts` runs without Stenographer installed.
    public static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support", isDirectory: true)
            .appendingPathComponent("com.agenticdevelopmentstudio.claude-accounts", isDirectory: true)
            .appendingPathComponent("credentials.lock")
    }

    /// How often a waiter tries again.
    public static let pollInterval: Duration = .milliseconds(25)

    public let url: URL

    public init(url: URL = ClaudeCredentialLock.defaultURL) {
        self.url = url
    }

    /// One hold of one lock file, live from taking it to letting it go.
    ///
    /// Task-locals are inherited by unstructured `Task {}` too, so a path
    /// alone would let a task that outlives the hold skip the lock. A body
    /// counts as re-entrant only while the hold it inherited is still active.
    final class Holding: Sendable {
        let path: String
        private let active = OSAllocatedUnfairLock(initialState: true)

        init(path: String) { self.path = path }

        var isActive: Bool { active.withLock { $0 } }
        func end() { active.withLock { $0 = false } }
    }

    /// The holds this task inherited, live or ended.
    @TaskLocal static var holdings: [Holding] = []

    public func withLock<T: Sendable>(
        timeout: Duration, _ body: @Sendable () async throws -> T
    ) async throws -> T {
        let path = url.path
        let inherited = Self.holdings.filter(\.isActive)
        if inherited.contains(where: { $0.path == path }) { return try await body() }

        let descriptor = try await acquire(path: path, timeout: timeout)
        let holding = Holding(path: path)
        defer {
            holding.end()
            flock(descriptor, LOCK_UN)
            close(descriptor)
        }
        return try await Self.$holdings.withValue(inherited + [holding]) {
            try await body()
        }
    }

    private func acquire(path: String, timeout: Duration) async throws -> Int32 {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        } catch {
            throw ClaudeCredentialLockError.unavailable(path: path, reason: error.localizedDescription)
        }
        let descriptor = open(path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else {
            throw ClaudeCredentialLockError.unavailable(path: path, reason: String(cString: strerror(errno)))
        }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while true {
            if flock(descriptor, LOCK_EX | LOCK_NB) == 0 { return descriptor }
            let failure = errno
            guard failure == EWOULDBLOCK || failure == EINTR else {
                close(descriptor)
                throw ClaudeCredentialLockError.unavailable(path: path, reason: String(cString: strerror(failure)))
            }
            if clock.now >= deadline {
                close(descriptor)
                throw ClaudeCredentialLockError.timedOut(path: path, waited: timeout)
            }
            do {
                try await Task.sleep(for: Self.pollInterval)
            } catch {
                close(descriptor)
                throw error
            }
        }
    }
}
