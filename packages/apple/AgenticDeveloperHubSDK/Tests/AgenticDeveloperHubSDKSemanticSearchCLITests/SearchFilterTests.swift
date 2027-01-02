import AgenticDeveloperHubSDKSemanticSearchCLI
import Foundation
import Testing

/// `where` and `range`, on three documents that each match the query's text.
struct SearchFilterTests {
    private static let first = ["team": "a", "day": "2026-03-05"]
    private static let undated = ["team": "b", "day": ""]
    private static let second = ["team": "b", "day": "2026-04-01"]

    private let database: SearchDatabase

    init() async throws {
        database = try SearchDatabase()
        try await database.indexed([
            line("D1", "", "alpha beta", entries: [Self.first, Self.undated]),
            line("D2", "", "alpha beta", entries: [Self.second]),
            line("D3", "", "alpha beta", entries: [])
        ])
    }

    @Test func withNoConditionEveryDocumentIsAHitWithAllItsEntries() async throws {
        #expect(try await entries([:]) == ["D1": [Self.first, Self.undated], "D2": [Self.second], "D3": []])
    }

    @Test func whereWithOneValue() async throws {
        #expect(try await entries(["where": ["team": ["a"]]]) == ["D1": [Self.first]])
        #expect(try await entries(["where": ["team": ["b"]]]) == ["D1": [Self.undated], "D2": [Self.second]])
    }

