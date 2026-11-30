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

    private func read(chunks: [String]) -> [SyncStreamSignal] {
        var reader = SyncStreamReader()
        var out = chunks.flatMap { reader.feed(text: $0) }
        if let last = reader.finish() { out.append(last) }
        return out
    }

    @Test("a line split mid-word across chunks is read whole")
    func splitMidLine() {
        #expect(read(chunks: ["event: st", "ale\n\n"]) == [.stale])
        #expect(read(chunks: ["ev", "ent: re", "ady\ndata: {}", "\n", "\n"]) == [.ready])
    }

    @Test("a CRLF split across chunks is one line break")
    func splitCRLF() {
        #expect(read(chunks: ["event: stale\r", "\ndata: {}\r\n\r", "\n"]) == [.stale])
        // One block whose later `event:` line wins. A phantom blank line at
        // the split would end the block early and yield `.stale` as well.
        #expect(read(chunks: ["event: stale\r", "\nevent: ready\r\n\r\n"]) == [.ready])
    }

    @Test("a signal is returned by the chunk that completes its block")
    func signalFromCompletingChunk() {
        var reader = SyncStreamReader()
        #expect(reader.feed(text: "event: stale\ndata: {}\n") == [])
        #expect(reader.feed(text: "\n") == [.stale])
    }

    @Test("finish feeds a partial last line")
    func finishFeedsPending() {
        #expect(read(chunks: ["event: ready"]) == [.ready])
    }

    @Test("line-at-a-time feed with a stray CR")
    func lineFeed() {
        var reader = SyncStreamReader()
        #expect(reader.feed(line: "event: stale\r") == nil)
        #expect(reader.feed(line: "data: {}") == nil)
        #expect(reader.feed(line: "") == .stale)
    }
}

@Suite("ADHSyncAPI.readSignals")
struct SyncStreamByteReadingTests {

    /// Runs `readSignals` over a byte stream the test feeds by hand, and
    /// passes each signal on as it is yielded.
    private func start() -> (
        input: AsyncThrowingStream<UInt8, Error>.Continuation,
        signals: AsyncThrowingStream<SyncStreamSignal, Error>.AsyncIterator,
        task: Task<Void, Never>
    ) {
        let (bytes, input) = AsyncThrowingStream<UInt8, Error>.makeStream()
        let (signals, output) = AsyncThrowingStream<SyncStreamSignal, Error>.makeStream()
        let task = Task {
            do {
                try await ADHSyncAPI.readSignals(from: bytes) { output.yield($0) }
                output.finish()
            } catch {
                output.finish(throwing: error)
            }
        }
        return (input, signals.makeAsyncIterator(), task)
    }

    private func send(_ text: String, to input: AsyncThrowingStream<UInt8, Error>.Continuation) {
        for byte in Array(text.utf8) { input.yield(byte) }
    }

    @Test("a signal arrives when its block ends, while the stream is still open",
          .timeLimit(.minutes(1)))
    func signalBeforeEnd() async throws {
        var (input, signals, task) = start()
        defer { task.cancel() }
        send(": open\r\n\r\nevent: stale\r\ndata: {}\r\n\r\n", to: input)
        #expect(try await signals.next() == .stale)
        send("event: ready\ndata: {}\n\n", to: input)
        #expect(try await signals.next() == .ready)
        input.finish()
        #expect(try await signals.next() == nil)
    }

    @Test("multi-byte UTF-8 and a final unterminated block survive byte reading")
    func utf8AndTrailingBlock() async throws {
        var (input, signals, task) = start()
        defer { task.cancel() }
        send(": caf\u{00E9} \u{1F600}\n\nevent: ready", to: input)
        input.finish()
        #expect(try await signals.next() == .ready)
        #expect(try await signals.next() == nil)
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
