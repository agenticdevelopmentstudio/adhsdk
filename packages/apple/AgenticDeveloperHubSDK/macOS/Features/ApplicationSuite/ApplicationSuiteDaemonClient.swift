import AgenticDeveloperHubSDKCore
import Foundation

/// An app's XPC connection to its suite's daemon, by the daemon's Mach
/// service name (never a literal: `ApplicationSuiteDefinition.daemonMachServiceName`).
///
/// One client lives for the app's run. Its connection is made on the first
/// call and made again after it is lost (interrupted or invalidated), so
/// after the daemon restarts the next call on the same client succeeds with
/// no relaunch, on a connection made to the daemon now answering. A message to
/// a registered login item's Mach service starts the daemon on demand.
///
/// Every call ends within ``callTimeout``: with the reply, or with
/// `ApplicationSuiteDaemonError.notRunning`, never a bare XPC error. A call
/// interrupted by the daemon going away is tried once more inside the same
/// limit, since launchd starts it again.
public final class ApplicationSuiteDaemonClient: @unchecked Sendable {

    /// The daemon's name, for errors.
    public let daemonName: String

    /// The Mach service connected to.
    public let machServiceName: String

    /// The most a call waits, from the call to its reply or error.
    public let callTimeout: TimeInterval

    private let connector: any ApplicationSuiteDaemonConnecting
    private let lock = NSLock()
    private var connection: NSXPCConnection?
    private var lostHandler: (@Sendable (Loss) -> Void)?

    /// - Parameters:
    ///   - daemonName: the daemon's name, for errors.
    ///   - machServiceName: the daemon's Mach service.
    ///   - connector: makes the connection.
    ///   - callTimeout: the most a call waits; under 5 seconds (4.2 d).
    public init(
        daemonName: String,
        machServiceName: String,
        connector: any ApplicationSuiteDaemonConnecting = ApplicationSuiteMachServiceConnector(),
        callTimeout: TimeInterval = 4.5
    ) {
        self.daemonName = daemonName
        self.machServiceName = machServiceName
        self.connector = connector
        self.callTimeout = callTimeout
    }

    /// Called, on any thread, each time the current connection is interrupted
    /// (the daemon went away) or invalidated; never for one already replaced
    /// or ended by ``invalidate()``.
    public func onConnectionLost(_ handler: @escaping @Sendable (Loss) -> Void) {
        lock.withLock { lostHandler = handler }
    }

    /// Ends the connection; the next call makes a new one.
    public func invalidate() {
        let current = lock.withLock { () -> NSXPCConnection? in
            defer { connection = nil }
            return connection
        }
        current?.invalidate()
    }

    // MARK: - Calls

    /// The daemon's pid, version and run mode.
    public func status() async throws -> Status {
        try await call { proxy, reply in
            proxy.daemonStatus { pid, version, mode in reply(Status(pid: pid, version: version, runMode: mode)) }
        }
    }

    /// Attaches this app, which keeps a while-apps-run daemon up; its pid.
    @discardableResult
    public func attach(appName: String, runMode: ApplicationSuiteDaemonRunMode) async throws -> Int32 {
        try await call { proxy, reply in
            proxy.attach(appName: appName, runMode: runMode.rawValue) { pid in reply(pid) }
        }
    }

    /// Tells the daemon the run mode changed.
    public func setRunMode(_ mode: ApplicationSuiteDaemonRunMode) async throws {
        try await call { proxy, reply in proxy.setRunMode(mode.rawValue) { reply(()) } }
    }

    /// Sends `text`; the daemon answers it back with its pid.
    public func echo(_ text: String) async throws -> Echo {
        try await call { proxy, reply in proxy.echo(text) { answer, pid in reply(Echo(text: answer, pid: pid)) } }
    }

    /// The endpoint of the service the daemon publishes under `name`, to make
    /// an `NSXPCConnection(listenerEndpoint:)` with. Does not attach, so a
    /// command-line tool can ask without keeping a while-apps-run daemon up.
    /// Throws `ApplicationSuiteDaemonError.serviceUnavailable` when the
    /// daemon publishes no such service, and `.notRunning` as every call does.
    public func serviceEndpoint(named name: String) async throws -> NSXPCListenerEndpoint {
        let answer: EndpointReply = try await call { proxy, reply in
            proxy.serviceEndpoint(named: name) { endpoint in reply(EndpointReply(endpoint: endpoint)) }
        }
        guard let endpoint = answer.endpoint else {
            throw ApplicationSuiteDaemonError.serviceUnavailable(daemon: daemonName, service: name)
        }
        return endpoint
    }

    /// Asks the daemon to exit once it has replied.
    public func terminate() async throws {
        try await call { proxy, reply in proxy.terminate { reply(()) } }
    }

    /// One call on the daemon's protocol, ended within ``callTimeout``.
    public func call<T: Sendable>(
        _ invoke: @escaping @Sendable (any ApplicationSuiteDaemonXPC, @escaping @Sendable (T) -> Void) -> Void
    ) async throws -> T {
        let deadline = Date().addingTimeInterval(callTimeout)
        do {
            return try await attempt(until: deadline, invoke)
        } catch let failure as Failure {
            guard case .interrupted = failure, Date() < deadline else { throw failure.error(daemon: daemonName) }
        }
        do {
            return try await attempt(until: deadline, invoke)
        } catch let failure as Failure {
            throw failure.error(daemon: daemonName)
        }
    }

