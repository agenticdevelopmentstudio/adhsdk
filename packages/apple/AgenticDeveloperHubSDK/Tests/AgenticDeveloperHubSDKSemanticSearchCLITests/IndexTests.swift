import AgenticDeveloperHubSDKSemanticSearchCLI
import Foundation
import Testing

/// What a successful `index` leaves in the database and prints.
struct IndexTests {
    private let database: SearchDatabase

    init() throws {
        database = try SearchDatabase()
    }

    // MARK: - Documents

    @Test func newDocumentsAreStagedEmbeddedAndCounted() async throws {
        let counts = try await database.indexed([line("a", "A", "one text"), line("b", "B", "another text")])
        #expect(counts == IndexCounts(added: 2, removed: 0, unchanged: 0, embedded: 2, pending: 0))
        #expect(try await database.held().map(\.id) == ["a", "b"])
        #expect(try database.rows("semantic_vectors").count == 2)
    }

    @Test func everyPassageOfADocumentIsCountedInEmbedded() async throws {
        let counts = try await database.indexed([line("a", "A", "# One\n\n1\n\n# Two\n\n2\n\n# Three\n\n3")])
        #expect(counts == IndexCounts(added: 1, removed: 0, unchanged: 0, embedded: 3, pending: 0))
        #expect(try database.rows("semantic_passages").count == 3)
    }

    @Test func anUnchangedDocumentIsNotEmbeddedAgain() async throws {
        let lines = [line("a", "A", "one text"), line("b", "B", "another text")]
        try await database.indexed(lines)
        let before = try database.engineTables()
        let embedder = FakeEmbedder()

        let counts = try await database.indexed(lines, makeEmbedder: { _ in embedder })

        #expect(counts == IndexCounts(added: 0, removed: 0, unchanged: 2, embedded: 0, pending: 0))
        #expect(embedder.embedCount == 0)
        #expect(try database.engineTables() == before)
    }

    @Test(arguments: [
        #"{"id":"a","title":"A"}"#,
        #"{"content":null,"id":"a","title":"A"}"#
    ])
    func omittedOrNullContentKeepsTheHeldText(line withoutContent: String) async throws {
        try await database.indexed([line("a", "A", "one text")])
        let before = try database.engineTables()

        let counts = try await database.indexed([withoutContent])

        #expect(counts == IndexCounts(added: 0, removed: 0, unchanged: 1, embedded: 0, pending: 0))
        #expect(try database.engineTables() == before)
    }

    @Test func aChangedTitleStagesTheDocumentAgain() async throws {
        try await database.indexed([line("a", "A", "one text")])
        let counts = try await database.indexed([line("a", "Renamed", "one text")])
        #expect(counts == IndexCounts(added: 1, removed: 0, unchanged: 0, embedded: 1, pending: 0))
        #expect(try await database.held().map(\.title) == ["Renamed"])
        #expect(try database.rows("semantic_passages").map { $0["title"] as String } == ["Renamed"])
    }

    @Test func changedContentReplacesThePassages() async throws {
        try await database.indexed([line("a", "A", "# One\n\nfirst\n\n# Two\n\nsecond")])
        let counts = try await database.indexed([line("a", "A", "a new text")])
        #expect(counts == IndexCounts(added: 1, removed: 0, unchanged: 0, embedded: 1, pending: 0))
        #expect(try database.rows("semantic_passages").map { $0["content"] as String } == ["a new text"])
        #expect(try database.rows("semantic_vectors").count == 1)
    }

    @Test func textMovedFromTheContentToTheTitleIsAChange() async throws {
        // Both make the same source hash, which joins the two with a blank line.
        try await database.indexed([line("a", "A", "b\n\nc")])
        #expect(try await database.indexed([line("a", "A\n\nb", "c")]).added == 1)
        #expect(try await database.held().map(\.title) == ["A\n\nb"])
    }

