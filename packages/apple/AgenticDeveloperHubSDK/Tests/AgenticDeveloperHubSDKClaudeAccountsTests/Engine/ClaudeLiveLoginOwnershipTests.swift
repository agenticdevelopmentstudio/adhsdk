import AgenticDeveloperHubSDK
@testable import AgenticDeveloperHubSDKClaudeAccounts
import XCTest

/// Whose login Claude Code's keychain item holds, when `~/.claude.json` may
/// name somebody else. Claude Code writes the two apart, so between the writes,
/// or after a crash there, the name is wrong; whatever is then filed under it
/// replaces a refresh token that exists nowhere else.
final class ClaudeLiveLoginOwnershipTests: XCTestCase {

    private let ann = "a@x.com", bob = "b@x.com", cat = "c@x.com"

    /// A pair whose access token expires `hours` after now.
    private func pair(_ token: String, hours: Double = 8) -> ClaudeOAuthCredential {
        ClaudeOAuthCredential(
            accessToken: "access-\(token)", refreshToken: "refresh-\(token)",
            expiresAt: (FakeAccounts.now.timeIntervalSince1970 + hours * 3600) * 1000)
    }

    private func login(_ name: String, _ oauth: ClaudeOAuthCredential, unattended: Bool = false) -> ClaudeSavedAccount {
        ClaudeSavedAccount(
            name: name, kind: .oauth, identity: name, accountUUID: "uuid-\(name)", oauth: oauth,
            configAccount: name, unattended: unattended)
    }

    /// The three ways another account can stand in the saved records while its
    /// new login is in the item: not there, there with an earlier token, there.
    private var bobsRecords: [[ClaudeSavedAccount]] {
        [[], [login(bob, pair("b-old", hours: 1))], [login(bob, pair("b-new"))]]
    }

    private func assertThrows(
        _ expected: ClaudeLiveLoginError, file: StaticString = #filePath, line: UInt = #line,
        _ body: () async throws -> Void
    ) async {
        do {
            try await body()
            XCTFail("nothing was thrown", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? ClaudeLiveLoginError, expected, "\(error)", file: file, line: line)
        }
    }

    // MARK: - The sync

    func testASyncBetweenClaudeCodesTwoWritesFilesNothingItemFirst() async throws {
        for bobs in bobsRecords {
            let mac = FakeMachine(names: ann, holds: pair("b-new"), saved: [login(ann, pair("a", hours: 1))] + bobs)
            mac.whileSettling = [{ $0.name("b@x.com") }]
            let synced = try await mac.sync()
            XCTAssertNil(synced)
            XCTAssertEqual(mac.saved(ann), pair("a", hours: 1), "another account's login was filed over this one")
            XCTAssertEqual(mac.saved(bob), bobs.first?.oauth)
            XCTAssertEqual(mac.login, pair("b-new"))
            XCTAssertEqual(mac.writes, [])
        }
    }

    /// The file says Bob while the item still holds Ann's login, which nothing saved.
    func testASyncBetweenClaudeCodesTwoWritesFilesOnlyTheLoginThatLandsFileFirst() async throws {
        let mac = FakeMachine(names: bob, holds: pair("a-unsaved"), saved: [login(bob, pair("b-old", hours: 1))])
        let new = pair("b-new")
        mac.whileSettling = [{ $0.hold(new) }]
        let synced = try await mac.sync()
        XCTAssertEqual(synced?.oauth, new)
        XCTAssertEqual(mac.saved(bob), new)
        XCTAssertEqual(mac.writes, ["write oauth:b@x.com"], "the login still in the item was filed first")
    }

    func testASyncFileFirstLeavesASavedLoginInTheItemAlone() async throws {
        let mac = FakeMachine(
            names: bob, holds: pair("a"), saved: [login(ann, pair("a")), login(bob, pair("b-old", hours: 1))])
        let synced = try await mac.sync()
        XCTAssertNil(synced)
        XCTAssertEqual(mac.writes, [])
        XCTAssertEqual(mac.timesWaited, 0, "a round has nothing to wait for: the record says whose it is")
    }

