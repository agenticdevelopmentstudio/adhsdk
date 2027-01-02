import AgenticDeveloperHubSDKSemanticSearchCLI
import Foundation
import Testing

/// Stdout and stderr that cannot be written.
struct UnwrittenOutputTests {
    private let database: SearchDatabase

    init() async throws {
        database = try SearchDatabase()
        try await database.indexed([line("a", "A", "one text"), line("b", "B", "another text")])
    }

    // MARK: - Stdout

    @Test(arguments: [
        ("--version", [String]()), ("status", []), ("search", [query("text")]),
        ("index", [line("new", "N", "a new text")])
    ])
    func anAnswerThatCannotBeWrittenExits5(operation: String, lines: [String]) async throws {
        let run = await self.run([operation], lines, outputLimit: 0)
        #expect(run.status == .output)
        #expect(run.status.rawValue == 5)
        #expect(run.output.isEmpty)
        let event = try #require(try run.events().last)
        #expect(event["event"] as? String == "error")
        #expect(try #require(event["reason"] as? String).contains("stdout"))
    }

    @Test func whatIndexCommittedStays() async throws {
        #expect(await run(["index"], [line("new", "N", "a new text")], outputLimit: 0).status == .output)
        #expect(try await database.held().map(\.id) == ["new"])
        #expect(try await database.indexed([line("new", "N", nil)]).pending == 0)
    }

    @Test func anAnswerCutOffPartWayExits5() async throws {
        let run = await self.run(["status", "--ids"], [], outputLimit: 2)
        #expect(run.status == .output)
        #expect(run.output.count == 2)
    }

    // MARK: - Stderr

    @Test func aFailureKeepsItsStatusWithoutItsEvent() async {
        #expect(await run(["status", "--bogus"], [], errorLimit: 0).status == .badInput)
        #expect(await run(["index"], ["not json"], errorLimit: 0).status == .badInput)
        #expect(await run(["status"], [], outputLimit: 0, errorLimit: 0).status == .output)
    }

    @Test(arguments: [0, 1])
    func progressThatCannotBeWrittenDoesNotStopIndex(events: Int) async throws {
        // Seventy documents are two embedding passes.
        let run = await self.run(["index"], (1...70).map { line("d\($0)", "D", "text \($0)") }, errorLimit: events)
        #expect(run.status == .success)
        #expect(run.errorOutput.count == events)
        #expect(try run.answer()["embedded"] as? Int == 70)
    }

    /// Runs `command`, an operation and its own flags, over the database.
    private func run(
        _ command: [String], _ lines: [String], outputLimit: Int = .max, errorLimit: Int = .max
    ) async -> CommandRun {
        await CommandRun(
            command + ["--db", database.path, "--model", "/the/model"], bytes: lines.map { Data($0.utf8) },
            outputLimit: outputLimit, errorLimit: errorLimit, makeEmbedder: { _ in FakeEmbedder() })
    }
}
