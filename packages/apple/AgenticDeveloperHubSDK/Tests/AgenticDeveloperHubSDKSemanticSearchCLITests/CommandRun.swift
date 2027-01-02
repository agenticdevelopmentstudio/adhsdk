import AgenticDeveloperHubSDKSemanticSearchCLI
import Foundation
import Testing

/// What one run of the command wrote and returned.
struct CommandRun {
    let status: SearchExitStatus
    let output: [String]
    let errorOutput: [String]

    /// Runs the whole command in this process, with a fake embedder unless
    /// the test gives a factory of its own.
    init(
        _ arguments: [String], input: some Sequence<String> = [],
        makeEmbedder: @escaping SearchCommand.EmbedderFactory = { _ in FakeEmbedder() }
    ) async {
        await self.init(arguments, bytes: input.lazy.map { Data($0.utf8) }, makeEmbedder: makeEmbedder)
    }

    /// The same, with stdin's lines as bytes, which need not be UTF-8. With
    /// `unreadable`, stdin fails with it after those lines instead of ending.
    /// `outputLimit` and `errorLimit` are how many lines stdout and stderr take
    /// before a write to them fails.
    init(
        _ arguments: [String], bytes input: some Sequence<Data>, unreadable: (any Error)? = nil,
        outputLimit: Int = .max, errorLimit: Int = .max,
        makeEmbedder: @escaping SearchCommand.EmbedderFactory
    ) async {
        var lines = input.makeIterator()
        var output: [String] = []
        var errorOutput: [String] = []
        status = await SearchCommand.run(
            arguments: arguments, input: {
                if let line = lines.next() { return line }
                if let unreadable { throw unreadable }
                return nil
            }, program: "a-program", version: "1.2.3",
            output: {
                guard output.count < outputLimit else { throw WriteFailure() }
                output.append($0)
            }, errorOutput: {
                guard errorOutput.count < errorLimit else { throw WriteFailure() }
                errorOutput.append($0)
            }, makeEmbedder: makeEmbedder)
        self.output = output
        self.errorOutput = errorOutput
    }

    /// The one stdout line, as JSON. A null is `NSNull`, a missing key nil.
    func answer() throws -> [String: Any] {
        try #require(output.count == 1)
        return try Self.object(output[0])
    }

    /// The reason of the one error event, after checking that it is the only
    /// thing the run wrote.
    func onlyErrorReason() throws -> String {
        #expect(output.isEmpty)
        try #require(errorOutput.count == 1)
        let event = try Self.object(errorOutput[0])
        #expect(event.keys.sorted() == ["event", "reason"])
        #expect(event["event"] as? String == "error")
        let reason = try #require(event["reason"] as? String)
        #expect(!reason.isEmpty)
        return reason
    }

    /// Every stderr line, as JSON.
    func events() throws -> [[String: Any]] {
        try errorOutput.map(Self.object)
    }

    private static func object(_ line: String) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
    }
}

/// What a stdout or a stderr that takes no more lines throws.
private struct WriteFailure: Error {}

/// Stdin of a run that must not read it: a read is recorded as an issue.
var neverRead: AnyIterator<String> {
    AnyIterator {
        Issue.record("a line of stdin was read")
        return nil
    }
}

/// The model of a run that must not load it: a load is recorded as an issue.
let neverMade: SearchCommand.EmbedderFactory = { _ in
    Issue.record("the model was loaded")
    return FakeEmbedder()
}