    private func attempt<T: Sendable>(
        until deadline: Date,
        _ invoke: @escaping @Sendable (any ApplicationSuiteDaemonXPC, @escaping @Sendable (T) -> Void) -> Void
    ) async throws -> T {
        let connection = currentConnection()
        let once = Once<T>()
        return try await withCheckedThrowingContinuation { continuation in
            once.set(continuation)
            let proxy = connection.remoteObjectProxyWithErrorHandler { error in
                once.resume(.failure(Failure(error)))
            }
            guard let daemon = proxy as? any ApplicationSuiteDaemonXPC else {
                once.resume(.failure(Failure.other("the proxy is not the daemon's protocol")))
                return
            }
            let wait = max(0, deadline.timeIntervalSinceNow)
            DispatchQueue.global().asyncAfter(deadline: .now() + wait) {
                once.resume(.failure(Failure.timedOut(wait)))
            }
            invoke(daemon) { value in once.resume(.success(value)) }
        }
    }

    private func currentConnection() -> NSXPCConnection {
        lock.withLock {
            if let connection { return connection }
            let made = connector.makeConnection(machServiceName: machServiceName)
            made.remoteObjectInterface = NSXPCInterface(with: ApplicationSuiteDaemonXPC.self)
            made.interruptionHandler = { [weak self, weak made] in self?.lost(.interrupted, made) }
            made.invalidationHandler = { [weak self, weak made] in self?.lost(.invalidated, made) }
            made.resume()
            connection = made
            return made
        }
    }

    /// Reports a loss of the current connection only: a connection already
    /// replaced or ended by ``invalidate()`` is no longer the app's, and its
    /// late interruption or invalidation would undo the state the next
    /// attach set.
    ///
    /// A lost connection, interrupted or invalidated, is ended and dropped
    /// before the loss is reported, so the next call (a recovery's attach
    /// among them) makes a new one. An interrupted connection kept for reuse
    /// reconnects to the endpoint it was made for, which for an endpoint the
    /// connector hands out is the daemon that went away, never the one that
    /// replaced it; its own late invalidation is then not the current
    /// connection's and is not reported.
    private func lost(_ loss: Loss, _ which: NSXPCConnection?) {
        let (handler, ended) = lock.withLock { () -> ((@Sendable (Loss) -> Void)?, NSXPCConnection?) in
            guard let which, connection === which else { return (nil, nil) }
            connection = nil
            return (lostHandler, loss == .interrupted ? which : nil)
        }
        ended?.invalidate()
        handler?(loss)
    }
}

extension ApplicationSuiteDaemonClient {

    /// How the connection was lost.
    public enum Loss: Sendable, Equatable {
        /// The daemon went away; the next call makes a new connection.
        case interrupted
        /// The connection is over (the service could not be found, or it
        /// was ended); the next call makes a new one.
        case invalidated
    }

    /// The daemon's answer to ``status()``.
    public struct Status: Sendable, Equatable {
        public let pid: Int32
        public let version: String
        public let runMode: String
    }

    /// The daemon's answer to ``echo(_:)``.
    public struct Echo: Sendable, Equatable {
        public let text: String
        public let pid: Int32
    }

    /// A published endpoint, or nil, carried out of the reply. An endpoint is
    /// an immutable token XPC hands across processes, so it may cross threads.
    struct EndpointReply: @unchecked Sendable {
        let endpoint: NSXPCListenerEndpoint?
    }

    /// A failed attempt, before it becomes the client's error.
    enum Failure: Error {
        case interrupted
        case invalidated(String)
        case timedOut(TimeInterval)
        case other(String)

        init(_ error: any Error) {
            let error = error as NSError
            switch (error.domain, error.code) {
            case (NSCocoaErrorDomain, NSXPCConnectionInterrupted): self = .interrupted
            case (NSCocoaErrorDomain, NSXPCConnectionInvalid): self = .invalidated(error.localizedDescription)
            default: self = .other(error.localizedDescription)
            }
        }

        func error(daemon: String) -> ApplicationSuiteDaemonError {
            switch self {
            case .interrupted: .notRunning(daemon: daemon, reason: "the connection was interrupted")
            case let .invalidated(detail): .notRunning(daemon: daemon, reason: "no daemon answers: \(detail)")
            case let .timedOut(seconds):
                .notRunning(daemon: daemon, reason: String(format: "no answer in %.1f s", seconds))
            case let .other(detail): .notRunning(daemon: daemon, reason: detail)
            }
        }
    }

    /// Resumes a continuation once, whichever of reply, error or timeout
    /// comes first.
    final class Once<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<T, any Error>?
        private var pending: Result<T, any Error>?

        func set(_ continuation: CheckedContinuation<T, any Error>) {
            let early = lock.withLock { () -> Result<T, any Error>? in
                if let pending { return pending }
                self.continuation = continuation
                return nil
            }
            if let early { continuation.resume(with: early) }
        }

        func resume(_ result: Result<T, any Error>) {
            let waiting = lock.withLock { () -> CheckedContinuation<T, any Error>? in
                defer { continuation = nil }
                if continuation == nil, pending == nil { pending = result }
                return continuation
            }
            waiting?.resume(with: result)
        }
    }
}