    func testAFileRewrittenRightAfterTheItemWasReadStopsTheSync() async throws {
        let mac = FakeMachine(names: ann, holds: pair("b-new"), saved: [login(ann, pair("a", hours: 1))])
        mac.afterItemRead = [{ $0.name("b@x.com") }]
        let synced = try await mac.sync()
        XCTAssertNil(synced)
        XCTAssertEqual(mac.writes, [])
        XCTAssertEqual(mac.timesWaited, 0)
    }

    /// An earlier login of Ann's own, or a login of Bob's that nothing saved:
    /// the tokens don't say, so neither side is written.
    func testANewerSavedLoginIsNotInstalledWithoutProofOfWhoseTheItemIs() async throws {
        let mac = FakeMachine(names: ann, holds: pair("b-unsaved", hours: 2), saved: [login(ann, pair("a", hours: 6))])
        let synced = try await mac.sync()
        XCTAssertNil(synced)
        XCTAssertEqual(mac.login, pair("b-unsaved", hours: 2), "a login saved nowhere was overwritten")
        XCTAssertEqual(mac.saved(ann), pair("a", hours: 6))
    }

    func testANewerSavedLoginIsInstalledOverAnEarlierPairOfTheSameLogin() async throws {
        var newer = pair("a", hours: 6)
        newer.accessToken = "access-later"
        let mac = FakeMachine(names: ann, holds: pair("a", hours: 1), saved: [login(ann, newer)])
        let synced = try await mac.sync()
        XCTAssertEqual(synced?.oauth, newer)
        XCTAssertEqual(mac.login, newer)
        XCTAssertTrue(mac.keepsTheOtherLogins)
        XCTAssertEqual(mac.writes, [])
        XCTAssertEqual(mac.timesWaited, 0)
    }

    /// The records the round read were all of them; the read before the write isn't.
    func testAPartialReadOfTheSavedRecordsStopsTheSync() async throws {
        let mac = FakeMachine(names: ann, holds: pair("a-new"), saved: [login(ann, pair("a", hours: 1))])
        mac.vault.partialFailure = Locked()
        let synced = try await mac.sync()
        XCTAssertNil(synced)
        XCTAssertEqual(mac.writes, [])
    }

    func testClaudeCodesOwnRefreshIsFiledAfterOneWait() async throws {
        let mac = FakeMachine(
            names: ann, holds: pair("a-new"),
            saved: [login(ann, pair("a", hours: 1), unattended: true), login(bob, pair("b"))])
        let synced = try await mac.sync()
        XCTAssertEqual(synced?.oauth, pair("a-new"))
        XCTAssertEqual(mac.vault.account("oauth:a@x.com")?.unattended, true)
        XCTAssertEqual(mac.saved(bob), pair("b"))
        XCTAssertEqual(mac.timesWaited, 1)
        XCTAssertEqual(mac.timesReplaced, 0)
    }

    func testALoginAlreadyInStepCostsNothing() async throws {
        let mac = FakeMachine(names: ann, holds: pair("a"), saved: [login(ann, pair("a"))])
        let synced = try await mac.sync()
        XCTAssertEqual(synced?.oauth, pair("a"))
        XCTAssertEqual(mac.timesWaited, 0)
        XCTAssertEqual(mac.vault.log?.all, ["read"], "the round's own read, and no other")
    }

    /// Two records of one account are one owner: the sibling's copy of the token
    /// is this account's, not somebody else's.
    func testARenamedSecondRecordOfTheSameAccountIsNotAnotherAccount() async throws {
        var sibling = login(ann, pair("a-new"))
        sibling.name = "work"
        let mac = FakeMachine(names: ann, holds: pair("a-new"), saved: [login(ann, pair("a", hours: 1)), sibling])
        let synced = try await mac.sync()
        XCTAssertEqual(synced?.name, ann)
        XCTAssertEqual(mac.saved(ann), pair("a-new"))
        XCTAssertEqual(mac.timesWaited, 0)
    }

    // MARK: - A crash between the two writes of a switch

