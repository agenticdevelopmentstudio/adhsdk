import AgenticDeveloperHubSDK
@testable import AgenticDeveloperHubSDKClaudeAccounts
@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import Security
import XCTest

/// A read of the saved accounts that missed some of them. A record that was
/// read is used; nothing is concluded from one that wasn't, and nothing changes.
final class ClaudePartialReadTests: XCTestCase {

    private typealias Collected = ClaudeAccountKeychainStore.Collected
    private typealias Row = ClaudeAccountKeychainStore.Row

    // MARK: - What two reads come to

    private func row(_ account: ClaudeSavedAccount) throws -> Row {
        (account: account.itemKey, data: try JSONEncoder().encode(account))
    }

    private func refusal(_ status: OSStatus, _ location: ClaudeKeychainLocation) -> ClaudeKeychain.KeychainError {
        .init(status: status, operation: "read the saved accounts", location: location)
    }

    private func collect(
        login: Result<[Row], any Error> = .success([]), shared: Result<[Row], any Error> = .success([]),
        left: Result<[String], any Error> = .success([])
    ) -> Collected {
        Collected([.login: login, .shared: shared], leftBehind: left, protectsLogins: true)
    }

    private func status(_ collected: Collected) -> OSStatus? {
        (collected.failure as? ClaudeKeychain.KeychainError)?.status
    }

    func testTwoWholeReadsHaveNoFailure() throws {
        let collected = collect(
            login: .success([try row(FakeAccounts.login("a@x.com"))]),
            shared: .success([try row(FakeAccounts.setupToken("a@x.com"))]))
        XCTAssertNil(collected.failure)
        XCTAssertEqual(collected.found.map(\.itemKey), ["oauth:a@x.com", "long-lived:a@x.com"])
    }

    func testARefusedLocationIsReportedBesideTheOthersRecords() throws {
        let noTokens = collect(
            login: .success([try row(FakeAccounts.login("a@x.com"))]),
            shared: .failure(refusal(errSecInteractionNotAllowed, .shared)))
        XCTAssertEqual(noTokens.found.map(\.itemKey), ["oauth:a@x.com"])
        XCTAssertEqual(status(noTokens), errSecInteractionNotAllowed)
        XCTAssertFalse(noTokens.sharedReachable)
        XCTAssertTrue(noTokens.loginReachable)

        let noLogins = collect(
            login: .failure(refusal(errSecAuthFailed, .login)),
            shared: .success([try row(FakeAccounts.setupToken("a@x.com"))]))
        XCTAssertEqual(noLogins.found.map(\.itemKey), ["long-lived:a@x.com"])
        XCTAssertEqual(status(noLogins), errSecAuthFailed)
        XCTAssertFalse(noLogins.loginReachable)
    }

    /// A build without the entitlement never kept anything there.
    func testALocationWithNoEntitlementIsNotAFailure() {
        let collected = collect(shared: .failure(refusal(errSecMissingEntitlement, .shared)))
        XCTAssertNil(collected.failure)
        XCTAssertFalse(collected.sharedReachable)
    }

    func testALoginLeftInTheFileKeychainIsMissingUntilItHasAProtectedCopy() throws {
        let missing = collect(left: .success(["oauth:a@x.com"]))
        XCTAssertEqual(
            missing.failure as? ClaudeKeychain.LoginsLeftBehind, .init(itemKeys: ["oauth:a@x.com"]))
        XCTAssertFalse(missing.loginReachable)

        let copied = collect(
            login: .success([try row(FakeAccounts.login("a@x.com"))]), left: .success(["oauth:a@x.com"]))
        XCTAssertNil(copied.failure)
        let tokenCopied = collect(
            shared: .success([try row(FakeAccounts.setupToken("a@x.com"))]), left: .success(["long-lived:a@x.com"]))
        XCTAssertNil(tokenCopied.failure)
        // In iCloud Keychain a login may be another Mac's.
        let elsewhere = collect(
            shared: .success([try row(FakeAccounts.login("a@x.com"))]), left: .success(["oauth:a@x.com"]))
        XCTAssertNotNil(elsewhere.failure)
    }

    func testAFileKeychainThatCannotBeListedIsAFailure() {
        XCTAssertEqual(
            status(collect(left: .failure(refusal(errSecInteractionNotAllowed, .login)))),
            errSecInteractionNotAllowed)
    }

    /// The copy it would write over may be the newer one.
    func testNothingIsClaimedFromICloudWhileThisMacsLoginsAreUnread() {
        let account = FakeAccounts.login("a@x.com")
        let shared = ClaudeAccountKeychainStore.Located(account: account, location: .shared, itemKey: account.itemKey)
        let placement = ClaudeAccountKeychainStore.Placement(
            of: [shared], sharedReachable: true, loginReachable: false) {
            ClaudeLoginIdentity(email: "a@x.com", uuid: "")
        }
        XCTAssertTrue(placement.moving.isEmpty)
        XCTAssertTrue(placement.settled.isEmpty)
    }

    // MARK: - The engine

