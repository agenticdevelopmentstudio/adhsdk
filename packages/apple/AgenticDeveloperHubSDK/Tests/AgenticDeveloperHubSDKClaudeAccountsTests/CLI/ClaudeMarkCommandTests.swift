@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDK
import Foundation
import XCTest

/// `mark` and `unmark`, and where a mark shows. Who may set one is the point:
/// someone at a terminal, through `claude-accounts`, and nothing else.
final class ClaudeMarkCommandTests: XCTestCase {

    private typealias Wire = ClaudeAccountsWire

    private let work = "me@work.example"
    private let loginKey = "oauth:me@work.example"
    private let setupKey = "long-lived:me@work.example"

    /// `work` saved as a login, beside another account.
    private func world(marked: Bool = false) -> UnattendedWorld {
        UnattendedWorld([
            FakeAccounts.login(work, uuid: "u-1", unattended: marked), FakeAccounts.login("home@x.com")
        ])
    }

    func testAMarkSetAtATerminalIsSeenByALaterRunAndSoIsItsRemoval() async throws {
        let world = world()
        let marked = try await world.run(["mark", "work"])
        XCTAssertEqual(marked.code, 0, marked.stderr)
        XCTAssertEqual(marked.stdout, "me@work.example is now marked for unattended use.\n")
        var listed = try await world.listed()
        XCTAssertEqual(listed, [loginKey: true, "oauth:home@x.com": false])
        let unmarked = try await world.run(["unmark", "work"])
        XCTAssertEqual(unmarked.code, 0, unmarked.stderr)
        XCTAssertEqual(unmarked.stdout, "me@work.example is no longer marked for unattended use.\n")
        listed = try await world.listed()
        XCTAssertEqual(listed, [loginKey: false, "oauth:home@x.com": false])
        XCTAssertEqual(world.refresher.calls, 0)
    }

    func testATerminalIsEnoughAndNothingIsAsked() async throws {
        let ran = try await world().run(["mark", "work"])
        XCTAssertEqual(ran.code, 0)
        XCTAssertEqual(ran.prompts, [])
    }

    func testWithoutATerminalNothingIsReadLockedOrChanged() async throws {
        for (command, marked) in [("mark", false), ("unmark", true)] {
            let world = world(marked: marked)
            let ran = try await world.run([command, "work"], atTerminal: false)
            XCTAssertEqual(ran.code, 1)
            XCTAssertEqual(ran.stdout, "")
            XCTAssertTrue(ran.stderr.contains("for someone at a terminal"), ran.stderr)
            XCTAssertTrue(ran.requests.isEmpty)
            XCTAssertEqual(world.log.all, [], "\(command) reached the keychain or the lock")
            XCTAssertEqual(world.isMarked(loginKey), marked)
        }
    }

    func testAnUnknownOrAmbiguousNameMarksNothing() async throws {
        for (name, reason) in [("nobody", "nobody"), ("me", "matches 2 accounts")] {
            let world = world()
            let ran = try await world.run(["mark", name])
            XCTAssertEqual(ran.code, 1)
            XCTAssertEqual(ran.stdout, "")
            XCTAssertTrue(ran.stderr.contains(reason), ran.stderr)
            XCTAssertEqual(world.writes, [])
        }
    }

    func testAnythingButOneNameIsAUsageError() async throws {
        for command in ["mark", "unmark"] {
            for arguments in [[], ["work", "home"], ["work", "--any"], ["--any"], ["--any", "work"]] {
                for atTerminal in [true, false] {
                    let world = world(marked: command == "unmark")
                    let ran = try await world.run([command] + arguments, atTerminal: atTerminal)
                    XCTAssertEqual(ran.code, 2, "\(command) \(arguments)")
                    XCTAssertTrue(ran.stderr.contains("usage: claude-accounts \(command) <name>"), ran.stderr)
                    XCTAssertEqual(world.log.all, [])
                }
            }
        }
    }

    func testSettingWhatIsAlreadySetSaysSo() async throws {
        let marked = try await world(marked: true).run(["mark", "work"])
        XCTAssertEqual(marked.code, 0)
        XCTAssertEqual(marked.stdout, "me@work.example was already marked for unattended use.\n")
        let unmarked = try await world().run(["unmark", "work"])
        XCTAssertEqual(unmarked.code, 0)
        XCTAssertEqual(unmarked.stdout, "me@work.example was not marked for unattended use.\n")
    }

