@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDK
import Foundation
import XCTest

/// A start or a token that had to refresh a saved login and could not store the
/// new pair. The saved login is dead from then on, so the user is told, and what
/// they asked for still happens.
final class ClaudeTokenNoticeTests: XCTestCase {

    private struct Full: LocalizedError {
        var errorDescription: String? { "The keychain is full." }
    }

    private let notice = "work: refreshed, but the new login couldn't be stored; "
        + "log in as work with claude and save it again\n"

    /// One saved login with less life left than a start asks for.
    private func world(stores: Bool) -> UnattendedWorld {
        let world = UnattendedWorld([FakeAccounts.login("work", expiresIn: 60, unattended: true)])
        if !stores { world.vault.saveFailure = Full() }
        return world
    }

    func testAStartSaysSoAndStillStarts() async throws {
        for atTerminal in [true, false] {
            let lost = try await world(stores: false).run(["work", "-p", "hi"], atTerminal: atTerminal)
            XCTAssertEqual(lost.started, [
                .init(path: lost.claude, token: "access-1", account: "work", arguments: ["-p", "hi"])
            ])
            XCTAssertTrue(lost.stderr.hasPrefix(notice), lost.stderr)
            XCTAssertFalse(lost.output.contains("access-1"))

            let kept = try await world(stores: true).run(["work", "-p", "hi"], atTerminal: atTerminal)
            XCTAssertEqual(kept.started.map(\.token), ["access-1"])
            XCTAssertEqual(lost.stderr, notice + kept.stderr, "the rest reads as it always did")
        }
    }

    func testUseAndTokenSaySoAndPrintOnlyTheToken() async throws {
        for command in ["use", "token"] {
            let lost = try await world(stores: false).run([command, "work"], saysYes: true)
            XCTAssertEqual(lost.code, 0)
            XCTAssertEqual(lost.stdout, "access-1\n")
            XCTAssertEqual(lost.stderr, notice)
            let kept = try await world(stores: true).run([command, "work"], saysYes: true)
            XCTAssertEqual(kept.stdout, "access-1\n")
            XCTAssertEqual(kept.stderr, "")
        }
    }

    func testOnlyARefreshThatCouldNotBeStoredIsReported() async {
        for stores in [false, true] {
            let refreshed = await world(stores: stores).engine
                .tokenReporting(itemKey: "oauth:work", minimumLifetime: 600)
            XCTAssertEqual(refreshed, .init(answer: .token("access-1"), isUnstored: !stores))
        }
        let others = UnattendedWorld([FakeAccounts.login("work"), FakeAccounts.setupToken("bot")])
        others.vault.saveFailure = Full()
        let expected: [String: ClaudeTokenAnswer] = [
            "oauth:work": .token("access-work"), "long-lived:bot": .token("setup-bot"), "oauth:gone": .noSuchItem
        ]
        for (itemKey, answer) in expected {
            let result = await others.engine.tokenReporting(itemKey: itemKey, minimumLifetime: 600)
            XCTAssertEqual(result, .init(answer: answer), itemKey)
        }
    }
}
