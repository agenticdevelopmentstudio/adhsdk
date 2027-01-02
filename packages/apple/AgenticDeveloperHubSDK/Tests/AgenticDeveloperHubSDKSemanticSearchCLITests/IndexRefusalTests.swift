import AgenticDeveloperHubSDKSemanticSearchCLI
import Foundation
import Testing

/// Input `index` refuses, and that refusing it changes nothing.
struct IndexRefusalTests {
    private let database: SearchDatabase
    private let good = line("new", "New", "a new text", entries: [["n": "9"]])

    init() throws {
        database = try SearchDatabase()
    }

    @Test(arguments: [
        "not json", "", "   ", "[]", #""text""#, "7", "null", "{", #"{"id":"x","title":"T","content":"c"} more"#
    ])
    func aLineThatIsNotAJSONObject(text: String) async throws {
        try await expectRefused([good, text], atLine: 2)
    }

    @Test(arguments: [
        #"{"title":"T","content":"c"}"#, #"{"id":1,"title":"T","content":"c"}"#,
        #"{"id":null,"title":"T","content":"c"}"#, #"{"id":"x","content":"c"}"#,
        #"{"id":"x","title":1,"content":"c"}"#, #"{"id":"x","title":null,"content":"c"}"#,
        #"{"id":"x","title":"T","content":1}"#, #"{"id":"x","title":"T","content":["c"]}"#
    ])
    func anObjectOfAnotherShape(text: String) async throws {
        try await expectRefused([good, text], atLine: 2)
    }

    @Test func anEmptyID() async throws {
        let reason = try await expectRefused([good, line("", "T", "text")], atLine: 2)
        #expect(reason.contains("id is empty"))
    }

    @Test func twoLinesWithTheSameID() async throws {
        let reason = try await expectRefused([good, line("x", "T", "one"), line("x", "T", "two")], atLine: 3)
        #expect(reason.contains("'x'"))
    }

