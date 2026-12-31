@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDK
import Foundation
import XCTest

/// The terminal's look at `~/.claude.json` found who is logged in, and the
/// listing's own read of it failed: claude was rewriting the file. The accounts
/// are all there, and which of them is the current login was not checked.
final class ClaudeLoginUnreadTests: XCTestCase {

    private let reason = "claude-accounts: Couldn't read ~/.claude.json"

    private func world(readable: Bool = false) -> UnattendedWorld {
        let world = UnattendedWorld(
            [FakeAccounts.login("me@work.example"), FakeAccounts.setupToken("bot", unattended: true)],
            live: ClaudeLoginIdentity(email: "me@work.example", uuid: ""))
        if !readable { world.live.profileFailure = ClaudeLoginIdentity.ConfigError.unreadable }
        return world
    }

    func testWhichJSONDoesNotSayTheLoginIsNotSaved() async throws {
        let ran = try await world().run(["which", "--json"], terminalLogin: "me@work.example")
        XCTAssertEqual(ran.code, 1)
        XCTAssertEqual(ran.stdout, "")
        XCTAssertTrue(ran.stderr.hasPrefix(reason), ran.stderr)
        let readable = try await world(readable: true).run(["which", "--json"], terminalLogin: "me@work.example")
        XCTAssertEqual(readable.code, 0)
        XCTAssertTrue(readable.stdout.contains("true"), readable.stdout)
        XCTAssertEqual(readable.stderr, "")
    }

    func testListShowsTheAccountsAndSaysWhatItCouldNotRead() async throws {
        for arguments in [["list"], ["list", "--json"]] {
            let ran = try await world().run(arguments, terminalLogin: "me@work.example")
            XCTAssertEqual(ran.code, 0)
            XCTAssertTrue(ran.stdout.contains("me@work.example") && ran.stdout.contains("bot"), ran.stdout)
            XCTAssertFalse(ran.stdout.contains("Couldn't read"), "the reason is not part of the answer")
            XCTAssertTrue(ran.stderr.hasPrefix(reason), ran.stderr)
            let readable = try await world(readable: true).run(arguments, terminalLogin: "me@work.example")
            XCTAssertEqual(readable.stderr, "")
        }
        let table = try await world().run(["list"], terminalLogin: "me@work.example")
        let readable = try await world(readable: true).run(["list"], terminalLogin: "me@work.example")
        XCTAssertEqual(table.stdout, readable.stdout)
    }

    func testWhatNeedsNoCurrentLoginGoesOnWorking() async throws {
        let start = try await world().run(["bot", "-p", "hi"], atTerminal: false)
        XCTAssertEqual(start.started.map(\.token), ["setup-bot"])
        let usage = try await world().run(["usage"], terminalLogin: "me@work.example")
        XCTAssertEqual(usage.code, 0)
        let forgetting = world()
        let forget = try await forgetting.run(["forget", "bot"])
        XCTAssertEqual(forget.code, 0)
        XCTAssertNil(forgetting.vault.account("long-lived:bot"))
        for ran in [start, usage, forget] { XCTAssertFalse(ran.stderr.contains("Couldn't read"), ran.stderr) }
    }

    func testTheListingKeepsWhyApartFromAPartialRead() async throws {
        for listing in [try await world().engine.listing(), try await world().engine.completeListing()] {
            XCTAssertEqual(listing.accounts.count, 2)
            XCTAssertFalse(listing.currentLoginIsSaved)
            XCTAssertNil(listing.readFailure)
            XCTAssertTrue(listing.currentLoginFailure is ClaudeLoginIdentity.ConfigError)
        }
        let nobody = try await UnattendedWorld([FakeAccounts.setupToken("bot")]).engine.listing()
        XCTAssertNil(nobody.currentLoginFailure, "nobody logged in is an answer")
    }
}
