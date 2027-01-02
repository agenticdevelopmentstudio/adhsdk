import AgenticDeveloperHubSDKSemanticSearchCLI
import Foundation
import Testing

/// `search`: the modes, the order, the limit and the shape of the answer.
struct SearchTests {
    private let database: SearchDatabase

    init() throws {
        database = try SearchDatabase()
    }

    // MARK: - Keyword

    @Test(arguments: [true, false])
    func aKeywordQueryFindsTheDocumentsWithEveryWord(model: Bool) async throws {
        try await database.indexed([line("both", "", "alpha beta"), line("one", "", "alpha")])
        let result = try await database.result(query("beta alpha", ["mode": "keyword"]), model: model)
        #expect(result.documents == ["both"])
        #expect(result.hits[0].similarity == nil)
    }

    @Test func aKeywordQueryCountsTheTitle() async throws {
        try await database.indexed([line("a", "Alpha", "beta"), line("b", "Other", "beta")])
        #expect(try await database.result(query("alpha beta", ["mode": "keyword"])).documents == ["a"])
    }

    @Test func aKeywordBatchNeverLoadsTheModel() async throws {
        try await database.indexed([line("a", "", "alpha")])
        let counter = LoadCounter()
        let lines = [query("alpha", id: "1", ["mode": "keyword"]), query("beta", id: "2", ["mode": "keyword"])]
        #expect(try await database.results(lines, makeEmbedder: counter.makeEmbedder).count == 2)
        #expect(counter.loads == 0)
    }

    @Test(arguments: [
        "sync-engine", "\"rewrite", "a:b", "(x", "foo*", "sync AND engine", "NOT", "NEAR(a b)", "^a", "-a", "a\"b",
        "sync;", "\"", "***", "- ...", "sync\u{0}engine", "sync\u{0}"
    ])
    func punctuationDoesNotFailAKeywordSearch(text: String) async throws {
        try await database.indexed([line("a", "", "sync engine rewrite a b x foo")])
        for mode in ["keyword", "combined"] {
            _ = try await database.result(query(text, ["mode": mode, "terms": [text]]))
        }
    }

    @Test func punctuationStandsBetweenWords() async throws {
        try await database.indexed([line("a", "", "the sync engine"), line("b", "", "the sync")])
        for text in ["sync-engine", "(engine)", "sync\u{0}engine"] {
            #expect(try await database.result(query(text, ["mode": "keyword"])).documents == ["a"], "\(text)")
        }
        #expect(try await database.result(query("***", ["mode": "keyword"])).hits.isEmpty)
    }

    @Test func anAccentIsFoundInBothUnicodeForms() async throws {
        try await database.indexed([
            line("composed", "", "caf\u{E9} \u{2615}"), line("decomposed", "", "cafe\u{301} \u{2615}")
        ])
        for text in ["caf\u{E9}", "cafe\u{301}", "CAF\u{C9} \u{2615}"] {
            let found = try await database.result(query(text, ["mode": "keyword"])).documents
            #expect(found.sorted() == ["composed", "decomposed"], "\(text)")
        }
    }

    // MARK: - Semantic and combined