    /// One marked login was read, and something else was not.
    private func world() -> (vault: FakeVault, engine: ClaudeAccountEngine) {
        let vault = FakeVault([FakeAccounts.login("a@x.com", unattended: true)], log: FakeLog())
        vault.partialFailure = Locked()
        let live = FakeLiveLogin(
            identity: ClaudeLoginIdentity(email: "b@x.com", uuid: ""),
            credential: ClaudeOAuthCredential(accessToken: "live", refreshToken: "live-refresh"))
        return (vault, FakeAccounts.engine(vault: vault, live: live))
    }

    private func assertLocked(
        _ what: String, file: StaticString = #filePath, line: UInt = #line, _ body: () async throws -> Void
    ) async {
        do {
            try await body()
            XCTFail("\(what) went ahead", file: file, line: line)
        } catch {
            XCTAssertTrue(error is Locked, "\(what): \(error)", file: file, line: line)
        }
    }

    func testNothingIsChangedFromAPartialRead() async {
        let (vault, engine) = world()
        await assertLocked("saving a token") { _ = try await engine.saveToken(name: "a@x.com", token: "t") }
        await assertLocked("saving the login") { _ = try await engine.saveLogin() }
        await assertLocked("marking") { _ = try await engine.setUnattended(true, account: "a@x.com") }
        await assertLocked("unmarking") { _ = try await engine.setUnattended(false, account: "a@x.com") }
        await assertLocked("switching") { _ = try await engine.switchTo(account: "a@x.com") }
        XCTAssertFalse(vault.log?.all.contains { $0.hasPrefix("write") } ?? true)
    }

    /// Whether every record took the mark is a claim about every record.
    func testAMarkThatCannotAllBeReadBackIsNotClaimed() async {
        let vault = FakeVault([FakeAccounts.login("a@x.com")])
        vault.onRead = { if $0 == 2 { vault.partialFailure = Locked() } }
        let engine = FakeAccounts.engine(vault: vault)
        await assertLocked("marking") { _ = try await engine.setUnattended(true, account: "a@x.com") }
    }

    func testARecordThatWasReadIsUsed() async throws {
        let (_, engine) = world()
        let token = await engine.token(itemKey: "oauth:a@x.com", minimumLifetime: 60)
        XCTAssertEqual(token, .token("access-a@x.com"))
        let revealed = try await engine.revealToken(itemKey: "oauth:a@x.com")
        XCTAssertEqual(revealed, "access-a@x.com")
        let name = try await engine.accountName(holdingToken: "access-a@x.com")
        XCTAssertEqual(name, "a@x.com")
    }

    func testARecordThatWasNotReadIsNotSaidToBeMissing() async {
        let (_, engine) = world()
        await assertLocked("a refresh") { _ = try await engine.refresh(itemKey: "oauth:c@x.com", ensuringLifetime: 0) }
        await assertLocked("revealing") { _ = try await engine.revealToken(itemKey: "oauth:c@x.com") }
        await assertLocked("naming") { _ = try await engine.accountName(holdingToken: "a-stranger") }
        let token = await engine.token(itemKey: "oauth:c@x.com", minimumLifetime: 60)
        XCTAssertEqual(token, .unavailable)
    }

    func testAListingSaysItIsPartialAndACompleteOneIsRefused() async throws {
        let (_, engine) = world()
        let listing = try await engine.listing()
        XCTAssertEqual(listing.accounts.map(\.name), ["a@x.com"])
        XCTAssertTrue(listing.readFailure is Locked)
        await assertLocked("a complete listing") { _ = try await engine.completeListing() }
    }

    func testTheCommandsRequestsFailWithTheKeychainsError() async {
        let (vault, engine) = world()
        let transport = ClaudeInProcessTransport(engine: engine, send: StandInProbe().send)
        let requests: [ClaudeAccountsWire.ClaudeAccountRequestDTO] = [
            .init(operation: .saved), .init(operation: .usage), .init(operation: .saveLogin),
            .init(operation: .forget, account: "c@x.com"), .init(operation: .switchLogin, account: "a@x.com"),
            .init(operation: .saveToken, account: "a@x.com", token: "t")
        ]
        for request in requests {
            let reply = await transport.send(request)
            XCTAssertEqual(reply.failure, .refused("The keychain is locked."), "\(request.operation)")
        }
        let states = await transport.accountStates()
        XCTAssertEqual(states.failure, .refused("The keychain is locked."))
        let unmarked = await transport.setUnattended(false, account: "a@x.com")
        XCTAssertEqual(unmarked.failure, .refused("The keychain is locked."))
        let owner = await transport.owner(ofToken: "a-stranger")
        XCTAssertEqual(owner, .unknown)
        XCTAssertFalse(vault.log?.all.contains { $0.hasPrefix("write") || $0.hasPrefix("delete") } ?? true)
    }
}

private struct Locked: LocalizedError {
    var errorDescription: String? { "The keychain is locked." }
}

private extension Result {
    var failure: Failure? {
        guard case .failure(let failure) = self else { return nil }
        return failure
    }
}
