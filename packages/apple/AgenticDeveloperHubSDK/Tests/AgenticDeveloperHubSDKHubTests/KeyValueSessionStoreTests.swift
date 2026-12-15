import AgenticDeveloperHubAuth
import Foundation
import XCTest
@testable import AgenticDeveloperHubSDKHubAuth

/// `KeyValueSessionStore`: a hub session kept as three items in a store the
/// caller supplies. Two stores over one set of items are two apps of an
/// application suite over its shared secure location (criterion 3.3.10):
/// signing in through one is signed in for the other, and signing out in
/// either signs both out.
final class KeyValueSessionStoreTests: XCTestCase {

    /// The items, thread-safe as the suite's in-memory keychain is.
    private final class Items: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [String: String] = [:]

        var all: [String: String] { lock.withLock { values } }

        var store: KeyValueSessionStore {
            KeyValueSessionStore(items: .init(
                get: { [self] key in lock.withLock { values[key] } },
                set: { [self] value, key in lock.withLock { values[key] = value } },
                delete: { [self] key in _ = lock.withLock { values.removeValue(forKey: key) } }))
        }
    }

    /// 3.3.10: a session saved through A is B's; signing out in either signs
    /// both out.
    func test_3_3_10_sessionSharedBetweenTwoStores() {
        let items = Items()
        let appA = items.store
        let appB = items.store
        XCTAssertNil(appB.currentSession())
        let session = HubSession(credentials: Credentials(token: "t1", kind: .jwt), refreshToken: "r1")
        appA.save(session)
        XCTAssertEqual(appB.currentSession(), session)
        appB.clear()
        XCTAssertNil(appA.currentSession())
        appA.save(session)
        appA.clear()
        XCTAssertNil(appB.currentSession())
        XCTAssertTrue(items.all.isEmpty)
    }

    /// The items are named as `KeychainSessionStore` names them, so the
    /// suite's keys (`adh.api.*`) are the hub's own.
    func test_itemsNamedAsTheKeychainStoreNamesThem() {
        let items = Items()
        let store = items.store
        XCTAssertEqual(store.accountKeys, ["adh.api.token", "adh.api.token.kind", "adh.api.refresh"])
        store.save(HubSession(credentials: Credentials(token: "t1", kind: .apiToken), refreshToken: nil))
        XCTAssertEqual(items.all, ["adh.api.token": "t1", "adh.api.token.kind": "apiToken"])
    }
}
