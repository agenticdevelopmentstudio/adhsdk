import XCTest
@testable import AgenticDeveloperHubSDKCore

/// The service a test home's session panes get: every answer is the
/// "daemon unreachable" one, and `summarize` says why.
final class UnreachableStenographerServiceTests: XCTestCase {
    func testReadsAnswerUnreachableAndWritesFail() async {
        let service = UnreachableStenographerService(reason: "no daemon here")
        let health = await service.health()
        XCTAssertNil(health)
        let sessions = await service.sessions()
        XCTAssertNil(sessions)
        let session = await service.session(id: "s")
        XCTAssertTrue(session == nil, "outer nil: unreachable, not 'no such session'")
        let deleted = await service.deleteOversightScript(id: "x")
        XCTAssertFalse(deleted)
        let configs = await service.aiProviderConfigs()
        XCTAssertNil(configs)
    }

    func testSummarizeThrowsTheReason() async {
        let service = UnreachableStenographerService(reason: "no daemon here")
        do {
            try await service.summarize(sessionId: "s")
            XCTFail("summarize must throw")
        } catch {
            XCTAssertEqual(error.localizedDescription, "no daemon here")
        }
    }
}
