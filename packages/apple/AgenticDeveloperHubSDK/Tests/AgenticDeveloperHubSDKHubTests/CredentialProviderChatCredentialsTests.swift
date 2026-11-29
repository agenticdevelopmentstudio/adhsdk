import AgenticDeveloperHubAuth
import AgenticDeveloperHubSDK
import XCTest
@testable import AgenticDeveloperHubSDKHubAuth

final class CredentialProviderChatCredentialsTests: XCTestCase {
    func testReturnsTheStoredToken() async {
        let store = InMemoryCredentialStore(Credentials(token: "tok-1", kind: .jwt))
        let credentials = CredentialProviderChatCredentials(store)
        let token = await credentials.bearerToken()
        XCTAssertEqual(token, "tok-1")
    }

    func testReturnsNilWhenSignedOut() async {
        let credentials = CredentialProviderChatCredentials(InMemoryCredentialStore())
        let token = await credentials.bearerToken()
        XCTAssertNil(token)
    }

    func testReadsTheCurrentTokenEachTime() async {
        let store = InMemoryCredentialStore(Credentials(token: "old", kind: .apiToken))
        let credentials = CredentialProviderChatCredentials(store)
        store.save(Credentials(token: "new", kind: .apiToken))
        let token = await credentials.bearerToken()
        XCTAssertEqual(token, "new")
    }
}
