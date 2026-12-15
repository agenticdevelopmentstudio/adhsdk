import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import XCTest

/// Criterion 6.3.1, the toolkit's half: a login item vends one Mach service,
/// so the suite daemon hands out its other XPC services' endpoints by name.
/// In process, over anonymous listeners standing in for the Mach service.
final class ApplicationSuiteServiceEndpointTests: XCTestCase {

    private func client(_ daemon: InProcessDaemon) -> ApplicationSuiteDaemonClient {
        ApplicationSuiteDaemonClient(
            daemonName: "adhd", machServiceName: "unused",
            connector: RecordingDaemonConnector(endpoint: daemon.endpoint))
    }

    /// 6.3.1: a published endpoint is fetched by name and reaches its service.
    func test_6_3_1_publishedEndpointFetchedByName() async throws {
        let daemon = InProcessDaemon()
        let server = PingServer()
        let service = NSXPCListener.anonymous()
        service.delegate = server
        service.resume()
        defer { service.invalidate() }
        daemon.listener.publish(service: "adhd", endpoint: service.endpoint)

        let endpoint = try await client(daemon).serviceEndpoint(named: "adhd")
        let connection = NSXPCConnection(listenerEndpoint: endpoint)
        connection.remoteObjectInterface = NSXPCInterface(with: PingService.self)
        connection.resume()
        defer { connection.invalidate() }
        let answer: String = try await withCheckedThrowingContinuation { continuation in
            let proxy = connection.remoteObjectProxyWithErrorHandler { continuation.resume(throwing: $0) }
            (proxy as? PingService)?.ping { continuation.resume(returning: $0) }
        }
        XCTAssertEqual(answer, "pong")
    }

    /// 6.3.1: publishing before the daemon listens counts too.
    func test_6_3_1_publishBeforeResume() async throws {
        let service = NSXPCListener.anonymous()
        let listener = ApplicationSuiteDaemonListener(
            listener: .anonymous(), version: "1", runMode: .atLogin, codeSigningRequirement: nil,
            exitProcess: {})
        listener.publish(service: "adhd", endpoint: service.endpoint)
        listener.resume()
        let client = ApplicationSuiteDaemonClient(
            daemonName: "adhd", machServiceName: "unused",
            connector: RecordingDaemonConnector(endpoint: listener.endpoint))
        _ = try await client.serviceEndpoint(named: "adhd")
    }

    /// 6.3.1: an unknown name throws serviceUnavailable, naming the daemon and
    /// the service.
    func test_6_3_1_unknownNameThrows() async {
        let daemon = InProcessDaemon()
        do {
            _ = try await client(daemon).serviceEndpoint(named: "nope")
            XCTFail("an unpublished service answered")
        } catch let error as ApplicationSuiteDaemonError {
            XCTAssertEqual(error, .serviceUnavailable(daemon: "adhd", service: "nope"))
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }

    /// 6.3.1: fetching an endpoint does not attach the caller.
    func test_6_3_1_fetchingDoesNotAttach() async throws {
        let daemon = InProcessDaemon(runMode: .whileAppsRun, idleExitDelay: 5)
        daemon.listener.publish(service: "adhd", endpoint: NSXPCListener.anonymous().endpoint)
        _ = try await client(daemon).serviceEndpoint(named: "adhd")
        _ = try? await client(daemon).serviceEndpoint(named: "nope")
        XCTAssertEqual(daemon.listener.attachedCount, 0)
    }

    /// 6.3.1: with no daemon answering, fetching fails as not running.
    func test_6_3_1_noDaemonIsNotRunning() async {
        let client = ApplicationSuiteDaemonClient(
            daemonName: "adhd", machServiceName: "com.example.nobody.\(UUID())", callTimeout: 1)
        do {
            _ = try await client.serviceEndpoint(named: "adhd")
            XCTFail("no daemon answered, yet an endpoint came back")
        } catch let error as ApplicationSuiteDaemonError {
            guard case .notRunning = error else { return XCTFail("unexpected \(error)") }
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }
}

extension ApplicationSuiteServiceEndpointTests {

    /// Answers `ping` with `pong`, over the endpoint the daemon hands out.
    @objc protocol PingService {
        func ping(withReply reply: @escaping @Sendable (String) -> Void)
    }

    final class PingServer: NSObject, PingService, NSXPCListenerDelegate, @unchecked Sendable {
        func ping(withReply reply: @escaping @Sendable (String) -> Void) { reply("pong") }

        func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
            connection.exportedInterface = NSXPCInterface(with: PingService.self)
            connection.exportedObject = self
            connection.resume()
            return true
        }
    }
}
