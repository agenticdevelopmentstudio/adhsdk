import Foundation
import Testing
import XCTest

// Waiting for work a change queued on the main queue (`receive(on:
// DispatchQueue.main)`, a next-turn `DispatchQueue.main.async`), every round
// of which ends once a marker queued behind that work has run.
//
// A fixed wait (`RunLoop.main.run(until: now + 0.05)`, `Task.sleep(50 ms)`)
// only works while the machine is idle: with the suite running in parallel,
// 50 ms can pass before the delivery, and the assertion after it sees the old
// value. The main queue is FIFO, so a marker queued after the change runs only
// once the change has been delivered. Each round queues a fresh marker, so a
// delivery that hops the main queue again is drained by the next round. Both
// also serve "nothing changed" checks: once they return, anything the change
// was going to do on the main queue has been done.
//
// Which one to call depends on how the test body runs:
//
// - An `async` test on the main actor (every Swift Testing `@MainActor` test,
//   and an `async` XCTest method of a `@MainActor` case) runs inside a
//   main-queue job, and the main queue never drains re-entrantly: spinning
//   the run loop there does not run the queued block. `drainMainQueue()`
//   suspends instead, which ends the job and lets the queue drain.
// - A synchronous XCTest method is called from XCTest's own run loop, not from
//   a main-queue job, so spinning the run loop does drain the queue:
//   `pumpMainQueueUntilDrained()`.
//
// Each fails the test, rather than returning quietly, if the queue has not
// drained by `timeout`, so a wrong choice cannot pass on stale state.

private final class Marker: @unchecked Sendable { var ran = false }

/// Suspends until every block already queued on the main queue has run,
/// `rounds` times over. For `async` tests on the main actor.
@MainActor
func drainMainQueue(rounds: Int = 3, timeout: Duration = .seconds(10),
                    fileID: String = #fileID, filePath: StaticString = #filePath,
                    line: UInt = #line, column: Int = #column) async {
    let deadline = ContinuousClock.now + timeout
    for _ in 0..<rounds {
        let marker = Marker()
        DispatchQueue.main.async { marker.ran = true }
        while !marker.ran {
            guard ContinuousClock.now < deadline else {
                reportUndrained(timeout, fileID: fileID, filePath: filePath, line: line, column: column)
                return
            }
            try? await Task.sleep(for: .milliseconds(1))
        }
    }
}

/// Runs the main run loop until every block already queued on the main queue
/// has run, `rounds` times over. For synchronous XCTest methods.
@MainActor
func pumpMainQueueUntilDrained(rounds: Int = 3, timeout: TimeInterval = 10,
                               file: StaticString = #filePath, line: UInt = #line) {
    let deadline = Date().addingTimeInterval(timeout)
    for _ in 0..<rounds {
        let marker = Marker()
        DispatchQueue.main.async { marker.ran = true }
        while !marker.ran {
            guard Date() < deadline else {
                XCTFail("the main queue did not drain within \(timeout)s", file: file, line: line)
                return
            }
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
    }
}

/// Fails whichever kind of test is running: an issue in a Swift Testing test,
/// an `XCTFail` in an XCTest one.
private func reportUndrained(_ timeout: Duration, fileID: String, filePath: StaticString,
                             line: UInt, column: Int) {
    let message = "the main queue did not drain within \(timeout)"
    if Test.current != nil {
        Issue.record(Comment(rawValue: message), sourceLocation: SourceLocation(
            fileID: fileID, filePath: "\(filePath)", line: Int(line), column: column))
    } else {
        XCTFail(message, file: filePath, line: line)
    }
}
