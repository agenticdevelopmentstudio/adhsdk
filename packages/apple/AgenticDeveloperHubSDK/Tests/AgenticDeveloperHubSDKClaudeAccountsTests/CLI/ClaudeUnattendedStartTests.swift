@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDK
import Foundation
import XCTest

/// Starting `claude` with nobody at a terminal: only as an account the owner
/// marked, and only through `claude-accounts`.
final class ClaudeUnattendedStartTests: XCTestCase {

    private let work = "me@work.example"
    private let loginKey = "oauth:me@work.example"
    private let setupKey = "long-lived:me@work.example"

    private func world(marked: Bool, expiresIn: TimeInterval = 86_400) -> UnattendedWorld {
        UnattendedWorld([
            FakeAccounts.login(work, expiresIn: expiresIn, unattended: marked),
            FakeAccounts.setupToken("home@x.com")
        ])
    }

    private func assertRefusedUnmarked(
        _ ran: UnattendedWorld.Ran, account: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(ran.code, 1, file: file, line: line)
        XCTAssertEqual(ran.stdout, "", file: file, line: line)
        XCTAssertEqual(ran.stderr, """
            \(account) is not marked for unattended use, so claude-accounts will not start claude as it without \
            a terminal. Run `claude-accounts mark \(account)` in a terminal to allow it.

            """, file: file, line: line)
        XCTAssertFalse(ran.operations.contains(.token), "a token was asked for", file: file, line: line)
        XCTAssertTrue(ran.started.isEmpty, file: file, line: line)
        XCTAssertEqual(ran.prompts, [], file: file, line: line)
    }

    func testAMarkedAccountStartsWithItsTokenAndTheArgumentsAsGiven() async throws {
        let arguments = ["-p", "", "two words\nand a line", "--any"]
        let ran = try await world(marked: true).run(["work"] + arguments, atTerminal: false)
        XCTAssertEqual(ran.started, [
            .init(path: ran.claude, token: "access-me@work.example", account: work, arguments: arguments)
        ])
        XCTAssertEqual(ran.requests.last?.operation, .token)
        XCTAssertEqual(ran.requests.last?.requiresMark, true)
        // Its streams are claude's: nothing was read from stdin or printed there.
        XCTAssertEqual(ran.prompts, [])
        XCTAssertEqual(ran.stdout, "")
        XCTAssertFalse(ran.stderr.contains("access-"))
    }

    func testAnUnmarkedAccountIsRefusedByItsFullNameBeforeAnyTokenIsAskedFor() async throws {
        for name in ["work", work] {
            let world = world(marked: false, expiresIn: -60)
            assertRefusedUnmarked(try await world.run([name, "-p", "hi"], atTerminal: false), account: work)
            XCTAssertEqual(world.refresher.calls, 0)
        }
    }

    func testUnmarkingEndsUnattendedStarts() async throws {
        let world = world(marked: true)
        _ = try await world.run(["unmark", "work"])
        assertRefusedUnmarked(try await world.run(["work"], atTerminal: false), account: work)
    }

    func testAtATerminalAnUnmarkedAccountStarts() async throws {
        let ran = try await world(marked: false).run(["work"])
        XCTAssertEqual(ran.started.map(\.token), ["access-me@work.example"])
        XCTAssertNil(ran.requests.last?.requiresMark)
    }

    func testAHostsProgramStillNeedsATerminalForAMarkedAccount() async throws {
        let world = world(marked: true)
        let ran = try await world.run(["work"], atTerminal: false, program: UnattendedWorld.hosted)
        XCTAssertEqual(ran.code, 1)
        XCTAssertEqual(
            ran.stderr,
            "host claude will only run claude as a saved account for someone at a terminal, and this has none.\n")
        XCTAssertTrue(ran.requests.isEmpty)
        XCTAssertTrue(ran.started.isEmpty)
    }

    func testTheMachineWideLoginIsRefusedMarkedOrNot() async throws {
        for marked in [true, false] {
            let world = UnattendedWorld(
                [FakeAccounts.login(work, unattended: marked)], live: ClaudeLoginIdentity(email: work))
            let ran = try await world.run(["work"], atTerminal: false)
            XCTAssertEqual(ran.code, 1)
            XCTAssertTrue(ran.stderr.contains("oauth:me@work.example is the machine-wide login"), ran.stderr)
            XCTAssertFalse(ran.operations.contains(.token))
            XCTAssertTrue(ran.started.isEmpty)
        }
    }

    func testTheMachineWideLoginsAccountStartsWithItsMarkedSetupToken() async throws {
        let world = UnattendedWorld(
            [FakeAccounts.login(work, unattended: true), FakeAccounts.setupToken(work, unattended: true)],
            live: ClaudeLoginIdentity(email: work))
        let ran = try await world.run(["work"], atTerminal: false)
        XCTAssertEqual(ran.started.map(\.token), ["setup-me@work.example"])
    }