    @Test func whereWithTwoValues() async throws {
        #expect(try await entries(["where": ["team": ["a", "b"]]])
            == ["D1": [Self.first, Self.undated], "D2": [Self.second]])
    }

    @Test func twoEntriesDoNotPassTogether() async throws {
        #expect(try await entries(["where": ["team": ["a"]], "range": ["day": ["from": "2026-04"]]]) == [:])
        #expect(try await entries(["where": ["team": ["a"], "day": ["2026-04-01"]]]) == [:])
        #expect(try await entries(["where": ["team": ["a"], "day": ["2026-03-05"]]]) == ["D1": [Self.first]])
        #expect(try await entries(["where": ["team": ["a"], "day": [""]]]) == [:])
    }

    @Test func whereAndRangeTogether() async throws {
        #expect(try await entries(["where": ["team": ["b"]], "range": ["day": ["from": "2026-04"]]])
            == ["D1": [Self.undated], "D2": [Self.second]])
    }

    @Test func aValueIsCutToTheLengthOfTheBound() async throws {
        #expect(try await entries(["range": ["day": ["to": "2026-03"]]]) == ["D1": [Self.first, Self.undated]])
        #expect(try await entries(["range": ["day": ["from": "2026-03", "to": "2026-03"]]])
            == ["D1": [Self.first, Self.undated]])
    }

    @Test func aRangeWithNoValueInItLeavesOnlyTheEmptyOnes() async throws {
        #expect(try await entries(["range": ["day": ["from": "2026-04", "to": "2026-03"]]]) == ["D1": [Self.undated]])
    }

    @Test func anEntryWithoutTheFieldPassesARange() async throws {
        try await database.indexed([line("D4", "", "alpha", entries: [["team": "c"], ["day": "2020"]])])
        #expect(try await entries(["range": ["day": ["from": "2026-04"]]]) == ["D4": [["team": "c"]]])
        #expect(try await entries(["range": ["day": ["to": "2019"]]]) == ["D4": [["team": "c"]]])
    }

    @Test func aValueShorterThanTheBoundIsComparedAsItIs() async throws {
        try await database.indexed([line("D4", "", "alpha", entries: [["day": "2026"]])])
        #expect(try await entries(["range": ["day": ["from": "2026-04"]]]) == [:])
        #expect(try await entries(["range": ["day": ["to": "2026-04"]]]) == ["D4": [["day": "2026"]]])
    }

    @Test func whatDoesNotNarrow() async throws {
        let all = try await entries([:])
        let conditions: [[String: Any]] = [
            ["where": ["team": [String]()]], ["where": [String: Any]()], ["range": [String: Any]()],
            ["range": ["day": [String: Any]()]], ["range": ["day": ["from": "", "to": ""]]]
        ]
        for condition in conditions {
            #expect(try await entries(condition) == all, "\(condition)")
        }
        #expect(try await entries(["where": ["team": ["a"], "day": [String]()]]) == ["D1": [Self.first]])
    }

    @Test func aFieldNoEntryHas() async throws {
        #expect(try await entries(["where": ["city": ["a"]]]) == [:])
        #expect(try await entries(["where": ["city": [""]]]) == [:])
    }

    @Test func anEmptyStringInTheListIsAnEmptyValue() async throws {
        #expect(try await entries(["where": ["day": [""]]]) == ["D1": [Self.undated]])
    }

    @Test(arguments: ["keyword", "semantic", "combined"])
    func everyModeFiltersEachOfItsLists(mode: String) async throws {
        #expect(try await entries(["mode": mode, "terms": ["beta", "alpha"], "where": ["team": ["a"]]])
            == ["D1": [Self.first]])
    }

    @Test func aDocumentOnlyATermFindsIsFilteredToo() async throws {
        try await database.indexed([
            line("in", "", "gamma", entries: [["team": "a"]]), line("out", "", "gamma", entries: [["team": "b"]])
        ])
        // Without vectors the semantic list is empty, so only the term's list has a document.
        try database.execute("DELETE FROM semantic_vectors")
        let combined: [String: Any] = ["mode": "combined", "terms": ["gamma"]]
        #expect(try await entries(combined) == ["in": [["team": "a"]], "out": [["team": "b"]]])
        #expect(try await entries(combined.merging(["where": ["team": ["a"]]]) { $1 }) == ["in": [["team": "a"]]])
    }

    @Test(arguments: ["keyword", "semantic", "combined"])
    func theLimitAppliesAfterTheFilter(mode: String) async throws {
        // `last` is the longest text, so it ranks below every other document.
        let others = (1...40).map { line("d\($0)", "", "alpha", entries: [["team": "b"]]) }
        let last = line("last", "", "alpha and many other words that are not asked for", entries: [["team": "a"]])
        try await database.indexed(others + [last])
        #expect(try await entries(["mode": mode, "limit": 1, "where": ["team": ["a"]]]) == ["last": [["team": "a"]]])
    }

    @Test func aRepeatedEntryIsCarriedTwiceAndTheOrderIsTheIndexedOne() async throws {
        let list = [["n": "b"], ["n": "a"], ["n": "b"], ["n": "c"]]
        try await database.indexed([line("D4", "", "alpha", entries: list)])
        #expect(try await entries(["where": ["n": ["a", "b"]]]) == ["D4": [["n": "b"], ["n": "a"], ["n": "b"]]])
    }

    @Test func indexingAgainReplacesWhatIsFilteredOn() async throws {
        try await database.indexed([line("D1", "", "alpha beta", entries: [["team": "z"]]), line("D2", "", nil)])
        #expect(try await entries(["where": ["team": ["a", "b"]]]) == [:])
        #expect(try await entries([:]) == ["D1": [["team": "z"]], "D2": []])
    }

    @Test func namesAndValuesAreComparedByTheirBytes() async throws {
        let texts = [
            "caf\u{E9}", "cafe\u{301}", "cafe", "CAFE", "\u{FF11}", "1", "a%", "a_", "ab", "a\\b", "a\"b", "a'b",
            "' OR 1=1 --", "$.x", "a\u{0}b", "a", "a\u{0}c", "line\nbreak", "\u{1F600}"
        ]
        try await database.indexed(texts.enumerated().map { line("d\($0)", "", "alpha", entries: [[$1: $1]]) })
        for text in texts {
            let conditions: [[String: Any]] = [
                ["where": [text: [text]]],
                ["where": [text: [text, "another"]], "range": [text: ["from": text, "to": text]]]
            ]
            for condition in conditions {
                let result = try await database.result(query("alpha", condition.merging(Self.keyword) { $1 }))
                #expect(result.hits.map { $0.entries.map(Self.bytes) } == [[Self.bytes([text: text])]], "\(text)")
            }
        }
    }

    @Test func aListOfManyValues() async throws {
        let values = (1...40_000).map { "v\($0)" } + ["a"]
        #expect(try await entries(["where": ["team": values]]) == ["D1": [Self.first]])
    }

    /// The filter that picks the documents and the one that picks the entries
    /// of a hit, held to one plain reading of the rules on generated input.
    @Test func generatedConditionsPickWhatTheRulesSay() async throws {
        var random = SmallGenerator()
        let documents = (0..<60).map { _ in (0..<Int.random(in: 0...3, using: &random)).map { _ in random.entry() } }
        try await database.indexed(documents.enumerated().map { line("d\($0)", "", "alpha", entries: $1) })
        let conditions = (0..<150).map { _ in random.conditions() }
        let results = try await database.results(conditions.enumerated().map { number, condition in
            query("alpha", id: "\(number)", ["where": condition.lists, "range": condition.ranges, "limit": 200]
                .merging(Self.keyword) { $1 })
        })
        for (condition, result) in zip(conditions, results) {
            var expected: [String: [[Data: Data]]] = [:]
            for (number, entries) in documents.enumerated() {
                let passing = entries.filter(condition.pass)
                if !passing.isEmpty || !condition.narrow { expected["d\(number)"] = passing.map(Self.bytes) }
            }
            let found = Dictionary(uniqueKeysWithValues: result.hits.map { ($0.document, $0.entries.map(Self.bytes)) })
            #expect(found == expected, "\(condition)")
        }
    }

    // MARK: - Asking

    private static var keyword: [String: Any] { ["mode": "keyword"] }

    /// The entries of each document that `alpha` finds under `condition`.
    private func entries(_ condition: [String: Any]) async throws -> [String: [[String: String]]] {
        let hits = try await database.result(query("alpha", Self.keyword.merging(condition) { $1 })).hits
        return Dictionary(uniqueKeysWithValues: hits.map { ($0.document, $0.entries) })
    }

    /// An entry by its bytes: as strings, both Unicode forms would be equal.
    private static func bytes(_ entry: [String: String]) -> [Data: Data] {
        Dictionary(uniqueKeysWithValues: entry.map { (Data($0.utf8), Data($1.utf8)) })
    }
}