    @Test(arguments: ["", " \n\t\n "])
    func blankContentIsTextAndIsUnchangedTheNextTime(blank: String) async throws {
        try await database.indexed([line("a", "A", "one text")])
        let first = try await database.indexed([line("a", "A", blank)])
        #expect(first == IndexCounts(added: 1, removed: 0, unchanged: 0, embedded: 0, pending: 0))
        #expect(try database.rows("semantic_passages").isEmpty)
        let second = try await database.indexed([line("a", "A", blank)])
        #expect(second == IndexCounts(added: 0, removed: 0, unchanged: 1, embedded: 0, pending: 0))
    }

    @Test func aDocumentTheInputLacksIsRemovedWithItsEntries() async throws {
        try await database.indexed([
            line("a", "A", "one text", entries: [["team": "red"]]),
            line("b", "B", "another text", entries: [["team": "blue"], ["team": "green"]])
        ])
        let counts = try await database.indexed([line("a", "A", nil, entries: [["team": "red"]])])
        #expect(counts == IndexCounts(added: 0, removed: 1, unchanged: 1, embedded: 0, pending: 0))
        #expect(try await database.held() == [HeldDocument(id: "a", title: "A", entries: [["team": "red"]])])
        #expect(try database.entryCount() == 1)
        #expect(try database.rows("semantic_vectors").count == 1)
    }

    @Test func aRemovedDocumentIndexedAgainHasOnlyItsNewEntries() async throws {
        try await database.indexed([line("a", "A", "one text", entries: [["team": "red"], ["team": "blue"]])])
        try await database.indexed([])
        try await database.indexed([line("a", "A", "one text", entries: [["team": "green"]])])
        #expect(try await database.held().map(\.entries) == [[["team": "green"]]])
    }

    @Test func emptyInputRemovesEveryDocumentAndEntry() async throws {
        // More documents than one write removes.
        try await database.indexed((1...40).map { line("d\($0)", "D", "text \($0)", entries: [["n": "\($0)"]]) })
        let counts = try await database.indexed([])
        #expect(counts == IndexCounts(added: 0, removed: 40, unchanged: 0, embedded: 0, pending: 0))
        #expect(try await database.held().isEmpty)
        #expect(try database.entryCount() == 0)
        #expect(try database.rows("semantic_passages").isEmpty)
    }

