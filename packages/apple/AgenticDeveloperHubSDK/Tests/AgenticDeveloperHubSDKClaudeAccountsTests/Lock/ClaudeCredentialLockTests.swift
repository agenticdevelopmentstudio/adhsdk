@testable import AgenticDeveloperHubSDKClaudeAccounts
import Foundation
import XCTest

/// The lock is `flock(2)` on one file, so the proof is across real processes:
/// each test drives a child `python3` that takes, probes or waits on the same
/// file. Nothing here touches the real lock under Application Support.
final class ClaudeCredentialLockTests: XCTestCase {
    private var root: URL!
    private let children = ChildRegistry()

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() {
        children.killAll()
        try? FileManager.default.removeItem(at: root)
        root = nil
    }

    private var lockURL: URL { root.appendingPathComponent("credentials.lock") }

    private func holder(_ mode: String = "wait") throws -> PythonChild {
        let child = try PythonChild(script: ChildScripts.holder, arguments: [lockURL.path, mode])
        children.add(child)
        return child
    }

    private func startedHolder(_ mode: String = "wait") async throws -> PythonChild {
        let child = try holder(mode)
        let line = await child.firstLine(timeout: 15)
        XCTAssertEqual(line, "locked", "the child never reported holding the lock")
        return child
    }

    private func probe() async throws -> String {
        try await probeLock(atPath: lockURL.path)
    }

    private func error(from work: () async throws -> Void) async -> Error? {
        do {
            try await work()
            return nil
        } catch {
            return error
        }
    }

    // MARK: - Taking and releasing

    func testFreeLockIsTakenAtOnce() async throws {
        let lock = ClaudeCredentialLock(url: lockURL)
        let started = ContinuousClock.now
        let value = try await lock.withLock(timeout: .seconds(5)) { 42 }
        XCTAssertEqual(value, 42)
        XCTAssertLessThan(ContinuousClock.now - started, .milliseconds(500))
    }

    func testChildProcessHolderBlocksThisProcess() async throws {
        let lock = ClaudeCredentialLock(url: lockURL)
        let child = try await startedHolder()

        let failure = await error { try await lock.withLock(timeout: .milliseconds(300)) {} }
        guard case .timedOut = failure as? ClaudeCredentialLockError else {
            return XCTFail("expected timedOut while a child holds the lock, got \(String(describing: failure))")
        }

        child.closeInput()
        let exited = await child.waitForExit(timeout: 15)
        XCTAssertTrue(exited)
        let value = try await lock.withLock(timeout: .seconds(5)) { "proceeded" }
        XCTAssertEqual(value, "proceeded")
    }

    func testThisProcessBlocksAChildProcess() async throws {
        let lock = ClaudeCredentialLock(url: lockURL)
        let path = lockURL.path
        let during = try await lock.withLock(timeout: .seconds(5)) { try await probeLock(atPath: path) }
        XCTAssertEqual(during, "busy")
        let after = try await probe()
        XCTAssertEqual(after, "free")
    }

    func testWaiterWorkFollowsHolderWrite() async throws {
        let lock = ClaudeCredentialLock(url: lockURL)
        let scratch = root.appendingPathComponent("scratch.txt")
        let child = try await startedHolder("write:" + scratch.path)

        let seen = try await lock.withLock(timeout: .seconds(15)) {
            try? String(contentsOf: scratch, encoding: .utf8)
        }
        XCTAssertEqual(seen?.trimmingCharacters(in: .whitespacesAndNewlines), "child-wrote")
        _ = await child.waitForExit(timeout: 15)
    }

    // MARK: - Failing to take it

    func testDeadlinePassedThrowsTimedOut() async throws {
        let lock = ClaudeCredentialLock(url: lockURL)
        _ = try await startedHolder()

        let failure = await error { try await lock.withLock(timeout: .milliseconds(200)) {} }
        XCTAssertEqual(
            failure as? ClaudeCredentialLockError,
            .timedOut(path: lockURL.path, waited: .milliseconds(200)))
        XCTAssertTrue(failure?.localizedDescription.contains(lockURL.path) ?? false)
    }

    func testTimedOutWaiterNeverRunsItsBody() async throws {
        let lock = ClaudeCredentialLock(url: lockURL)
        _ = try await startedHolder()
        let ran = Flag()

        let failure = await error { try await lock.withLock(timeout: .milliseconds(200)) { ran.set() } }
        XCTAssertNotNil(failure)
        XCTAssertFalse(ran.value)
    }

    func testKilledHolderFreesTheLock() async throws {
        let lock = ClaudeCredentialLock(url: lockURL)
        let child = try await startedHolder()

        child.kill()
        let exited = await child.waitForExit(timeout: 15)
        XCTAssertTrue(exited)
        let value = try await lock.withLock(timeout: .seconds(5)) { "free" }
        XCTAssertEqual(value, "free")
    }

