import Foundation

/// One running sample app, launched from its built bundle with the test
/// probe on (`SAMPLE_SUITE_PROBE=1`, see `SampleSuiteProbe`) and driven over
/// its standard input and output. Launched as a plain child process, never
/// through Launch Services, and with activation prohibited by the probe, so
/// it never comes forward.
final class SampleSuiteProcess: @unchecked Sendable {

    let name: String
    let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let lock = NSLock()
    private var lines: [String] = []
    private var partial = ""

    /// Starts the executable of `app` (a `.app` bundle) under `testHome`,
    /// with `environment` added to its environment and `arguments` passed.
    /// The quiet presentation switch is always on, so a helper it launches
    /// is launched quietly too.
    init(app: URL, testHome: URL, environment extra: [String: String] = [:], arguments: [String] = []) throws {
        name = app.deletingPathExtension().lastPathComponent
        process.executableURL = app.appendingPathComponent("Contents/MacOS/\(name)")
        var environment = ProcessInfo.processInfo.environment
        environment["APP_TEST_HOME"] = testHome.path
        environment["SAMPLE_SUITE_PROBE"] = "1"
        environment.merge(extra) { _, new in new }
        process.environment = environment
        process.arguments = ["-QuietWindowPresentation", "YES"] + arguments
        process.standardInput = input
        process.standardOutput = output
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            self?.append(handle.availableData)
        }
        try process.run()
    }

    var pid: Int32 { process.processIdentifier }
    var isRunning: Bool { process.isRunning }

    /// Sends one probe command (`set <key> <value>`, `get <key>`).
    func send(_ command: String) {
        input.fileHandleForWriting.write(Data((command + "\n").utf8))
    }

    /// The first output line after `index` that starts with `prefix`, waiting
    /// at most `timeout` seconds; nil when none arrived in time.
    func waitForLine(startingWith prefix: String, after index: Int = 0, timeout: TimeInterval) -> String? {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            let found = lock.withLock { lines.dropFirst(index).first { $0.hasPrefix(prefix) } }
            if let found { return found }
            Thread.sleep(forTimeInterval: 0.02)
        } while Date() < deadline
        return nil
    }

    /// Sends `command` and waits for the first later line starting with `prefix`.
    func ask(_ command: String, expecting prefix: String, timeout: TimeInterval = 10) -> String? {
        let from = lineCount
        send(command)
        return waitForLine(startingWith: prefix, after: from, timeout: timeout)
    }

    /// Sends `command` and collects the lines up to `end`, `end` excluded.
    func collect(_ command: String, until end: String, timeout: TimeInterval = 10) -> [String] {
        let from = lineCount
        send(command)
        guard waitForLine(startingWith: end, after: from, timeout: timeout) != nil else { return [] }
        return lock.withLock {
            Array(lines.dropFirst(from).prefix { !$0.hasPrefix(end) })
        }
    }

    /// The lines that arrived after `index`, one per line, for a failure
    /// message that says what the process did report.
    func transcript(after index: Int) -> String {
        lock.withLock { lines.dropFirst(index).joined(separator: "\n") }
    }

    /// How many lines have arrived so far, to wait only for later ones.
    var lineCount: Int { lock.withLock { lines.count } }

    /// Ends the process and waits for it to exit.
    func stop() {
        output.fileHandleForReading.readabilityHandler = nil
        if process.isRunning {
            process.terminate()
        }
        process.waitUntilExit()
    }

    private func append(_ data: Data) {
        guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
        lock.withLock {
            partial += text
            while let newline = partial.firstIndex(of: "\n") {
                lines.append(String(partial[..<newline]))
                partial = String(partial[partial.index(after: newline)...])
            }
        }
    }
}