    @Test func emptyInputOnANewDatabase() async throws {
        #expect(try await database.indexed([])
            == IndexCounts(added: 0, removed: 0, unchanged: 0, embedded: 0, pending: 0))
    }

    @Test func aMixedRunCountsEachDocumentOnce() async throws {
        try await database.indexed(["same", "retitled", "rewritten", "gone"].map { line($0, "T", "text of \($0)") })
        let counts = try await database.indexed([
            line("same", "T", "text of same"), line("retitled", "New", "text of retitled"),
            line("rewritten", "T", "other text"), line("new", "T", "text of new")
        ])
        #expect(counts == IndexCounts(added: 3, removed: 1, unchanged: 1, embedded: 3, pending: 0))
        #expect(try await database.held().map(\.id) == ["new", "retitled", "rewritten", "same"])
    }

    @Test func aTitleInTheOtherUnicodeFormIsAChangedTitle() async throws {
        try await database.indexed([line("a", "caf\u{E9}", "one text")])
        #expect(try await database.indexed([line("a", "cafe\u{301}", "one text")]).added == 1)
        #expect(try await database.held().map { Data($0.title.utf8) } == [Data("cafe\u{301}".utf8)])
    }

    @Test func idsAreComparedExactly() async throws {
        // The last two differ only in Unicode normalization, which Swift's own comparison ignores.
        let ids = ["a", "A", " a", "caf\u{E9}", "cafe\u{301}"]
        #expect(try await database.indexed(ids.map { line($0, "T", "text") }).added == 5)
        let counts = try await database.indexed(ids.dropLast().map { line($0, "T", nil) })
        #expect(counts == IndexCounts(added: 0, removed: 1, unchanged: 4, embedded: 0, pending: 0))
        let held = Set(try await database.held().map { Data($0.id.utf8) })
        #expect(held == Set(ids.dropLast().map { Data($0.utf8) }))
    }

    // MARK: - Entries

    @Test func theSameFieldNameInTwoEntriesIsKeptInTheFormEachGives() async throws {
        let names = ["caf\u{E9}", "cafe\u{301}", "caf\u{E9}"]
        try await database.indexed([line("a", "A", "one text", entries: names.map { [$0: $0] })])
        let held = try #require(try await database.held().first)
        // As bytes: Swift takes the two forms for equal.
        #expect(held.entries.map { $0.keys.map { Data($0.utf8) } } == names.map { [Data($0.utf8)] })
        #expect(held.entries.map { $0.values.map { Data($0.utf8) } } == names.map { [Data($0.utf8)] })
    }

    @Test func aKeyThatAnotherObjectOrAStringHoldsIsNotARepeatedOne() async throws {
        let text = #"{"id":"a","title":"{\"id\":","content":"\\","x":{"id":"1","y":[{"id":"2"},{"id":"3"}]},"#
            + #""entries":[{"id":"n","n":"id"},{"id":"\""}]}"#
        try await database.indexed([text])
        let held = HeldDocument(id: "a", title: #"{"id":"#, entries: [["id": "n", "n": "id"], ["id": "\""]])
        #expect(try await database.held() == [held])
    }

    @Test func entriesAreTheLinesInItsOrder() async throws {
        let entries = [["ref": "z"], ["ref": "a"], ["ref": "m"], ["ref": "a"]]
        try await database.indexed([line("a", "A", "one text", entries: entries)])
        #expect(try await database.held().map(\.entries) == [entries])
    }

    @Test func anUnchangedDocumentsEntriesAreReplaced() async throws {
        try await database.indexed([line("a", "A", "one text", entries: [["n": "1"], ["n": "2"], ["n": "3"]])])
        for content in ["one text", nil] {
            let entries = [["n": "3"], ["n": content == nil ? "5" : "4"]]
            let counts = try await database.indexed([line("a", "A", content, entries: entries)])
            #expect(counts == IndexCounts(added: 0, removed: 0, unchanged: 1, embedded: 0, pending: 0))
            #expect(try await database.held().map(\.entries) == [entries])
        }
    }

    @Test func aChangedDocumentsEntriesAreReplaced() async throws {
        try await database.indexed([line("a", "A", "one text", entries: [["n": "1"]])])
        try await database.indexed([line("a", "A", "another text", entries: [["n": "2"]])])
        #expect(try await database.held().map(\.entries) == [[["n": "2"]]])
    }

    @Test(arguments: [nil, []] as [[[String: String]]?])
    func noEntriesOrAnEmptyListLeavesNone(entries: [[String: String]]?) async throws {
        try await database.indexed([line("a", "A", "one text", entries: [["n": "1"]])])
        try await database.indexed([line("a", "A", nil, entries: entries)])
        #expect(try await database.held().map(\.entries) == [[]])
        #expect(try database.entryCount() == 0)
    }

    @Test func entriesHaveWhateverFieldsTheCallerNames() async throws {
        let entries = [
            ["team": "red", "due": "2026-01-01"], ["a field \"with\" quotes.and dots": "x"], [:],
            ["empty": "", "na\u{EF}ve \u{2603}": "l\u{ED}nea\nnext \u{2028} \u{0} \"quoted\" \\ /"]
        ]
        try await database.indexed([line("a", "A", "one text", entries: entries)])
        try await database.indexed([line("a", "A", nil, entries: entries + [["never seen": "before"]])])
        #expect(try await database.held().map(\.entries) == [entries + [["never seen": "before"]]])
    }

    // MARK: - Output

    @Test func theSummaryIsOneLineWithItsSixKeys() async throws {
        let run = await database.index([line("a", "A", "one text")])
        let summary = try run.answer()
        #expect(summary.keys.sorted() == ["added", "embedded", "pending", "removed", "seconds", "unchanged"])
        #expect(try #require(summary["seconds"] as? Double) >= 0)
    }

    @Test func aKeyTheProtocolDoesNotNameIsNotRead() async throws {
        let extra = json(["id": "a", "title": "A", "content": "one text", "records": [1, 2]])
        #expect(try await database.indexed([extra]).added == 1)
    }
}
