@testable import AgenticDeveloperHubSDKClaudeAccounts
import XCTest

/// Who a `.claude.json` names, for a caller about to act on it. Each test reads
/// a file of its own, never the owner's.
final class ClaudeLoginProfileTests: XCTestCase {

    private var file = URL(fileURLWithPath: "/dev/null")

    override func setUpWithError() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("login-profile-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        file = folder.appendingPathComponent("claude.json")
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }

    private let whole = #"{"oauthAccount":{"accountUuid":"u-1","emailAddress":"me@x.com","seat":"max"},"other":1}"#

    private func read(_ contents: String?) async throws -> ClaudeLoginProfile {
        if let contents { try Data(contents.utf8).write(to: file) }
        return try await ClaudeLoginIdentity.profile(at: file, pause: .milliseconds(1))
    }

    func testAFileThatNamesAnAccountGivesItAndItsWholeBlock() async throws {
        let profile = try await read(whole)
        XCTAssertEqual(profile.identity, ClaudeLoginIdentity(email: "me@x.com", uuid: "u-1"))
        XCTAssertEqual(profile.accountBlock, #"{"accountUuid":"u-1","emailAddress":"me@x.com","seat":"max"}"#)
    }

    func testAMissingFileNamesNobody() async throws {
        let profile = try await read(nil)
        XCTAssertEqual(profile, ClaudeLoginProfile())
    }

    func testAFileWithNoAccountNamesNobody() async throws {
        for contents in ["{}", #"{"oauthAccount":null}"#, #"{"oauthAccount":{}}"#, #"{"oauthAccount":"me"}"#] {
            let profile = try await read(contents)
            XCTAssertEqual(profile, ClaudeLoginProfile(), contents)
        }
    }

    func testAFileThatStaysHalfWrittenIsNotNobody() async {
        for contents in ["", String(whole.dropLast(20)), "[1]"] {
            do {
                _ = try await read(contents)
                XCTFail("read \(contents.count) characters as a whole file")
            } catch {
                XCTAssertEqual(error as? ClaudeLoginIdentity.ConfigError, .unreadable)
            }
        }
    }

    func testAFileThatCannotBeOpenedIsNotNobody() async throws {
        try Data(whole.utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        do {
            _ = try await read(nil)
            XCTFail("a file nobody may read was read")
        } catch {
            XCTAssertEqual(error as? ClaudeLoginIdentity.ConfigError, .unreadable)
        }
    }

    /// claude is part way through writing the file at the first look.
    func testAFileFinishedJustAfterTheFirstLookIsRead() async throws {
        try Data(whole.dropLast(20).utf8).write(to: file)
        let (file, whole) = (file, whole)
        async let profile = ClaudeLoginIdentity.profile(at: file, pause: .seconds(1))
        try await Task.sleep(for: .milliseconds(200))
        try Data(whole.utf8).write(to: file, options: .atomic)
        let identity = try await profile.identity
        XCTAssertEqual(identity.email, "me@x.com")
    }
}