    /// A start uses the setup token when there is one, so its mark decides.
    func testTheMarkAskedForIsThatOfTheCredentialUsed() async throws {
        for setupMarked in [true, false] {
            let world = UnattendedWorld([
                FakeAccounts.login(work, unattended: !setupMarked),
                FakeAccounts.setupToken(work, unattended: setupMarked)
            ])
            let ran = try await world.run(["work"], atTerminal: false)
            if setupMarked {
                XCTAssertEqual(ran.started.map(\.token), ["setup-me@work.example"])
                XCTAssertEqual(ran.requests.last?.itemKey, setupKey)
            } else {
                assertRefusedUnmarked(ran, account: work)
            }
        }
    }

    func testANameIsLookedUpAmongEveryAccountAndNeverSwappedForAMarkedOne() async throws {
        let world = UnattendedWorld([
            FakeAccounts.setupToken("one@x.com", unattended: true), FakeAccounts.setupToken("two@x.com")
        ])
        let both = try await world.run(["x.com"], atTerminal: false)
        XCTAssertEqual(both.code, 1)
        XCTAssertTrue(both.stderr.contains("matches 2 accounts"), both.stderr)
        XCTAssertTrue(both.started.isEmpty)
        XCTAssertEqual(both.prompts, [])
        assertRefusedUnmarked(try await world.run(["two"], atTerminal: false), account: "two@x.com")
        for atTerminal in [true, false] {
            let nobody = try await world.run(["nobody"], atTerminal: atTerminal)
            XCTAssertEqual(nobody.code, 2)
            XCTAssertTrue(nobody.stderr.contains("unknown command or account \"nobody\""), nobody.stderr)
        }
    }

    func testAKeychainThatCannotBeReadRefuses() async throws {
        struct Locked: LocalizedError { var errorDescription: String? { "the keychain is locked" } }
        let world = world(marked: true)
        world.vault.failure = Locked()
        let ran = try await world.run(["work"], atTerminal: false)
        XCTAssertEqual(ran.code, 1)
        XCTAssertTrue(ran.stderr.contains("the keychain is locked"), ran.stderr)
        XCTAssertTrue(ran.started.isEmpty)
    }

    func testAMarkRemovedAfterTheCommandLookedStillStopsTheStart() async throws {
        let world = world(marked: true, expiresIn: -60)
        let unmarked = FakeAccounts.login(work, expiresIn: -60)
        let vault = world.vault
        let ran = try await world.run(["work"], atTerminal: false, beforeToken: {
            _ = try? await vault.save(unmarked)
        })
        XCTAssertEqual(ran.code, 1)
        XCTAssertTrue(ran.operations.contains(.token))
        XCTAssertTrue(ran.stderr.contains("me@work.example is not marked for unattended use."), ran.stderr)
        XCTAssertFalse(ran.output.contains("access-"))
        XCTAssertEqual(world.refresher.calls, 0)
        XCTAssertTrue(ran.started.isEmpty)
    }

    func testAnyIsNoOverrideForAStart() async throws {
        let before = try await world(marked: true).run(["--any", "work"], atTerminal: false)
        XCTAssertEqual(before.code, 2)
        XCTAssertTrue(before.stderr.contains("unknown option --any"), before.stderr)
        XCTAssertTrue(before.started.isEmpty)
        assertRefusedUnmarked(
            try await world(marked: false).run(["work", "--any"], atTerminal: false), account: work)
    }

    func testAClaudeThatIsNotAnthropicsIsRefusedForAMarkedAccountToo() async throws {
        let ran = try await world(marked: true).run(["work"], atTerminal: false, passes: false)
        XCTAssertEqual(ran.code, 1)
        XCTAssertTrue(ran.stderr.contains("it is not a claude signed by Anthropic"), ran.stderr)
        XCTAssertFalse(ran.operations.contains(.token))
        XCTAssertTrue(ran.started.isEmpty)
    }

    /// A process already running as one account starts another by that one's mark.
    func testTheAccountATerminalIsPinnedToHasNoSay() async throws {
        let pinned = "access-me@work.example"
        let world = world(marked: true)
        assertRefusedUnmarked(
            try await world.run(["home"], atTerminal: false, pinnedToken: pinned), account: "home@x.com")
        _ = try await world.run(["mark", "home"])
        let ran = try await world.run(["home"], atTerminal: false, pinnedToken: pinned)
        XCTAssertEqual(ran.started.map(\.token), ["setup-home@x.com"])
    }
}