    private func crashed() -> FakeMachine {
        FakeMachine(
            names: ann, holds: pair("b-new"),
            saved: [login(ann, pair("a", hours: 1)), login(bob, pair("b-new")), login(cat, pair("c"))])
    }

    func testAfterACrashNothingIsFiledUnderTheNameTheFileStillHas() async throws {
        let mac = crashed()
        let synced = try await mac.sync()
        XCTAssertNil(synced)
        await assertThrows(.anotherAccounts(holder: bob, named: ann)) { _ = try await mac.engine.saveLogin() }
        XCTAssertEqual(mac.writes, [])
        XCTAssertEqual(mac.saved(ann), pair("a", hours: 1))
    }

    func testAfterACrashASwitchToTheLoginInTheItemPutsTheNameRight() async throws {
        let mac = crashed()
        let outcome = try await mac.engine.switchTo(account: bob)
        XCTAssertEqual(outcome, .switched)
        XCTAssertEqual(mac.file, bob)
        XCTAssertEqual(mac.login, pair("b-new"))
        XCTAssertEqual(mac.refresher.calls, 0)
        XCTAssertEqual(mac.writes, [])
    }

    /// The login in the item is saved already, so nothing is lost by replacing it.
    func testAfterACrashASwitchToAThirdAccountLosesNoLogin() async throws {
        let mac = crashed()
        _ = try await mac.engine.switchTo(account: cat)
        XCTAssertEqual(mac.file, cat)
        XCTAssertEqual(mac.login?.refreshToken, "refresh-1")
        XCTAssertEqual(mac.saved(ann), pair("a", hours: 1))
        XCTAssertEqual(mac.saved(bob), pair("b-new"))
    }

    // MARK: - A switch

    func testAnOrdinarySwitchWaitsForNothing() async throws {
        let mac = FakeMachine(names: ann, holds: pair("a"), saved: [login(ann, pair("a")), login(bob, pair("b"))])
        let outcome = try await mac.engine.switchTo(account: bob)
        XCTAssertEqual(outcome, .switched)
        XCTAssertEqual(mac.file, bob)
        XCTAssertEqual(mac.login?.refreshToken, "refresh-1")
        XCTAssertTrue(mac.keepsTheOtherLogins)
        XCTAssertEqual(mac.saved(ann), pair("a"))
        XCTAssertEqual(mac.timesWaited, 0)
    }

    func testASwitchFilesWhatClaudeCodeRefreshedAndWaitsOnce() async throws {
        let mac = FakeMachine(
            names: ann, holds: pair("a-new"), saved: [login(ann, pair("a", hours: 1)), login(bob, pair("b"))])
        _ = try await mac.engine.switchTo(account: bob)
        XCTAssertEqual(mac.saved(ann), pair("a-new"))
        XCTAssertEqual(mac.file, bob)
        XCTAssertEqual(mac.timesWaited, 1)
    }

    func testASwitchFilesWhatClaudeCodeRefreshedWhileTheTargetWasRenewed() async throws {
        let mac = FakeMachine(names: ann, holds: pair("a"), saved: [login(ann, pair("a")), login(bob, pair("b"))])
        let later = pair("a-later", hours: 9), renewed = pair("b-renewed")
        _ = try await mac.engine.switchTo(account: bob) { _ in
            mac.hold(later)
            return .refreshed(renewed)
        }
        XCTAssertEqual(mac.saved(ann), later)
        XCTAssertEqual(mac.login, renewed)
        XCTAssertEqual(mac.file, bob)
    }

    func testASwitchBetweenClaudeCodesTwoWritesChangesNothing() async throws {
        for bobs in bobsRecords {
            let mac = FakeMachine(
                names: ann, holds: pair("b-new"),
                saved: [login(ann, pair("a", hours: 1)), login(cat, pair("c"))] + bobs)
            mac.whileSettling = [{ $0.name("b@x.com") }]
            await assertThrows(.changing) { _ = try await mac.engine.switchTo(account: self.cat) }
            XCTAssertEqual(mac.login, pair("b-new"))
            XCTAssertEqual(mac.saved(ann), pair("a", hours: 1))
            XCTAssertEqual(mac.writes, [])
            XCTAssertEqual(mac.refresher.calls, 0, "refused after spending the target's refresh token")
        }
    }

