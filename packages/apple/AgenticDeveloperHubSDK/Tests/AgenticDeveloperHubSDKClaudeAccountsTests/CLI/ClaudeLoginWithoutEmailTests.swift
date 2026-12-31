@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import AgenticDeveloperHubSDK
import Foundation
import XCTest

/// A Mac logged in as an account whose `~/.claude.json` names a uuid and no
/// email. It is a login like any other, so every command says so.
final class ClaudeLoginWithoutEmailTests: XCTestCase {

    private static let login = ClaudeLoginIdentity(email: "", uuid: "u-1")
    private let other = FakeAccounts.login("me@work.example", uuid: "u-2")

    func testWhichAndDoctorNameItByItsUUID() async {
        let which = await run(["which"], [other])
        XCTAssertEqual(which.stdout, "🔑 the machine-wide login: u-1\n")
        let doctor = await run(["doctor"], [other])
        XCTAssertTrue(doctor.stdout.hasSuffix("  machine-wide login: u-1\n"), doctor.stdout)
    }

    /// Saved while the file named an email, it is filed under that; saved since,
    /// under the uuid.
    func testTheTablesMarkItsRowUnderWhateverNameItIsSaved() async {
        for name in ["u-1", "me@home.example"] {
            let accounts = [other, FakeAccounts.login(name, uuid: "u-1"), FakeAccounts.setupToken(name)]
            for command in ["list", "usage"] {
                let ran = await run([command], accounts)
                XCTAssertEqual(ran.code, 0, ran.stderr)
                let marked = ran.stdout.split(separator: "\n").filter { $0.hasPrefix("🔑 ") }
                XCTAssertEqual(marked.count, 1, ran.stdout)
                XCTAssertTrue(marked.first?.hasPrefix("🔑 \(name) ") ?? false, ran.stdout)
                XCTAssertTrue(marked.first?.contains(" OAuth ") ?? false, "the setup token's row is not the login's")
            }
        }
    }

    func testNoRowIsMarkedWhenItIsNotSaved() async {
        for command in ["list", "usage"] {
            let ran = await run([command], [other, FakeAccounts.setupToken("u-1")])
            XCTAssertEqual(ran.code, 0, ran.stderr)
            XCTAssertFalse(ran.stdout.contains("🔑"), ran.stdout)
        }
    }

    func testWhichJSONGivesTheSavedRecordsName() async throws {
        for name in ["u-1", "me@home.example"] {
            let saved = try await answer([other, FakeAccounts.login(name, uuid: "u-1")])
            XCTAssertEqual(saved, ["source": "machine-login", "name": name, "saved": true])
        }
        let unsaved = try await answer([other])
        XCTAssertEqual(unsaved, ["source": "machine-login", "saved": false])
    }

    /// The app answers `saved` for a program that has one, so asking would launch it.
    func testUsageAsksNoAppWhichRowToMark() async throws {
        for (name, marked) in [("me@home.example", false), ("u-1", true)] {
            let transport = Relay([other, FakeAccounts.login(name, uuid: "u-1")], login: Self.login)
            let ran = await run(["usage"], transport: transport, program: UnattendedWorld.hosted)
            XCTAssertEqual(ran.code, 0, ran.stderr)
            XCTAssertEqual(ran.stdout.contains("🔑 \(name) "), marked, ran.stdout)
            XCTAssertEqual(ran.stdout.contains("🔑"), marked, ran.stdout)
            XCTAssertEqual(transport.operations.all, ["usage"])
        }
    }

    private func answer(_ accounts: [ClaudeSavedAccount]) async throws -> NSDictionary {
        let ran = await run(["which", "--json"], accounts)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(ran.stdout.utf8)) as? NSDictionary)
    }

    private func run(
        _ arguments: [String], _ accounts: [ClaudeSavedAccount]
    ) async -> (code: Int32, stdout: String, stderr: String) {
        let live = FakeLiveLogin(
            identity: Self.login, credential: ClaudeOAuthCredential(accessToken: "live", refreshToken: "live-refresh"))
        let engine = FakeAccounts.engine(vault: FakeVault(accounts), live: live)
        return await run(
            arguments, transport: ClaudeInProcessTransport(
                engine: engine, program: .claudeAccounts, send: StandInProbe().send), program: .claudeAccounts)
    }

    private func run(
        _ arguments: [String], transport: any ClaudeAccountsTransport, program: ClaudeCommandProgram
    ) async -> (code: Int32, stdout: String, stderr: String) {
        let out = FakeLog(), err = FakeLog()
        let code = await ClaudeCommandRun.run(
            arguments: arguments, program: program, transport: transport,
            terminal: NoEmailTerminal(),
            stdout: ClaudeOutput { out.append($0) }, stderr: ClaudeOutput { err.append($0) },
            now: { FakeAccounts.now })
        return (code, out.all.joined(), err.all.joined())
    }
}

/// A daemon's transport, with every request written down.
private struct Relay: ClaudeAccountsTransport {
    let operations = FakeLog()
    private let base: ClaudeInProcessTransport

    init(_ accounts: [ClaudeSavedAccount], login: ClaudeLoginIdentity) {
        base = ClaudeInProcessTransport(
            engine: FakeAccounts.engine(vault: FakeVault(accounts), live: FakeLiveLogin(identity: login)),
            program: UnattendedWorld.hosted, send: StandInProbe().send)
    }

    func send(
        _ request: ClaudeAccountsWire.ClaudeAccountRequestDTO
    ) async -> Result<ClaudeAccountsWire.ClaudeAccountResponseDTO, ClaudeAccountsTransportError> {
        operations.append(request.operation.rawValue)
        return await base.send(request)
    }

    func machineLoginIdentity() async throws -> ClaudeLoginIdentity { try await base.machineLoginIdentity() }
}

/// An unpinned process on that Mac, as `ProcessTerminal` would report it.
private struct NoEmailTerminal: ClaudeTerminal {
    var pinnedToken: String? { nil }
    var stdinIsTTY: Bool { false }
    var stdoutIsTTY: Bool { false }
    var hasControllingTerminal: Bool { false }
    var hasShellWrapper: Bool { false }
    var machineLogin: String { "" }
    var hasMachineLogin: Bool { true }
    func accountName(forToken token: String) -> String { "" }
    func readLine(prompt: String) -> String? { nil }
    func confirm(prompt: String) -> Bool { false }
    func readSecret(prompt: String) -> String? { nil }
    func readStdin() -> String { "" }
    func execClaude(path: String, token: String, account: String, arguments: [String]) -> String {
        "not started in a test"
    }
}
