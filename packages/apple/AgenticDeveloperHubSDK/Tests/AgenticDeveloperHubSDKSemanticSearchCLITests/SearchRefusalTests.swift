import AgenticDeveloperHubSDKSemanticSearch
import AgenticDeveloperHubSDKSemanticSearchCLI
import Foundation
import Testing

/// Queries `search` refuses, and a model it cannot use.
struct SearchRefusalTests {
    private let database: SearchDatabase
    private let good = query("alpha", id: "good", ["mode": "keyword"])

    init() throws {
        database = try SearchDatabase()
    }

    @Test(arguments: [
        "not json", "", "   ", "[]", #""text""#, "7", "null", "{", #"{"id":"x","text":"a"} more"#
    ])
    func aLineThatIsNotAJSONObject(text: String) async throws {
        try await expectRefused([good, text, good], atLine: 2)
    }

    @Test(arguments: [
        #"{"text":"a"}"#, #"{"id":1,"text":"a"}"#, #"{"id":null,"text":"a"}"#, #"{"id":"x"}"#, #"{"id":"x","text":1}"#,
        #"{"id":"x","text":null}"#, #"{"id":"x","text":"a","terms":"b"}"#, #"{"id":"x","text":"a","terms":["b",1]}"#,
        #"{"id":"x","text":"a","terms":null}"#
    ])
    func anObjectOfAnotherShape(text: String) async throws {
        try await expectRefused([good, text], atLine: 2)
    }