    func testALoginThatLandsWhileTheTargetIsRenewedIsNotOverwritten() async throws {
        let mac = FakeMachine(names: ann, holds: pair("a"), saved: [login(ann, pair("a")), login(cat, pair("c"))])
        let new = pair("b-new"), renewed = pair("c-renewed")
        await assertThrows(.changing) {
            _ = try await mac.engine.switchTo(account: self.cat) { _ in
                mac.hold(new)
                mac.name("b@x.com")
                return .refreshed(renewed)
            }
        }
        XCTAssertEqual(mac.login, new)
        XCTAssertEqual(mac.file, bob)
        XCTAssertEqual(mac.saved(ann), pair("a"))
        XCTAssertEqual(mac.saved(cat), renewed, "the renewed login is kept for the next try")
    }

    func testASwitchNeverReplacesAnEarlierLoginItCannotPlace() async throws {
        let mac = FakeMachine(
            names: ann, holds: pair("b-unsaved", hours: 2),
            saved: [login(ann, pair("a", hours: 6)), login(cat, pair("c"))])
        await assertThrows(.savedCopyNewer(ann)) { _ = try await mac.engine.switchTo(account: self.cat) }
        XCTAssertEqual(mac.login, pair("b-unsaved", hours: 2))
        XCTAssertEqual(mac.saved(ann), pair("a", hours: 6))
        XCTAssertEqual(mac.refresher.calls, 0)
    }

    func testASwitchWithAPartialReadChangesNothing() async throws {
        let mac = FakeMachine(names: ann, holds: pair("a-new"), saved: [login(ann, pair("a")), login(bob, pair("b"))])
        mac.vault.partialFailure = Locked()
        for saves in [false, true] {
            do {
                if saves {
                    _ = try await mac.engine.saveLogin()
                } else {
                    _ = try await mac.engine.switchTo(account: bob)
                }
                XCTFail("it went ahead")
            } catch { XCTAssertTrue(error is Locked, "\(error)") }
        }
        XCTAssertEqual(mac.writes, [])
        XCTAssertEqual(mac.login, pair("a-new"))
    }

    func testAFileThatCannotBeWrittenPutsTheItemBack() async throws {
        let mac = FakeMachine(names: ann, holds: pair("a"), saved: [login(ann, pair("a")), login(bob, pair("b"))])
        mac.installFailure = Locked()
        do {
            _ = try await mac.engine.switchTo(account: bob)
            XCTFail("it went ahead")
        } catch { XCTAssertTrue(error is Locked, "\(error)") }
        XCTAssertEqual(mac.login, pair("a"))
        XCTAssertEqual(mac.file, ann)
    }

    // MARK: - Saving the login

    func testASaveBetweenClaudeCodesTwoWritesSavesTheLoginThatLandsItemFirst() async throws {
        for bobs in bobsRecords.prefix(2) {
            let mac = FakeMachine(names: ann, holds: pair("b-new"), saved: [login(ann, pair("a", hours: 1))] + bobs)
            mac.whileSettling = [{ $0.name("b@x.com") }]
            let saved = try await mac.engine.saveLogin()
            XCTAssertEqual(saved.name, bob)
            XCTAssertEqual(saved.configAccount, bob)
            XCTAssertEqual(mac.saved(bob), pair("b-new"))
            XCTAssertEqual(mac.saved(ann), pair("a", hours: 1))
            XCTAssertEqual(mac.writes, ["write oauth:b@x.com"])
        }
    }

    /// Ann's login is still in the item, saved or not, when the file says Bob.
    func testASaveBetweenClaudeCodesTwoWritesSavesTheLoginThatLandsFileFirst() async throws {
        for anns in [[], [login(ann, pair("a"))]] {
            let mac = FakeMachine(names: bob, holds: pair("a"), saved: anns + [login(bob, pair("b-old", hours: 1))])
            let new = pair("b-new")
            mac.whileSettling = [{ $0.hold(new) }]
            let saved = try await mac.engine.saveLogin()
            XCTAssertEqual(saved.oauth, new)
            XCTAssertEqual(mac.saved(ann), anns.first?.oauth)
            XCTAssertEqual(mac.writes, ["write oauth:b@x.com"])
        }
    }

