@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDK
import Foundation
import XCTest

/// `claude-accounts switch` goes to a marked login unless `--any` is passed.
/// A default, not a barrier, and only that program's.
final class ClaudeSwitchMarkTests: XCTestCase {

    /// `work` is marked and `other` is not; the machine-wide login is `now`.
    private func world() -> UnattendedWorld {
        UnattendedWorld(
            [
                FakeAccounts.login("work@x.com", unattended: true), FakeAccounts.login("other@x.com"),
                FakeAccounts.login("now@x.com")
            ],
            live: ClaudeLoginIdentity(email: "now@x.com"))
    }

    private func assertUntouched(
        _ world: UnattendedWorld, _ ran: UnattendedWorld.Ran, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertFalse(ran.operations.contains(.switchLogin), file: file, line: line)
        XCTAssertEqual(world.refresher.calls, 0, "a refresh token was spent", file: file, line: line)
        XCTAssertEqual(world.writes, [], file: file, line: line)
        XCTAssertEqual(world.live.switchCount, 0, file: file, line: line)
    }

    func testAMarkedLoginIsSwitchedToWithoutATerminal() async throws {
        let world = world()
        let ran = try await world.run(["switch", "work"], atTerminal: false)
        XCTAssertEqual(ran.code, 0, ran.stderr)
        XCTAssertEqual(ran.requests.last?.requiresMark, true)
        XCTAssertEqual(world.live.identity().email, "work@x.com")
        XCTAssertEqual(world.vault.saved.map(\.unattended), [true, false, false])
    }

    func testAnUnmarkedLoginIsRefusedWithNothingSpentOrWrittenAtATerminalToo() async throws {
        for atTerminal in [true, false] {
            let world = world()
            let ran = try await world.run(["switch", "other"], atTerminal: atTerminal)
            XCTAssertEqual(ran.code, 1)
            XCTAssertEqual(ran.stdout, "")
            XCTAssertEqual(ran.stderr, """
                other@x.com is not marked for unattended use. Pass --any to switch to it anyway, or run \
                `claude-accounts mark other@x.com` in a terminal to mark it.

                """)
            XCTAssertEqual(ran.prompts, [])
            assertUntouched(world, ran)
        }
    }

    func testAnyReachesAnUnmarkedLoginAndMarksNothing() async throws {
        for arguments in [["other", "--any"], ["--any", "other"]] {
            let world = world()
            let ran = try await world.run(["switch"] + arguments, atTerminal: false)
            XCTAssertEqual(ran.code, 0, ran.stderr)
            XCTAssertNil(ran.requests.last?.requiresMark)
            XCTAssertEqual(world.live.identity().email, "other@x.com")
            XCTAssertEqual(world.vault.saved.map(\.unattended), [true, false, false])
        }
    }

    func testOnlyAnyItselfCountsAndItNeedsAName() async throws {
        for flag in ["--an", "--anyone", "--Any", "-any"] {
            let world = world()
            let ran = try await world.run(["switch", "other", flag])
            XCTAssertEqual(ran.code, 1, flag)
            assertUntouched(world, ran)
        }
        let alone = try await world().run(["switch", "--any"])
        XCTAssertEqual(alone.code, 2)
        XCTAssertTrue(alone.stderr.hasPrefix("usage: claude-accounts switch <name> [--any]\n"), alone.stderr)
    }

    func testTheLoginAlreadyInUseNeedsNoMark() async throws {
        let world = world()
        let ran = try await world.run(["switch", "now"], atTerminal: false)
        XCTAssertEqual(ran.code, 0, ran.stderr)
        XCTAssertEqual(world.refresher.calls, 0)
        XCTAssertEqual(world.writes, [])
        XCTAssertEqual(world.live.switchCount, 0)
    }