    func testBothRecordsOfAnAccountAreSetWhicheverWasMarked() async throws {
        for before in [(false, false), (true, false), (false, true)] {
            let world = UnattendedWorld([
                FakeAccounts.login(work, unattended: before.0), FakeAccounts.setupToken(work, unattended: before.1)
            ])
            let marked = try await world.run(["mark", "work"])
            XCTAssertEqual(marked.stdout, "me@work.example is now marked for unattended use.\n")
            var listed = try await world.listed()
            XCTAssertEqual(listed, [loginKey: true, setupKey: true])
            let unmarked = try await world.run(["unmark", "work"])
            XCTAssertEqual(unmarked.stdout, "me@work.example is no longer marked for unattended use.\n")
            listed = try await world.listed()
            XCTAssertEqual(listed, [loginKey: false, setupKey: false])
        }
    }

    func testAWriteThatFailsIsAFailureWithNoSuccessMessage() async throws {
        struct Locked: LocalizedError { var errorDescription: String? { "the keychain is locked" } }
        for (command, marked) in [("mark", false), ("unmark", true)] {
            let world = world(marked: marked)
            world.vault.saveFailure = Locked()
            let ran = try await world.run([command, "work"])
            XCTAssertEqual(ran.code, 1)
            XCTAssertEqual(ran.stdout, "")
            XCTAssertTrue(ran.stderr.contains("the keychain is locked"), ran.stderr)
            XCTAssertEqual(world.isMarked(loginKey), marked)
        }
    }

    // MARK: - No other way in

    func testAProgramThatDoesNotOfferUnattendedUseHasNoSuchCommands() async throws {
        for command in ["mark", "unmark"] {
            let world = world(marked: command == "unmark")
            let atTerminal = try await world.run([command, "work"], program: UnattendedWorld.hosted)
            XCTAssertEqual(atTerminal.code, 2)
            XCTAssertTrue(
                atTerminal.stderr.contains("unknown command or account \"\(command)\""), atTerminal.stderr)
            let without = try await world.run([command, "work"], atTerminal: false, program: UnattendedWorld.hosted)
            XCTAssertEqual(without.code, 1)
            XCTAssertTrue(without.stderr.contains("for someone at a terminal"), without.stderr)
            XCTAssertEqual(world.isMarked(loginKey), command == "unmark")
        }
    }

    func testNoRequestSetsAMark() async {
        XCTAssertNil(Wire.ClaudeAccountOperation(rawValue: "mark"))
        XCTAssertNil(Wire.ClaudeAccountOperation(rawValue: "unmark"))
        let operations: [Wire.ClaudeAccountOperation] = [
            .usage, .token, .saved, .switchLogin, .saveToken, .saveLogin, .forget, .refresh
        ]
        for operation in operations {
            let world = world()
            _ = await world.transport.send(.init(
                operation: operation, account: work, credentialKind: "oauth", itemKey: loginKey, token: "another",
                minimumLifetime: 60, requiresMark: true))
            XCTAssertFalse(world.vault.saved.contains(where: \.unattended), operation.rawValue)
        }
    }

    func testATransportThatRelaysRequestsRefusesToMark() async {
        struct Relay: ClaudeAccountsTransport {
            func send(
                _ request: Wire.ClaudeAccountRequestDTO
            ) async -> Result<Wire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> { .success(.init()) }
        }
        guard case .failure(let error) = await Relay().setUnattended(true, account: work) else {
            return XCTFail("a relay marked an account")
        }
        XCTAssertEqual(error, .refused("Accounts can be marked only with claude-accounts."))
    }

    func testAnAccountNamedLikeTheCommandIsStillReached() async throws {
        let world = UnattendedWorld([FakeAccounts.setupToken("mark")])
        let bare = try await world.run(["mark"])
        XCTAssertEqual(bare.code, 2)
        XCTAssertTrue(bare.started.isEmpty)
        let named = try await world.run(["mark", "mark"])
        XCTAssertEqual(named.stdout, "mark is now marked for unattended use.\n")
        XCTAssertEqual(world.isMarked("long-lived:mark"), true)
    }

    // MARK: - The listing

    private func rows(_ world: UnattendedWorld, _ program: ClaudeCommandProgram) async throws -> [String] {
        let ran = try await world.run(["list"], program: program, pinnedToken: "access-me@work.example")
        return ran.stdout.split(separator: "\n").map(String.init)
    }

    func testTheTableShowsTheMarkBesideTheOtherMarkers() async throws {
        let rows = try await rows(world(marked: true), .claudeAccounts)
        XCTAssertTrue(rows[0].contains("UNATTENDED"), rows[0])
        let marked = try XCTUnwrap(rows.first { $0.contains(work) })
        XCTAssertTrue(marked.contains("✓") && marked.contains("👈"), marked)
        let other = try XCTUnwrap(rows.first { $0.contains("home@x.com") })
        XCTAssertFalse(other.contains("✓"), other)
    }

