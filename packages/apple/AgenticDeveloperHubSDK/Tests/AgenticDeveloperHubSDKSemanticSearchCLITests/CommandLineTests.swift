import AgenticDeveloperHubSDKSemanticSearchCLI
import Foundation
import Testing

/// `--version`, and the command lines the command refuses.
struct CommandLineTests {
    private let scratch: ScratchDirectory
    private let database: String

    init() throws {
        scratch = try ScratchDirectory()
        database = scratch.path("search.db")
    }

    @Test(arguments: [["--version"], ["--version", "status", "--bogus"]])
    func versionPrintsTheProgramAndVersionPassedIn(arguments: [String]) async {
        let run = await CommandRun(arguments)
        #expect(run.status == .success)
        #expect(run.output == ["a-program 1.2.3"])
        #expect(run.errorOutput.isEmpty)
    }

    @Test func noOperationIsRefused() async throws {
        try await expectRefused([])
    }

    @Test func anUnknownOperationIsRefused() async throws {
        #expect(try await expectRefused(["reindex", "--db", database]).contains("reindex"))
    }

    @Test func anUnknownFlagIsRefused() async throws {
        #expect(try await expectRefused(["status", "--db", database, "--bogus"]).contains("--bogus"))
    }

    @Test func idsIsAFlagOfStatusAlone() async throws {
        #expect(try await expectRefused(["index", "--db", database, "--model", "m", "--ids"]).contains("--ids"))
        #expect(try await expectRefused(["search", "--db", database, "--model", "m", "--ids"]).contains("--ids"))
    }

    @Test func indexWithNoModelIsRefused() async throws {
        #expect(try await expectRefused(["index", "--db", database]).contains("--model"))
        #expect(try await expectRefused(["index", "--db", database, "--model", ""]).contains("--model"))
    }

    @Test func aMissingDatabaseIsRefused() async throws {
        #expect(try await expectRefused(["index", "--model", "m"]).contains("--db"))
        #expect(try await expectRefused(["search", "--model", "m"]).contains("--db"))
        #expect(try await expectRefused(["status"]).contains("--db"))
        #expect(try await expectRefused(["status", "--model", "m"]).contains("--db"))
    }

    @Test func aFlagWithNoValueIsRefused() async throws {
        #expect(try await expectRefused(["status", "--db"]).contains("--db"))
        #expect(try await expectRefused(["status", "--db", database, "--model"]).contains("--model"))
    }

    @Test func anotherFlagOrNothingIsNotAValue() async throws {
        #expect(try await expectRefused(["status", "--db", "--model", "m"]).contains("--db"))
        #expect(try await expectRefused(["status", "--db", ""]).contains("--db"))
    }

    /// Runs `arguments` and checks that they are refused as bad input before
    /// stdin is read, the model loaded or a database file made; the reason.
    @discardableResult
    private func expectRefused(_ arguments: [String]) async throws -> String {
        let input = AnyIterator<String> {
            Issue.record("a line of stdin was read")
            return nil
        }
        let run = await CommandRun(arguments, input: input, makeEmbedder: { _ in
            Issue.record("the model was loaded")
            return FakeEmbedder()
        })
        #expect(run.status == .badInput)
        #expect(!FileManager.default.fileExists(atPath: database))
        return try run.onlyErrorReason()
    }
}
