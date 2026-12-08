@testable import AgenticDeveloperHubSDKClaudeAccounts
import Security
import XCTest

/// The move of saved logins out of the file-based keychain must see only that
/// keychain. A query without `kSecUseDataProtectionKeychain: false` matches
/// data-protection items too, and the move then deleted every saved login it
/// had already moved there.
final class ClaudeKeychainFileQueryTests: XCTestCase {

    private let service = "claude-accounts-test-file-query"

    func testTheFileKeychainQueryExcludesTheDataProtectionKeychain() {
        let query = ClaudeKeychain.fileKeychainQuery(service: service)
        XCTAssertEqual(
            query[kSecUseDataProtectionKeychain as String] as? Bool, false,
            "absent matches data-protection items too; it must be false")
    }

    func testTheFileKeychainQueryNamesOnlyLocalGenericPasswordsOfTheService() {
        let query = ClaudeKeychain.fileKeychainQuery(service: service)
        XCTAssertEqual(query[kSecClass as String] as? String, kSecClassGenericPassword as String)
        XCTAssertEqual(query[kSecAttrService as String] as? String, service)
        XCTAssertEqual(query[kSecAttrSynchronizable as String] as? Bool, false)
        XCTAssertNil(query[kSecAttrAccount as String], "the listing covers every account")
    }
}