    func testALoginThatNeverSettlesIsNotSaved() async throws {
        let mac = FakeMachine(names: ann, holds: pair("0"), saved: [login(ann, pair("a", hours: 1))])
        mac.whileSettling = (1...9).map { turn in
            let next = pair("\(turn)")
            return { $0.hold(next) }
        }
        await assertThrows(.changing) { _ = try await mac.engine.saveLogin() }
        XCTAssertEqual(mac.writes, [])
        XCTAssertLessThanOrEqual(mac.timesWaited, 2)
    }

    func testASaveOfAnotherAccountsTokenIsRefusedWhoeverTheFileNames() async throws {
        for name in [ann, ""] {
            let mac = FakeMachine(names: name, holds: pair("b"), saved: [login(ann, pair("a")), login(bob, pair("b"))])
            await assertThrows(.anotherAccounts(holder: bob, named: name)) { _ = try await mac.engine.saveLogin() }
            XCTAssertEqual(mac.writes, [])
        }
    }

    func testAnOrdinarySaveStoresANewLoginAndUpdatesASavedOne() async throws {
        let new = FakeMachine(names: ann, holds: pair("a"), saved: [login(bob, pair("b"))])
        let first = try await new.engine.saveLoginReporting()
        XCTAssertFalse(first.wasSaved)
        XCTAssertEqual(new.saved(ann), pair("a"))

        let known = FakeMachine(
            names: ann, holds: pair("a-new"), saved: [login(ann, pair("a", hours: 1), unattended: true)])
        let second = try await known.engine.saveLoginReporting()
        XCTAssertTrue(second.wasSaved)
        XCTAssertEqual(known.saved(ann), pair("a-new"))
        XCTAssertTrue(second.account.unattended)
    }

    func testASaveNeverReplacesANewerSavedLogin() async throws {
        let mac = FakeMachine(names: ann, holds: pair("other", hours: 2), saved: [login(ann, pair("a", hours: 6))])
        await assertThrows(.savedCopyNewer(ann)) { _ = try await mac.engine.saveLogin() }
        XCTAssertEqual(mac.saved(ann), pair("a", hours: 6))

        var newer = pair("a", hours: 6)
        newer.accessToken = "access-later"
        let same = FakeMachine(names: ann, holds: pair("a", hours: 1), saved: [login(ann, newer)])
        let saved = try await same.engine.saveLogin()
        XCTAssertEqual(saved.oauth, newer)
    }

    /// Nobody is named, so nothing says the login under this Mac's user name is
    /// the same account's as the one in the item.
    func testALoginNobodyIsNamedForReplacesNoOther() async throws {
        let mac = FakeMachine(names: "", holds: pair("one"), saved: [])
        _ = try await mac.engine.saveLogin()
        _ = try await mac.engine.saveLogin()
        XCTAssertEqual(mac.saved(NSUserName()), pair("one"))
        mac.hold(pair("two"))
        await assertThrows(.nobodyNamed(NSUserName())) { _ = try await mac.engine.saveLogin() }
        XCTAssertEqual(mac.saved(NSUserName()), pair("one"))
    }

    // MARK: - What is said

    /// The refusals go to people and logs: they name accounts and hold no token.
    func testTheRefusalsSayWhatToDoAndHoldNoToken() async throws {
        let mac = crashed()
        do {
            _ = try await mac.engine.saveLogin()
            XCTFail("it went ahead")
        } catch {
            let text = error.localizedDescription
            XCTAssertTrue(text.contains(bob) && text.contains(ann), text)
            XCTAssertFalse(text.contains("access-") || text.contains("refresh-"), text)
        }
        for error in [ClaudeLiveLoginError.changing, .savedCopyNewer(ann), .nobodyNamed("me"),
                      .anotherAccounts(holder: bob, named: "")] {
            XCTAssertTrue(error.localizedDescription.contains("again"), error.localizedDescription)
        }
    }
}

private struct Locked: Error {}
