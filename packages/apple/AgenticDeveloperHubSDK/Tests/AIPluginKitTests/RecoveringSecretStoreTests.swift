import AgenticDeveloperHubSDKCore
import XCTest
@testable import AIPluginKit

/// Criterion 7.3 (b) and (d): ADEmail's Google OAuth client secret and its
/// account tokens, filed by `KeychainSecretStore(service:)` under its old id
/// `com.agenticdevelopmentstudio.ademail`, are found by the store it uses now
/// that its service is `com.agenticdevelopmentstudio.adkitchen.ademail`.
/// The current service and the old one are each an `InMemorySecretStore`;
/// no test touches the real Keychain.
final class RecoveringSecretStoreTests: XCTestCase {

    /// The mail service's own Keychain account names (adhintegrations'
    /// `GoogleTokenProvider.clientSecretKey` and `key(connectionId:)`, one
    /// credential per connected account).
    private let clientSecretKey = "integrations.gmail.oauth-client-secret"
    private let accessTokenKey = "integrations.gmail.c1.credential"
    private let refreshTokenKey = "integrations.gmail.c2.credential"

    private var current: InMemorySecretStore!
    private var oldService: InMemorySecretStore!
    private var store: RecoveringSecretStore!

    override func setUp() {
        super.setUp()
        current = InMemorySecretStore()
        oldService = InMemorySecretStore()
        store = RecoveringSecretStore(
            store: current, retired: [SecretStoringKeychainLocation(store: oldService)])
    }

    /// 7.3.4: the Google OAuth client secret under the old id is found.
    func test_7_3_4_googleClientSecretUnderOldIdFound() throws {
        oldService.set("gcs-old", forKey: clientSecretKey)
        XCTAssertEqual(store.get(forKey: clientSecretKey), "gcs-old")
        XCTAssertEqual(try store.read(forKey: clientSecretKey), "gcs-old")
    }

    /// 7.3.5: the account tokens under the old id are found.
    func test_7_3_5_accountTokensUnderOldIdFound() throws {
        oldService.set("access-old", forKey: accessTokenKey)
        oldService.set("refresh-old", forKey: refreshTokenKey)
        XCTAssertEqual(try store.read(forKey: accessTokenKey), "access-old")
        XCTAssertEqual(store.get(forKey: refreshTokenKey), "refresh-old")
    }

    /// 7.3.8: a mail secret found under the old id is stored again under
    /// ADEmail's new service.
    func test_7_3_8_mailSecretStoredAgainUnderNewService() {
        oldService.set("gcs-old", forKey: clientSecretKey)
        _ = store.get(forKey: clientSecretKey)
        XCTAssertEqual(current.get(forKey: clientSecretKey), "gcs-old")
    }

    /// 7.3.9: the old item is still there after the recovery.
    func test_7_3_9_mailSecretOldItemLeft() {
        oldService.set("access-old", forKey: accessTokenKey)
        _ = store.get(forKey: accessTokenKey)
        XCTAssertEqual(oldService.get(forKey: accessTokenKey), "access-old")
    }

    /// 7.3.10: a second read comes from the new service; an absent secret
    /// reads nil with nothing written; a secret the current service holds is
    /// never replaced by the old one.
    func test_7_3_10_mailSecondReadFromNewServiceAndAbsentWritesNothing() {
        oldService.set("gcs-old", forKey: clientSecretKey)
        XCTAssertEqual(store.get(forKey: clientSecretKey), "gcs-old")
        oldService.delete(forKey: clientSecretKey)
        XCTAssertEqual(store.get(forKey: clientSecretKey), "gcs-old")

        XCTAssertNil(store.get(forKey: "integrations.none"))
        XCTAssertNil(current.get(forKey: "integrations.none"))
        XCTAssertNil(oldService.get(forKey: "integrations.none"))

        current.set("access-new", forKey: accessTokenKey)
        oldService.set("access-old", forKey: accessTokenKey)
        XCTAssertEqual(store.get(forKey: accessTokenKey), "access-new")
    }

    /// 7.3 (d): writes go to the new service alone; a delete (a removed
    /// account) removes the old copy too, so it is not recovered again.
    func test_7_3_mailWritesToNewServiceAndDeleteClearsOld() {
        oldService.set("refresh-old", forKey: refreshTokenKey)
        store.set("refresh-new", forKey: refreshTokenKey)
        XCTAssertEqual(current.get(forKey: refreshTokenKey), "refresh-new")
        XCTAssertEqual(oldService.get(forKey: refreshTokenKey), "refresh-old")
        store.delete(forKey: refreshTokenKey)
        XCTAssertNil(oldService.get(forKey: refreshTokenKey))
        XCTAssertNil(store.get(forKey: refreshTokenKey))
    }

    /// The production store is the Keychain under the new service, with each
    /// retired service a login-keychain location (nothing is read here).
    func test_7_3_keychainStoreNamesItsServices() throws {
        let made = RecoveringSecretStore.keychain(
            service: "com.agenticdevelopmentstudio.adkitchen.ademail",
            retiredServices: ["com.agenticdevelopmentstudio.ademail"])
        XCTAssertEqual((made.store as? KeychainSecretStore)?.service, "com.agenticdevelopmentstudio.adkitchen.ademail")
    }
}
