import XCTest
import Security
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKAgents

/// Phase 10 round 2, finding 3: the shared group's location reads through a
/// throwing `read(forAccount:)`, so a Keychain failure is never an absent
/// secret, and `RecoveringKeychainLocation` passes it over instead of copying
/// an older value or marking the account searched. Every Keychain here is a
/// fake `SecItemCopyMatching`; nothing reaches the real one.
final class SharedGroupAIProviderKeychainReadTests: XCTestCase {

    private static let group = "TEAMID." + SharedGroupAIProviderKeychain.groupName

    func test_10_r2_3_k_aKeychainFailureThrowsAndIsNotAnAbsentSecret() {
        let keychain = SharedGroupAIProviderKeychain(
            accessGroup: Self.group, copyMatching: FakeItemCopier(status: errSecInteractionNotAllowed).copier)
        XCTAssertThrowsError(try keychain.read(forAccount: "aiplugin.config.key")) { error in
            XCTAssertEqual(error as? KeychainReadError, KeychainReadError(status: errSecInteractionNotAllowed))
        }
        XCTAssertNil(keychain.value(forAccount: "aiplugin.config.key"))
    }

    func test_10_r2_3_k_aMissingItemReadsAsNilAndAFoundOneAsItsValue() throws {
        let missing = SharedGroupAIProviderKeychain(
            accessGroup: Self.group, copyMatching: FakeItemCopier(status: errSecItemNotFound).copier)
        XCTAssertNil(try missing.read(forAccount: "aiplugin.config.key"))

        let found = SharedGroupAIProviderKeychain(
            accessGroup: Self.group, copyMatching: FakeItemCopier(status: errSecSuccess, value: "sk-1").copier)
        XCTAssertEqual(try found.read(forAccount: "aiplugin.config.key"), "sk-1")
        XCTAssertEqual(found.value(forAccount: "aiplugin.config.key"), "sk-1")
    }

    func test_10_r2_3_k_aFailedOldSharedGroupReadLeavesTheAccountToSearchAgain() {
        let current = FakeAIProviderSecretKeychain()
        let oldShared = FakeItemCopier(status: errSecInteractionNotAllowed, value: "sk-shared")
        let location = RecoveringKeychainLocation(
            current: current,
            retired: [ReadOnlyKeychainLocation(SharedGroupAIProviderKeychain(
                accessGroup: Self.group, copyMatching: oldShared.copier))])

        XCTAssertNil(location.value(forAccount: "aiplugin.config.key"))
        XCTAssertNil(current.item("aiplugin.config.key"))

        oldShared.status = errSecSuccess
        XCTAssertEqual(location.value(forAccount: "aiplugin.config.key"), "sk-shared",
                       "a failed read is not a search: the next read recovers the secret")
        XCTAssertEqual(current.item("aiplugin.config.key"), "sk-shared")
    }
}
