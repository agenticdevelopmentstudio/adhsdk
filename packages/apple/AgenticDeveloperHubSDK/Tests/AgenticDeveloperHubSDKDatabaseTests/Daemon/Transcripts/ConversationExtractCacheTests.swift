import XCTest
@testable import AgenticDeveloperHubSDKDatabase

final class ConversationExtractCacheTests: XCTestCase {

    private func row(_ id: Int64, _ text: String, role: String = "user", attrs: String = "{}",
                     session: String = "s1", time: Double = 1_000) -> ClaudeMessageRow {
        ClaudeMessageRow(id: id, sessionId: session, role: role, time: time, text: text, attrs: attrs)
    }

    private func lines(_ cache: ConversationExtractCache, _ id: Int64, _ text: String) -> [ConversationExtractor.Line] {
        cache.lines(message: row(id, text))
    }

    func testExtractCacheReturnsWhatTheExtractorReturns() {
        let cache = ConversationExtractCache()

        XCTAssertEqual(lines(cache, 1, "hello there"),
                       ConversationExtractor.extract(role: "user", text: "hello there", attrsJSON: "{}"))
        XCTAssertEqual(lines(cache, 1, "hello there").first?.text, "hello there")
        XCTAssertEqual(cache.lines(message: row(2, "", role: "assistant", attrs: "{not json")), [])
    }

    func testExtractCacheNeverServesAReusedIdAnotherMessagesText() {
        let cache = ConversationExtractCache()
        _ = lines(cache, 7, "first")

        let reused = lines(cache, 7, "a different line")

        XCTAssertEqual(reused.first?.text, "a different line")
    }

    func testExtractCacheNeverServesAReusedIdOfTheSameLengthAnotherMessagesText() {
        let cache = ConversationExtractCache()
        _ = cache.lines(message: row(7, "first", time: 1_000))

        // SQLite reused rowid 7 for a newer message whose text has the same
        // length: only the row's time, or its session, tells them apart.
        let reused = cache.lines(message: row(7, "fresh", time: 2_000))
        let otherSession = cache.lines(message: row(7, "again", session: "s2", time: 1_000))

        XCTAssertEqual(reused.first?.text, "fresh")
        XCTAssertEqual(otherSession.first?.text, "again")
    }

    func testExtractCacheStaysBoundedAndKeepsWhatIsStillRead() {
        let cache = ConversationExtractCache(capacity: 4)
        _ = lines(cache, 0, "hot")
        for id in 1...20 {
            _ = lines(cache, Int64(id), "line \(id)")
            _ = lines(cache, 0, "hot")   // a poll keeps reading it
        }

        XCTAssertLessThanOrEqual(cache.count, 4, "never more than `capacity`")
        XCTAssertEqual(lines(cache, 0, "hot").first?.text, "hot")
    }
}