    func testASetupTokenIsNeverALoginToSwitchTo() async throws {
        for arguments in [["work"], ["work", "--any"]] {
            let world = UnattendedWorld([FakeAccounts.setupToken("work@x.com", unattended: true)])
            let home = try await TemporaryHome.during {
                let ran = try await world.run(["switch"] + arguments, atTerminal: false)
                XCTAssertEqual(ran.code, 1)
                XCTAssertTrue(ran.stderr.contains("No saved account matches \"work\"."), ran.stderr)
                assertUntouched(world, ran)
            }
            // The token is not put in Claude Code's settings either.
            XCTAssertNotNil(home.before.files[TemporaryHome.settings])
            XCTAssertEqual(home.after, home.before)
        }
    }

    func testTheLoginsOwnMarkDecidesNotItsSetupTokens() async throws {
        for loginMarked in [true, false] {
            let world = UnattendedWorld([
                FakeAccounts.login("work@x.com", unattended: loginMarked),
                FakeAccounts.setupToken("work@x.com", unattended: !loginMarked)
            ])
            let ran = try await world.run(["switch", "work"], atTerminal: false)
            XCTAssertEqual(ran.code, loginMarked ? 0 : 1, ran.stderr)
            if !loginMarked { assertUntouched(world, ran) }
        }
    }

    func testAFragmentMatchingAMarkedAndAnUnmarkedLoginIsAmbiguous() async throws {
        let world = world()
        let ran = try await world.run(["switch", "x.com"], atTerminal: false)
        XCTAssertEqual(ran.code, 1)
        XCTAssertTrue(ran.stderr.contains("matches 3 accounts"), ran.stderr)
        assertUntouched(world, ran)
    }

    func testAHostsSwitchAsksForNoMark() async throws {
        let world = world()
        let ran = try await world.run(["switch", "other"], program: UnattendedWorld.hosted)
        XCTAssertEqual(ran.code, 0, ran.stderr)
        XCTAssertNil(ran.requests.last?.requiresMark)
        XCTAssertEqual(world.live.identity().email, "other@x.com")
        // What a host's menu calls.
        let outcome = try await self.world().engine.switchTo(account: "other@x.com") { .refreshed($0) }
        XCTAssertEqual(outcome, .switched)
    }

    /// The mark went after the command looked, or a caller skipped the look.
    func testARequestThatRequiresTheMarkIsRefusedWhereTheSwitchIsMade() async {
        let world = world()
        let reply = await world.transport.send(
            .init(operation: .switchLogin, account: "other@x.com", requiresMark: true))
        guard case .failure(let error) = reply else { return XCTFail("switched to an unmarked login") }
        XCTAssertEqual(error, .refused("other@x.com is not marked for unattended use."))
        XCTAssertEqual(world.refresher.calls, 0)
        XCTAssertEqual(world.live.switchCount, 0)
    }

    func testAnyKeepsEveryOtherRefusal() async throws {
        var noProfile = FakeAccounts.login("other@x.com")
        noProfile.configAccount = nil
        let unsaved = UnattendedWorld([noProfile])
        let spent = world()
        spent.refresher.failure = ClaudeOAuthRefreshError.spent
        let busy = world()
        busy.lock.hold()
        for world in [unsaved, spent, busy] {
            let ran = try await world.run(["switch", "other", "--any"], atTerminal: false)
            XCTAssertEqual(ran.code, 1)
            XCTAssertFalse(ran.stderr.isEmpty)
            XCTAssertEqual(world.live.switchCount, 0)
        }
    }

    func testARunCanGoBackToTheUnmarkedLoginItStartedFrom() async throws {
        let world = world()
        _ = try await world.run(["switch", "work"], atTerminal: false)
        let back = try await world.run(["switch", "now", "--any"], atTerminal: false)
        XCTAssertEqual(back.code, 0, back.stderr)
        XCTAssertEqual(world.live.identity().email, "now@x.com")
        XCTAssertEqual(world.vault.saved.map(\.unattended), [true, false, false])
    }
}
