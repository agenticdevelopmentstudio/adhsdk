import AgenticDeveloperHubSDKSemanticSearchCLI
import Foundation
import Testing

/// Stdin that cannot be read, which is not the same as stdin that ended.
struct UnreadableInputTests {
    private struct ReadFailure: Error {}

    private let database: SearchDatabase

    init() async throws {
        database = try SearchDatabase()
        try await database.indexed(["a", "b", "c"].map { line($0, "T", "text of \($0)", entries: [["n": $0]]) })
    }

    @Test(arguments: [[], [line("a", "T", nil)], [line("a", "T", nil), line("new", "N", "a new text")]])
    func indexFailsAndRemovesNothing(lines: [String]) async throws {
        try await expectFailure("index", after: lines)
    }

    @Test(arguments: [[], [query("text")], [query("text", ["mode": "keyword"])]])
    func searchFailsAndAnswersNothing(lines: [String]) async throws {
        try await expectFailure("search", after: lines)
    }

    @Test func aBadLineReadBeforeTheFailureIsTheReason() async throws {
        let run = await self.run("index", after: ["not json"])
        #expect(run.status == .badInput)
        #expect(try run.onlyErrorReason().hasPrefix("line 1: "))
    }

    private func expectFailure(_ operation: String, after lines: [String]) async throws {
        let before = try database.state()
        let run = await self.run(operation, after: lines)
        #expect(run.status == .badInput)
        let reason = try run.onlyErrorReason()
        #expect(reason.contains("stdin cannot be read after \(lines.count) lines"), "\(reason)")
        #expect(reason.contains("ReadFailure"), "\(reason)")
        #expect(try database.state() == before)
    }

    private func run(_ operation: String, after lines: [String]) async -> CommandRun {
        await CommandRun(
            [operation, "--db", database.path, "--model", "/the/model"], bytes: lines.map { Data($0.utf8) },
            unreadable: ReadFailure(), makeEmbedder: neverMade)
    }
}
