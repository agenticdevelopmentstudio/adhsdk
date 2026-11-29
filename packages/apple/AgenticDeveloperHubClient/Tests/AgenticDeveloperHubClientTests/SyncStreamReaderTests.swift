import Foundation
import Testing

@testable import AgenticDeveloperHubAuth
@testable import AgenticDeveloperHubClient

@Suite("SyncStreamReader")
struct SyncStreamReaderTests {

    private func read(_ text: String) -> [SyncStreamSignal] {
        var reader = SyncStreamReader()
        var out = reader.feed(text: text)
        if let last = reader.finish() { out.append(last) }
        return out
    }

    @Test("comments are skipped")
    func commentsSkipped() {
        #expect(read(": open\n\n: ping\n\n") == [])
    }

    @Test("stale and ready blocks yield signals in order")
    func staleThenReady() {
        #expect(read(": open\n\nevent: stale\ndata: {}\n\nevent: ready\ndata: {}\n\n") == [.stale, .ready])
    }

    @Test("multi-line data is tolerated")
    func multiLineData() {
        #expect(read("event: stale\ndata: {\ndata: }\n\n") == [.stale])
    }

    @Test("unknown events are ignored")
    func unknownEvent() {
        #expect(read("event: weird\ndata: {}\n\nevent: stale\ndata: {}\n\n") == [.stale])
    }

    @Test("CRLF line endings work")
    func crlf() {
        #expect(read(": open\r\n\r\nevent: stale\r\ndata: {}\r\n\r\n") == [.stale])
    }

    @Test("a final block without a blank line is flushed on finish")
    func trailingBlock() {
        #expect(read("event: ready\ndata: {}\n") == [.ready])
    }

    @Test("line-at-a-time feed with a stray CR")
    func lineFeed() {
        var reader = SyncStreamReader()
        #expect(reader.feed(line: "event: stale\r") == nil)
        #expect(reader.feed(line: "data: {}") == nil)
        #expect(reader.feed(line: "") == .stale)
    }
}

extension StubURLProtocolSuites {
    @Suite("ADHSyncAPI.stream (URLProtocol)")
    struct ADHSyncStreamTests {

        private func makeAPI() -> ADHSyncAPI {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [StubURLProtocol.self]
            return ADHSyncAPI(
                credentials: InMemoryCredentialStore(Credentials(token: "tok-sync", kind: .jwt)),
                session: URLSession(configuration: configuration)
            )
        }

        @Test("stream hits /sync/stream with deviceId, SSE accept and bearer; yields signals")
        func requestShapeAndSignals() async throws {
            let body = Data(": open\n\nevent: stale\ndata: {}\n\n".utf8)
            StubURLProtocol.install { _ in
                StubURLProtocol.Stub(statusCode: 200, headers: ["Content-Type": "text/event-stream"], body: body)
            }
            defer { StubURLProtocol.reset() }
            var signals: [SyncStreamSignal] = []
            for try await signal in makeAPI().stream(deviceId: "dev-1") { signals.append(signal) }
            #expect(signals == [.stale])
            let request = try #require(StubURLProtocol.capturedRequests.last)
            let url = try #require(request.url)
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            #expect(components.path == "/sync/stream")
            #expect(components.queryItems?.contains(URLQueryItem(name: "deviceId", value: "dev-1")) == true)
            #expect(request.value(forHTTPHeaderField: "Accept") == "text/event-stream")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer tok-sync")
        }

        @Test("401 -> .unauthorized, 400 -> .http(400)")
        func statusMapping() async throws {
            for (status, expected) in [(401, ADHSyncAPI.Failure.unauthorized), (400, .http(400))] {
                StubURLProtocol.install { _ in StubURLProtocol.Stub(statusCode: status) }
                defer { StubURLProtocol.reset() }
                await #expect(throws: expected) {
                    for try await _ in makeAPI().stream(deviceId: nil) {}
                }
            }
        }
    }
}