    @Test(arguments: [#"{"id":"x","text":"a","were":{"team":["a"]}}"#, #"{"id":"x","text":"a","from":"2026"}"#])
    func anUnknownKey(text: String) async throws {
        #expect(try await expectRefused([good, text], atLine: 2).contains("unknown key"))
    }

    @Test func anEmptyID() async throws {
        #expect(try await expectRefused([good, query("a", id: "")], atLine: 2).contains("id is empty"))
    }

    @Test func twoQueriesWithTheSameID() async throws {
        let between = (1...5).map { query("a", id: "q\($0)") }
        let reason = try await expectRefused([query("a", id: "x")] + between + [query("b", id: "x")], atLine: 7)
        #expect(reason.contains("'x'"))
    }

    @Test func idsThatDifferOnlyInCaseOrUnicodeFormAreDifferent() async throws {
        let ids = ["caf\u{E9}", "cafe\u{301}", "x", "X"]
        let results = try await database.results(ids.map { query("a", id: $0, ["mode": "keyword"]) })
        #expect(results.map { Data($0.id.utf8) } == ids.map { Data($0.utf8) })
    }

    @Test(arguments: ["", " ", " \t\r\n\u{A0}", "\u{0}"])
    func aBlankText(text: String) async throws {
        #expect(try await expectRefused([good, query(text, id: "x")], atLine: 2).contains("text is blank"))
    }

    @Test(arguments: [#""fuzzy""#, #""Keyword""#, #""""#, #"" keyword""#, "null", "1"])
    func anotherMode(mode: String) async throws {
        try await expectRefused([good, #"{"id":"x","text":"a","mode":\#(mode)}"#], atLine: 2)
    }

    @Test(arguments: ["0", "-1", "201", "1.5", #""10""#, "null", "true", "99999999999999999999999"])
    func aLimitOutOfBounds(limit: String) async throws {
        try await expectRefused([good, #"{"id":"x","text":"a","limit":\#(limit)}"#], atLine: 2)
    }

    @Test(arguments: [
        "null", "[]", #""team""#, #"{"team":"a"}"#, #"{"team":null}"#, #"{"team":{"a":"b"}}"#, #"{"team":["a",1]}"#,
        #"{"team":[null]}"#, #"{"team":[["a"]]}"#, #"{"":["a"]}"#
    ])
    func aWhereOfAnotherShape(lists: String) async throws {
        try await expectRefused([good, #"{"id":"x","text":"a","where":\#(lists)}"#], atLine: 2)
    }

    @Test(arguments: [
        "null", "[]", #""day""#, #"{"day":"2026"}"#, #"{"day":["2026"]}"#, #"{"day":null}"#, #"{"day":{"gte":"2026"}}"#,
        #"{"day":{"from":"2026","until":"2027"}}"#, #"{"day":{"from":2026}}"#, #"{"day":{"from":null}}"#,
        #"{"day":{"to":["2026"]}}"#, #"{"":{"from":"2026"}}"#
    ])
    func aRangeOfAnotherShape(ranges: String) async throws {
        try await expectRefused([good, #"{"id":"x","text":"a","range":\#(ranges)}"#], atLine: 2)
    }

    @Test(arguments: [
        ("where", #"{"id":"x","text":"a","where":{"n":["1"]},"where":{}}"#),
        ("n", #"{"id":"x","text":"a","where":{"n":["1"],"n":["2"]}}"#),
        ("caf\u{E9}", #"{"id":"x","text":"a","where":{"caf\u00e9":["1"],"cafe\u0301":["2"]}}"#),
        ("from", #"{"id":"x","text":"a","range":{"n":{"from":"1","from":"2"}}}"#)
    ])
    func aKeyGivenTwice(key: String, text: String) async throws {
        #expect(try await expectRefused([good, text], atLine: 2).contains("'\(key)' twice"))
    }

    @Test func bytesThatAreNotUTF8() async throws {
        let broken = Data(#"{"id":"x","text":"a"#.utf8) + [0xFF] + Data(#""}"#.utf8)
        let run = await CommandRun(
            ["search", "--db", database.path, "--model", "/the/model"], bytes: [Data(good.utf8), broken],
            makeEmbedder: Self.neverMade)
        #expect(run.status == .badInput)
        #expect(try run.onlyErrorReason() == "line 2: not JSON in UTF-8")
    }

    // MARK: - The model

    @Test(arguments: ["semantic", "combined", nil])
    func aQueryThatNeedsTheModelWithoutOne(mode: String?) async throws {
        let needs = query("a", id: "x", mode.map { ["mode": $0] } ?? [:])
        let run = await database.search([good, needs], model: false, makeEmbedder: Self.neverMade)
        #expect(run.status == .badInput)
        #expect(try run.onlyErrorReason().contains("--model"))
        #expect(!FileManager.default.fileExists(atPath: database.path))
    }

    @Test(arguments: ["semantic", "combined"])
    func aModelThatDoesNotLoad(mode: String) async throws {
        try await database.indexed([line("a", "", "alpha")])
        let run = await database.search([good, query("alpha", ["mode": mode])], makeEmbedder: { _ in
            throw EmbeddingBundleError.missingFile("model")
        })
        #expect(run.status == .model)
        #expect(try run.onlyErrorReason().contains("/the/model"))
    }

    @Test func aModelThatFailsOnASecondQuery() async throws {
        try await database.indexed([line("a", "", "alpha")])
        let run = await database.search([good, query("alpha", id: "1"), query("alpha", id: "2")], makeEmbedder: { _ in
            HookedEmbedder { number in if number == 2 { throw EmbeddingBundleError.missingFile("model") } }
        })
        #expect(run.status == .model)
        #expect(try run.onlyErrorReason().contains("/the/model"))
    }

    // MARK: - The database

    @Test func aDatabaseThatCannotBeOpened() async throws {
        let run = await CommandRun(["search", "--db", database.path + "/missing/x.db"], input: [good])
        #expect(run.status == .database)
        _ = try run.onlyErrorReason()
    }

    private static let neverMade: SearchCommand.EmbedderFactory = { _ in
        Issue.record("the model was loaded")
        return FakeEmbedder()
    }

    /// Checks that `lines` are refused by the number of the bad one, with no
    /// answer, no model loaded and no database file made; the reason.
    @discardableResult
    private func expectRefused(_ lines: [String], atLine number: Int) async throws -> String {
        let run = await database.search(lines, makeEmbedder: Self.neverMade)
        #expect(run.status == .badInput)
        #expect(!FileManager.default.fileExists(atPath: database.path))
        let reason = try run.onlyErrorReason()
        #expect(reason.hasPrefix("line \(number): "), "\(reason)")
        return reason
    }
}