    @Test(arguments: [#"{"id":"unknown","title":"A"}"#, #"{"content":null,"id":"unknown","title":"A"}"#])
    func noContentForAnIDThatIsNotHeld(text: String) async throws {
        let reason = try await expectRefused([good, text], atLine: 2)
        #expect(reason.contains("'unknown'"))
    }

    @Test(arguments: [#"{"id":"a","title":"Other"}"#, #"{"content":null,"id":"a","title":"Other"}"#])
    func noContentForAnIDHeldUnderAnotherTitle(text: String) async throws {
        let reason = try await expectRefused([good, text], atLine: 2)
        #expect(reason.contains("another title"))
    }

    @Test(arguments: [
        "null", "{}", #""text""#, "1", #"["text"]"#, "[[]]", "[null]", #"[{"n":1}]"#, #"[{"n":null}]"#,
        #"[{"n":["1"]}]"#, #"[{"n":"1"},{"n":{}},{"n":"3"}]"#, #"[{"n":"1"},{"":"2"}]"#
    ])
    func entriesOfAnotherShape(entries: String) async throws {
        try await expectRefused([good, #"{"id":"x","title":"T","content":"c","entries":\#(entries)}"#], atLine: 2)
    }

    // MARK: - An unknown key, a key given twice, and bytes that are not UTF-8

    @Test(arguments: [
        ("entires", #"{"id":"a","title":"A","entires":[{"n":"3"}]}"#),
        ("contnet", #"{"id":"a","title":"A","contnet":"a new text"}"#),
        ("ID", #"{"ID":"y","id":"x","title":"T","content":"c"}"#),
        ("", #"{"":null,"id":"x","title":"T","content":"c"}"#)
    ])
    func aKeyTheProtocolDoesNotName(key: String, text: String) async throws {
        #expect(try await expectRefused([good, text], atLine: 2).contains("unknown key '\(key)'"))
    }

    @Test(arguments: [
        #"[{"caf\u00e9":"1","cafe\u0301":"2"}]"#, "[{\"caf\u{E9}\":\"1\",\"cafe\u{301}\":\"2\"}]",
        "[{\"n\":\"1\"},{\"cafe\u{301}\":\"1\",\"n\":\"2\",\"caf\u{E9}\":\"1\"}]"
    ])
    func bothUnicodeFormsOfAFieldNameInOneEntry(entries: String) async throws {
        let text = #"{"id":"x","title":"T","content":"c","entries":\#(entries)}"#
        #expect(try await expectRefused([good, text], atLine: 2).contains("'caf\u{E9}' twice"))
    }

    @Test(arguments: [
        #"[{"n":"1","n":"2"}]"#, #"[{"n":"1","n":"1"}]"#, #"[{"n":"1","o":"{\"n\":","\u006e" : "2"}]"#,
        #"[{"m":"1"},{"n":"\\","n":"2"}]"#
    ])
    func theSameFieldNameTwiceInOneEntry(entries: String) async throws {
        let text = #"{"id":"x","title":"T","content":"c","entries":\#(entries)}"#
        #expect(try await expectRefused([good, text], atLine: 2).contains("'n' twice"))
    }

    @Test(arguments: [
        ("id", #"{"id":"x","title":"T","content":"c","id":"y"}"#),
        ("content", #"{"id":"x","title":"T","content":"c","content":"d"}"#),
        ("entries", #"{"entries":[{"n":"1"}],"id":"x","title":"T","content":"c","entries":[]}"#)
    ])
    func aKeyOfTheLineGivenTwice(key: String, text: String) async throws {
        #expect(try await expectRefused([good, text], atLine: 2).contains("'\(key)' twice"))
    }

    @Test func bytesThatAreNotUTF8() async throws {
        try await fill()
        let before = try database.state()
        let broken = Data(#"{"id":"x","title":"T","content":"c"#.utf8) + [0xFF] + Data(#""}"#.utf8)
        let wide = try #require(line("x", "T", "text").data(using: .utf16LittleEndian))
        for bad in [broken, wide] {
            let run = await CommandRun(
                ["index", "--db", database.path, "--model", "/the/model"], bytes: [Data(good.utf8), bad],
                makeEmbedder: neverMade)
            #expect(run.status == .badInput)
            #expect(try run.onlyErrorReason() == "line 2: not JSON in UTF-8")
            #expect(try database.state() == before)
        }
    }

    @Test func noModel() async throws {
        try await fill()
        let before = try database.state()
        let run = await CommandRun(["index", "--db", database.path], input: [good], makeEmbedder: neverMade)
        #expect(run.status == .badInput)
        #expect(try run.onlyErrorReason().contains("--model"))
        #expect(try database.state() == before)
    }

    @Test func theFirstBadLineIsNamedWhateverIsWrongWithIt() async throws {
        let notHeld = line("unknown", "T", nil)
        try await expectRefused([good, notHeld, "not json"], atLine: 2)
        try await expectRefused([good, "not json", notHeld], atLine: 2)
        try await expectRefused([good, good, line("", "T", "text"), "not json"], atLine: 2)
    }

    @Test func aBadLineAfterManyGoodOnes() async throws {
        try await expectRefused((1...100).map { line("d\($0)", "D", "text \($0)") } + ["not json"], atLine: 101)
    }

    @Test func aRefusedFirstRunMakesNoDatabase() async throws {
        for lines in [["not json"], [line("a", "A", nil)]] {
            let run = await database.index(lines, makeEmbedder: neverMade)
            #expect(run.status == .badInput)
            #expect(!FileManager.default.fileExists(atPath: database.path))
        }
    }

    // MARK: - Checking

    /// Indexes `lines` over a filled database and checks that they are refused
    /// by the number of the bad line, with no model loaded and nothing
    /// changed; the reason.
    @discardableResult
    private func expectRefused(_ lines: [String], atLine number: Int) async throws -> String {
        try await fill()
        let before = try database.state()
        let run = await database.index(lines, makeEmbedder: neverMade)
        #expect(run.status == .badInput)
        let reason = try run.onlyErrorReason()
        #expect(reason.hasPrefix("line \(number): "), "\(reason)")
        #expect(try database.state() == before)
        return reason
    }

    private func fill() async throws {
        try await database.indexed([
            line("a", "A", "one text", entries: [["n": "1"], ["n": "2"]]), line("b", "B", "another text")
        ])
    }
}