    func testThrowingBodyStillReleases() async throws {
        struct BodyFailure: Error, Equatable {}
        let lock = ClaudeCredentialLock(url: lockURL)

        let failure = await error { try await lock.withLock(timeout: .seconds(5)) { throw BodyFailure() } }
        XCTAssertEqual(failure as? BodyFailure, BodyFailure())

        let value = try await lock.withLock(timeout: .milliseconds(500)) { 7 }
        XCTAssertEqual(value, 7)
        let state = try await probe()
        XCTAssertEqual(state, "free")
    }

    // MARK: - Several waiters

    func testSeveralChildWaitersEachProceedInTurn() async throws {
        let lock = ClaudeCredentialLock(url: lockURL)
        let shared = root.appendingPathComponent("turns.txt")
        let spawned = ChildRegistry()
        let lockPath = lockURL.path
        let sharedPath = shared.path

        try await lock.withLock(timeout: .seconds(5)) {
            for id in 1...3 {
                spawned.add(try PythonChild(script: ChildScripts.waiter, arguments: [lockPath, sharedPath, String(id)]))
            }
            // Let all three reach their blocking flock before this one lets go.
            try await Task.sleep(for: .milliseconds(800))
        }
        defer { spawned.killAll() }
        for child in spawned.snapshot() {
            let exited = await child.waitForExit(timeout: 30)
            XCTAssertTrue(exited)
        }

        let text = try String(contentsOf: shared, encoding: .utf8)
        let turns = text.split(separator: "\n").map { line -> (id: String, start: Double, end: Double) in
            let parts = line.split(separator: " ")
            return (String(parts[0]), Double(parts[1]) ?? 0, Double(parts[2]) ?? 0)
        }
        XCTAssertEqual(turns.count, 3)
        XCTAssertEqual(Set(turns.map(\.id)), ["1", "2", "3"])
        let ordered = turns.sorted { $0.start < $1.start }
        for (earlier, later) in zip(ordered, ordered.dropFirst()) {
            XCTAssertLessThanOrEqual(earlier.end, later.start, "holds of \(earlier.id) and \(later.id) overlap")
        }
    }

    // MARK: - Re-entry and the file itself

    func testNestedWithLockIsReentrant() async throws {
        let lock = ClaudeCredentialLock(url: lockURL)
        let sameFile = ClaudeCredentialLock(url: lockURL)
        let value = try await lock.withLock(timeout: .seconds(5)) {
            let inner = try await lock.withLock(timeout: .milliseconds(100)) { 1 }
            let other = try await sameFile.withLock(timeout: .milliseconds(100)) { 2 }
            return inner + other
        }
        XCTAssertEqual(value, 3)
    }

    func testTaskOutlivingTheHoldTakesTheLockForReal() async throws {
        let lock = ClaudeCredentialLock(url: lockURL)
        let released = Flag()
        // Spawned inside the locked body, so it inherits the task-locals; it
        // waits until the outer hold has ended before it asks for the lock.
        let escaped = try await lock.withLock(timeout: .seconds(5)) {
            Task { () -> String in
                while !released.value { try? await Task.sleep(for: .milliseconds(10)) }
                do {
                    try await lock.withLock(timeout: .milliseconds(300)) {}
                    return "ran without waiting"
                } catch let error as ClaudeCredentialLockError {
                    if case .timedOut = error { return "timedOut" }
                    return "\(error)"
                } catch {
                    return "\(error)"
                }
            }
        }

        // The outer hold is over; another process takes the lock.
        let child = try await startedHolder()
        released.set()
        let outcome = await escaped.value
        XCTAssertEqual(outcome, "timedOut", "a task that outlived the hold must wait for the lock like anyone else")

        child.closeInput()
        _ = await child.waitForExit(timeout: 15)
    }

    func testStructuredChildOfALiveHoldIsReentrant() async throws {
        let lock = ClaudeCredentialLock(url: lockURL)
        let value = try await lock.withLock(timeout: .seconds(5)) {
            try await withThrowingTaskGroup(of: Int.self) { group in
                group.addTask { try await lock.withLock(timeout: .milliseconds(100)) { 5 } }
                return try await group.next() ?? 0
            }
        }
        XCTAssertEqual(value, 5)
    }

    func testMissingDirectoryIsCreated() async throws {
        let nested = root.appendingPathComponent("a/b/c", isDirectory: true)
        let lock = ClaudeCredentialLock(url: nested.appendingPathComponent("credentials.lock"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: nested.path))
        let value = try await lock.withLock(timeout: .seconds(5)) { "ok" }
        XCTAssertEqual(value, "ok")
        var isDirectory: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: nested.path, isDirectory: &isDirectory))
        XCTAssertTrue(isDirectory.boolValue)
    }

    func testUnopenableLockThrowsUnavailableNamingIt() async throws {
        let file = root.appendingPathComponent("file.txt")
        try "not a directory".write(to: file, atomically: true, encoding: .utf8)
        let url = file.appendingPathComponent("credentials.lock")
        let lock = ClaudeCredentialLock(url: url)

        let failure = await error { try await lock.withLock(timeout: .milliseconds(200)) {} }
        guard case .unavailable(let path, _) = failure as? ClaudeCredentialLockError else {
            return XCTFail("expected unavailable, got \(String(describing: failure))")
        }
        XCTAssertEqual(path, url.path)
        XCTAssertTrue(failure?.localizedDescription.contains(url.path) ?? false)
    }
}