/// The rules for an entry, read entry by entry in Swift.
private struct Conditions {
    let lists: [String: [String]]
    let ranges: [String: [String: String]]

    var narrow: Bool {
        lists.values.contains { !$0.isEmpty } || ranges.values.contains { $0.values.contains { !$0.isEmpty } }
    }

    func pass(_ entry: [String: String]) -> Bool {
        lists.allSatisfy { field, values in
            values.isEmpty || value(field, of: entry).map { held in values.contains { Self.same($0, held) } } ?? false
        } && ranges.allSatisfy { field, bounds in
            guard let held = value(field, of: entry), !held.isEmpty else { return true }
            let first = Array((bounds["from"] ?? "").utf8)
            let last = Array((bounds["to"] ?? "").utf8)
            return !held.utf8.prefix(first.count).lexicographicallyPrecedes(first)
                && !last.lexicographicallyPrecedes(held.utf8.prefix(last.count))
        }
    }

    private func value(_ field: String, of entry: [String: String]) -> String? {
        entry.first { Self.same($0.key, field) }?.value
    }

    private static func same(_ one: String, _ other: String) -> Bool {
        one.utf8.elementsEqual(other.utf8)
    }
}

/// Makes entries and conditions from few names and values, so that they often
/// meet. SplitMix64 from a fixed seed: a failure comes back on the next run.
private struct SmallGenerator: RandomNumberGenerator {
    private static let values = [
        "", "a", "ab", "b", "A", "\u{E9}", "e\u{301}", "e", "a\u{0}", "a\u{0}b", "\u{1F600}", "\u{FFFD}"
    ]
    private var state: UInt64 = 42

    mutating func entry() -> [String: String] {
        var entry: [String: String] = [:]
        for field in fields() { entry[field] = value() }
        return entry
    }

    mutating func conditions() -> Conditions {
        var lists: [String: [String]] = [:]
        for field in fields() { lists[field] = (0..<Int.random(in: 0...3, using: &self)).map { _ in value() } }
        var ranges: [String: [String: String]] = [:]
        for field in fields() { ranges[field] = ["from": value(), "to": value()] }
        return Conditions(lists: lists, ranges: ranges)
    }

    /// Some of three names. The last has two Unicode forms, which one object
    /// cannot both hold.
    private mutating func fields() -> [String] {
        ["f", "g", Bool.random(using: &self) ? "caf\u{E9}" : "cafe\u{301}"]
            .filter { _ in Int.random(in: 0...2, using: &self) == 0 }
    }

    private mutating func value() -> String {
        Self.values[Int.random(in: 0..<Self.values.count, using: &self)]
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