    func testAHostsTableIsTheSameWithAMarkAsWithout() async throws {
        let with = try await rows(world(marked: true), UnattendedWorld.hosted)
        let without = try await rows(world(), UnattendedWorld.hosted)
        XCTAssertEqual(with, without)
        XCTAssertFalse(with.joined().contains("UNATTENDED"))
    }

    func testEveryRowOfTheJSONListSaysWhetherItIsMarkedUnderBothPrograms() async throws {
        for program in [ClaudeCommandProgram.claudeAccounts, UnattendedWorld.hosted] {
            let ran = try await world(marked: true).run(["list", "--json"], program: program)
            let rows = try XCTUnwrap(
                JSONSerialization.jsonObject(with: Data(ran.stdout.utf8)) as? [[String: Any]])
            XCTAssertEqual(rows.map { $0["unattended"] as? Bool }, [true, false])
        }
    }

    // MARK: - New and changed credentials

    func testARecordAddedBesideAMarkedOneIsListedUnmarked() async throws {
        let world = world(marked: true)
        _ = await world.transport.send(.init(operation: .saveToken, account: work, token: "setup"))
        let listed = try await world.listed()
        XCTAssertEqual(listed, [loginKey: true, setupKey: false, "oauth:home@x.com": false])
    }

    func testAChangedCredentialEndsUnattendedStarts() async throws {
        let token = UnattendedWorld([FakeAccounts.setupToken(work, unattended: true)])
        _ = await token.transport.send(.init(operation: .saveToken, account: work, token: "another"))
        let login = UnattendedWorld(
            [FakeAccounts.login(work, uuid: "u-1", unattended: true)],
            live: ClaudeLoginIdentity(email: work, uuid: "u-2"))
        _ = await login.transport.send(.init(operation: .saveLogin))
        login.live.become(
            ClaudeLoginIdentity(email: "home@x.com", uuid: "u-3"),
            credential: ClaudeOAuthCredential(accessToken: "home", refreshToken: "home-r"))
        for world in [token, login] {
            let listed = try await world.listed()
            XCTAssertEqual(Array(listed.values), [false])
            let start = try await world.run(["work"], atTerminal: false)
            XCTAssertEqual(start.code, 1)
            XCTAssertTrue(start.stderr.contains("claude-accounts mark me@work.example"), start.stderr)
            XCTAssertTrue(start.started.isEmpty)
        }
    }

    // MARK: - The wire

    func testASummaryFromAnOlderSenderIsUnmarked() throws {
        let summary = Wire.ClaudeSavedAccountSummaryDTO(
            name: work, credentialKind: "oauth", itemKey: loginKey, addedAt: 1, expiresAt: 2, refreshExpiresAt: 3,
            isCurrentLogin: false, location: "login", unattended: true)
        let data = try JSONEncoder().encode(summary)
        XCTAssertTrue(try JSONDecoder().decode(Wire.ClaudeSavedAccountSummaryDTO.self, from: data).unattended)
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNotNil(fields.removeValue(forKey: "unattended"))
        let older = try JSONDecoder().decode(
            Wire.ClaudeSavedAccountSummaryDTO.self, from: JSONSerialization.data(withJSONObject: fields))
        XCTAssertFalse(older.unattended)
        XCTAssertEqual(older.itemKey, loginKey)
        XCTAssertEqual(older.refreshExpiresAt, 3)
    }

    func testARequestCarriesTheRequirementOnlyWhenItIsMade() throws {
        func fields(_ request: Wire.ClaudeAccountRequestDTO) throws -> [String: Any] {
            try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])
        }
        let plain = Wire.ClaudeAccountRequestDTO(operation: .switchLogin, account: work)
        XCTAssertNil(try fields(plain)["requiresMark"])
        XCTAssertNil(
            try JSONDecoder().decode(Wire.ClaudeAccountRequestDTO.self, from: JSONEncoder().encode(plain)).requiresMark)
        let asking = Wire.ClaudeAccountRequestDTO(operation: .switchLogin, account: work, requiresMark: true)
        XCTAssertEqual(try fields(asking)["requiresMark"] as? Bool, true)
    }

    // MARK: - No token in any of it

    func testNothingTheseCommandsPrintHoldsAToken() async throws {
        for arguments in [["mark", "work"], ["unmark", "work"], ["list"], ["list", "--json"], ["which", "--json"],
                          ["usage", "--json"], ["work"], ["home"], ["switch", "home"]] {
            for atTerminal in [true, false] {
                let world = world(marked: true)
                let ran = try await world.run(
                    arguments, atTerminal: atTerminal, pinnedToken: "access-me@work.example")
                for secret in ["access-", "refresh-", "live-"] {
                    XCTAssertFalse(ran.output.contains(secret), "\(arguments) printed a token")
                }
            }
        }
    }
}