// MARK: - Child processes

private enum ChildScripts {
    /// Takes the lock (argv[1]), says "locked", then either waits for stdin to
    /// close or a line (`wait`), or writes `child-wrote` to a file after a
    /// beat and lets go (`write:<path>`).
    static let holder = """
    import fcntl, os, signal, sys, time
    signal.alarm(60)
    fd = os.open(sys.argv[1], os.O_RDWR | os.O_CREAT, 0o600)
    fcntl.flock(fd, fcntl.LOCK_EX)
    sys.stdout.write("locked\\n")
    sys.stdout.flush()
    mode = sys.argv[2]
    if mode.startswith("write:"):
        time.sleep(0.5)
        with open(mode[len("write:"):], "w") as f:
            f.write("child-wrote\\n")
    else:
        sys.stdin.readline()
    """

    /// Prints `busy` when the lock is held by someone else, `free` otherwise.
    static let probe = """
    import fcntl, os, sys
    fd = os.open(sys.argv[1], os.O_RDWR | os.O_CREAT, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        print("free")
    except OSError:
        print("busy")
    """

    /// Blocks for the lock, holds it 0.1s and records `id start end`.
    static let waiter = """
    import fcntl, os, signal, sys, time
    signal.alarm(60)
    fd = os.open(sys.argv[1], os.O_RDWR | os.O_CREAT, 0o600)
    fcntl.flock(fd, fcntl.LOCK_EX)
    start = time.time()
    time.sleep(0.1)
    end = time.time()
    with open(sys.argv[2], "a") as f:
        f.write("%s %.6f %.6f\\n" % (sys.argv[3], start, end))
    """
}

private func probeLock(atPath path: String) async throws -> String {
    let child = try PythonChild(script: ChildScripts.probe, arguments: [path])
    defer { child.kill() }
    _ = await child.waitForExit(timeout: 15)
    return child.output.trimmingCharacters(in: .whitespacesAndNewlines)
}

/// A `python3 -c` child with piped stdin and stdout. Waiting is by semaphores
/// off the cooperative pool and always bounded.
private final class PythonChild: @unchecked Sendable {
    private let process = Process()
    private let stdin = Pipe()
    private let stdout = Pipe()
    private let state = NSLock()
    private var buffer = Data()
    private let lineArrived = DispatchSemaphore(value: 0)
    private let exited = DispatchSemaphore(value: 0)
    private let drained = DispatchSemaphore(value: 0)
    private var lineSignalled = false

    init(script: String, arguments: [String]) throws {
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = ["-c", script] + arguments
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [exited] _ in exited.signal() }
        try process.run()
        let reader = stdout.fileHandleForReading
        DispatchQueue.global().async { [self] in
            while true {
                let chunk = reader.availableData
                if chunk.isEmpty { break }
                state.lock()
                buffer.append(chunk)
                let hasLine = buffer.contains(UInt8(ascii: "\n")) && !lineSignalled
                if hasLine { lineSignalled = true }
                state.unlock()
                if hasLine { lineArrived.signal() }
            }
            drained.signal()
        }
    }

    var output: String {
        state.lock()
        defer { state.unlock() }
        return String(bytes: buffer, encoding: .utf8) ?? ""
    }

    /// The first line the child printed, or nil if none came in `timeout` seconds.
    func firstLine(timeout: Double) async -> String? {
        let arrived = await Self.wait(lineArrived, timeout: timeout)
        guard arrived else { return nil }
        return output.split(separator: "\n", maxSplits: 1).first.map(String.init)
    }

    func closeInput() {
        try? stdin.fileHandleForWriting.close()
    }

    func kill() {
        if process.isRunning { Foundation.kill(process.processIdentifier, SIGKILL) }
    }

    /// True once the child has exited and its output is read to the end.
    func waitForExit(timeout: Double) async -> Bool {
        guard await Self.wait(exited, timeout: timeout) else { return false }
        return await Self.wait(drained, timeout: timeout)
    }

    private static func wait(_ semaphore: DispatchSemaphore, timeout: Double) async -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: semaphore.wait(timeout: .now() + timeout) == .success)
            }
        }
    }
}

private final class ChildRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [PythonChild] = []

    func add(_ child: PythonChild) {
        lock.lock()
        all.append(child)
        lock.unlock()
    }

    func snapshot() -> [PythonChild] {
        lock.lock()
        defer { lock.unlock() }
        return all
    }

    func killAll() {
        lock.lock()
        let snapshot = all
        all = []
        lock.unlock()
        snapshot.forEach { $0.kill() }
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var raised = false

    var value: Bool {
        lock.lock()
        defer { lock.unlock() }
        return raised
    }

    func set() {
        lock.lock()
        raised = true
        lock.unlock()
    }
}