    @Test func aSemanticQueryRanksBySimilarity() async throws {
        try await database.indexed([
            line("far", "", "a boat on the water"), line("near", "", "the automobile"),
            line("middle", "", "the automobile on the water")
        ])
        let hits = try await database.result(query("the car", ["mode": "semantic"])).hits
        #expect(hits.map(\.document) == ["near", "middle", "far"])
        let similarities = try hits.map { try #require($0.similarity) }
        #expect(similarities == similarities.sorted(by: >))
        #expect(similarities[0] > 0.99)
    }

    @Test(arguments: [false, true])
    func aQueryIsCombinedWhenItHasNoMode(named: Bool) async throws {
        // `fused` is in every list, `meaning` only in the semantic one, and
        // `term` leads the list of the second term alone.
        try await database.indexed([
            line("meaning", "", "automobile"), line("term", "", "harbour"), line("fused", "", "car harbour harvest")
        ])
        let more: [String: Any] = ["terms": ["harvest", "harbour"]].merging(named ? ["mode": "combined"] : [:]) { $1 }
        let result = try await database.result(query("car", more))
        #expect(result.documents.first == "fused")
        #expect(result.documents.sorted() == ["fused", "meaning", "term"])
        #expect(result.hits.first?.similarity != nil)
    }

    @Test func aDocumentOnlyATermFindsIsAKeywordHit() async throws {
        // Without vectors the semantic list is empty, so each hit shows its list.
        try await database.indexed([line("a", "", "alpha"), line("b", "", "beta"), line("c", "", "gamma")])
        try database.execute("DELETE FROM semantic_vectors")
        let without = try await database.result(query("alpha"))
        #expect(without.documents == ["a"])
        let with = try await database.result(query("alpha", ["terms": ["beta", "", "beta"]]))
        #expect(with.documents == ["b", "a"])
        #expect(with.hits.allSatisfy { $0.similarity == nil })
        #expect(try await database.result(query("alpha", ["terms": [String]()])) == without)
    }

    @Test func onlyACombinedQueryReadsItsTerms() async throws {
        try await database.indexed([line("a", "", "alpha"), line("b", "", "beta")])
        #expect(try await database.result(query("alpha", ["mode": "keyword", "terms": ["beta"]])).documents == ["a"])
    }

    @Test func oneRunLoadsTheModelOnceAndAnswersInOrder() async throws {
        try await database.indexed([line("a", "", "alpha")])
        let counter = LoadCounter()
        let results = try await database.results([
            query("alpha", id: "z", ["mode": "keyword"]), query("alpha", id: "m", ["mode": "semantic"]),
            query("nothing", id: "b", ["mode": "keyword"]), query("alpha", id: "a")
        ], makeEmbedder: counter.makeEmbedder)
        #expect(results.map(\.id) == ["z", "m", "b", "a"])
        #expect(results.map(\.documents) == [["a"], ["a"], [], ["a"]])
        #expect(counter.loads == 1)
    }

    // MARK: - The limit

    @Test func theLimitBoundsTheHits() async throws {
        try await database.indexed((1...210).map { line("d\($0)", "", "alpha number \($0)") })
        for mode in ["keyword", "semantic", "combined"] {
            let results = try await database.results([
                query("alpha", id: "none", ["mode": mode]), query("alpha", id: "1", ["mode": mode, "limit": 1]),
                query("alpha", id: "200", ["mode": mode, "limit": 200])
            ])
            #expect(results.map(\.hits.count) == [10, 1, 200], "\(mode)")
        }
    }

    @Test func fewerDocumentsThanTheLimitAreAllFound() async throws {
        try await database.indexed((1...3).map { line("d\($0)", "", "alpha number \($0)") })
        #expect(try await database.result(query("alpha")).hits.count == 3)
    }

    @Test(arguments: ["keyword", "semantic", "combined"])
    func aDocumentOfManyPassagesIsOneHit(mode: String) async throws {
        let long = (1...2000).map { "alpha word \($0)" }.joined(separator: "\n")
        try await database.indexed([line("long", "", long), line("short", "", "alpha")])
        #expect(try database.rows("semantic_passages").count > 3)
        let documents = try await database.result(
            query("alpha", ["mode": mode, "terms": ["word"], "limit": 50])).documents
        #expect(documents.sorted() == ["long", "short"])
    }

    @Test(arguments: ["keyword", "semantic", "combined"])
    func twoIDsThatDifferOnlyInUnicodeFormAreTwoDocuments(mode: String) async throws {
        let ids = ["caf\u{E9}", "cafe\u{301}"]
        try await database.indexed(ids.map { line($0, "", "alpha") })
        let found = try await database.result(query("alpha", ["mode": mode, "terms": ["alpha"]])).documents
        #expect(Set(found.map { Data($0.utf8) }) == Set(ids.map { Data($0.utf8) }))
    }

    // MARK: - The shape

    @Test func aHitHasItsFiveKeys() async throws {
        try await database.indexed([
            line("a", "T", "# One\n\nfirst\n\n# Two\n\nsecond", entries: [["n": "1"], ["n": "0"]])
        ])
        let keyword = await database.search([query("second", ["mode": "keyword"])])
        let held = try #require(try database.rows("semantic_passages").last)
        let chunk: Int = held["chunk_index"]
        let content: String = held["content"]
        #expect(chunk == 1)
        #expect(keyword.output == [
            #"{"hits":[{"chunk":1,"content":\#(quoted(content)),"document_id":"a","entries":[{"n":"1"},{"n":"0"}],"#
                + #""similarity":null}],"id":"q"}"#
        ])
        let semantic = try await database.result(query("second", ["mode": "semantic"]))
        #expect(semantic.hits[0].similarity != nil)
        #expect(semantic.hits[0].content == content)
    }

    @Test func aQueryThatMatchesNothingStillHasItsLine() async throws {
        try await database.indexed([line("a", "", "alpha")])
        #expect(await database.search([query("beta", ["mode": "keyword"])]).output == [#"{"hits":[],"id":"q"}"#])
    }

    @Test func noQueryIsNoLine() async throws {
        try await database.indexed([line("a", "", "alpha")])
        let counter = LoadCounter()
        #expect(try await database.results([], makeEmbedder: counter.makeEmbedder).isEmpty)
        #expect(counter.loads == 0)
    }

    @Test func aSearchChangesNothing() async throws {
        try await database.indexed([line("a", "", "alpha", entries: [["n": "1"]])])
        let before = try database.state()
        _ = try await database.results([query("alpha"), query("alpha", id: "2", ["where": ["n": ["1"]]])])
        #expect(try database.state() == before)
    }

    @Test func aSearchDoesNotWaitForAnotherWriter() async throws {
        try await database.indexed([line("a", "", "alpha", entries: [["n": "1"]])])
        let run = try await database.whileAnotherConnectionWrites {
            await database.search([query("alpha"), query("alpha", id: "2", ["where": ["n": ["1"]]])])
        }
        #expect(run.status == .success, "\(run.errorOutput)")
        #expect(run.output.count == 2)
    }

    private func quoted(_ text: String) -> String {
        String(json(["t": text]).dropFirst(#"{"t":"#.count).dropLast())
    }
}
