@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDK
import Foundation
import XCTest

/// `doctor`'s line about the machine-wide login, when the terminal's quick look
/// at `~/.claude.json` found nobody.
final class ClaudeDoctorTests: XCTestCase {

    private func doctor(
        _ login: ClaudeLoginIdentity = ClaudeLoginIdentity(), failure: Error? = nil
    ) async throws -> (code: Int32, line: String) {
        let world = UnattendedWorld([FakeAccounts.setupToken("work")], live: login)
        world.live.profileFailure = failure
        let ran = try await world.run(["doctor"])
        XCTAssertEqual(ran.stderr, "")
        let line = ran.stdout.split(separator: "\n").last.map(String.init) ?? ""
        return (ran.code, line)
    }

    func testAFileThatCannotBeReadIsNotReportedAsNobodyLoggedIn() async throws {
        let unread = try await doctor(failure: ClaudeLoginIdentity.ConfigError.unreadable)
        XCTAssertTrue(unread.line.hasPrefix("  machine-wide login: unknown. Couldn't read ~/.claude.json"), unread.line)
        let nobody = try await doctor()
        XCTAssertEqual(nobody.line, "  machine-wide login: none")
        XCTAssertEqual(unread.code, nobody.code, "the line is information, not a check")
    }

    func testALoginOnlyTheSecondLookFindsIsNamed() async throws {
        let found = try await doctor(ClaudeLoginIdentity(email: "me@home.example", uuid: ""))
        XCTAssertEqual(found.line, "  machine-wide login: me@home.example")
    }
}
