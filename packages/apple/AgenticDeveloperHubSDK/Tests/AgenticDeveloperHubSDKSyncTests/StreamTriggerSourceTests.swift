import XCTest
@testable import AgenticDeveloperHubSDKSync

final class StreamTriggerSourceTests: XCTestCase {

    private enum Step: Sendable {
        case signals([SyncStreamWake])   // deliver, then close cleanly
        case fail                        // connect throws
        case hang                        // stay open until cancelled
    }

    private struct Boom: Error {}

    /// Scripted `connect` + recording `sleep`.
    private final class Harness: @unchecked Sendable {
        private let lock = NSLock()
        private var steps: [Step]
        private var connects = 0
        private var sleeps: [Duration] = []
        init(_ steps: [Step]) { self.steps = steps }

        func connect() async throws -> AsyncThrowingStream<SyncStreamWake, Error> {
            let step: Step = lock.withLock {
                connects += 1
                return steps.isEmpty ? .hang : steps.removeFirst()
            }
            switch step {
            case .fail: throw Boom()
            case .signals(let wakes):
                return AsyncThrowingStream { continuation in
                    for wake in wakes { continuation.yield(wake) }
                    continuation.finish()
                }
            case .hang:
                return AsyncThrowingStream { _ in }
            }
        }

        /// Records and returns immediately, except once the script has run
        /// out: then it parks until cancelled so the loop stops spinning.
        func sleep(_ duration: Duration) async throws {
            let exhausted: Bool = lock.withLock {
                sleeps.append(duration)
                return steps.isEmpty
            }
            if exhausted { try await Task.sleep(for: .seconds(3600)) }
        }

        var recordedSleeps: [Duration] { lock.withLock { sleeps } }
        var connectCount: Int { lock.withLock { connects } }
    }

    private func source(_ harness: Harness) -> StreamTriggerSource {
        StreamTriggerSource(
            connect: { try await harness.connect() },
            jitter: { _ in .zero },
            sleep: { try await harness.sleep($0) }
        )
    }

    func testKickPerStale() async {
        let harness = Harness([.signals([.stale, .stale])])
        let source = source(harness)
        var iterator = source.kicks.makeAsyncIterator()
        let first = await iterator.next()
        let second = await iterator.next()
        XCTAssertEqual(first, .remoteChange)
        XCTAssertEqual(second, .remoteChange)
        source.stop()
    }

    func testReconnectsAfterCleanClose() async {
        let harness = Harness([.signals([.stale]), .signals([.stale])])
        let source = source(harness)
        var iterator = source.kicks.makeAsyncIterator()
        _ = await iterator.next()
        _ = await iterator.next() // delivered by the second connection
        XCTAssertEqual(harness.connectCount, 2)
        XCTAssertEqual(harness.recordedSleeps.first, .seconds(1))
        source.stop()
    }

    func testBackoffDoublesToCapAfterErrors() async {
        let harness = Harness(Array(repeating: .fail, count: 9) + [.signals([.stale])])
        let source = source(harness)
        var iterator = source.kicks.makeAsyncIterator()
        _ = await iterator.next()
        let expected: [Duration] = [1, 2, 4, 8, 16, 32, 60, 60, 60].map { .seconds($0) }
        XCTAssertEqual(Array(harness.recordedSleeps.prefix(9)), expected)
        source.stop()
    }

    func testReadyWaitsTenMinutes() async {
        let harness = Harness([.signals([.ready])])
        let source = source(harness)
        for _ in 0..<200 where harness.recordedSleeps.isEmpty {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(harness.recordedSleeps.first, .seconds(600))
        XCTAssertEqual(harness.connectCount, 1)
        source.stop()
    }

    func testStopEndsKicksAndStopsConnecting() async {
        let harness = Harness([.hang])
        let source = source(harness)
        for _ in 0..<200 where harness.connectCount == 0 {
            try? await Task.sleep(for: .milliseconds(10))
        }
        source.stop()
        var iterator = source.kicks.makeAsyncIterator()
        let next = await iterator.next()
        XCTAssertNil(next)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(harness.connectCount, 1)
    }
}
