import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKPermissions
import AgenticDeveloperHubSDKPermissionsUI
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Criterion 13.5 (b): an app of the suite under a scratch home writes
/// nothing to the owner's `UserDefaults.standard`. The suite's settings went
/// to the scratch data area already; the flags kept outside them, the
/// permission records (which a keychain read records, and an unknown one
/// erases, leaving an empty `<bundle id>.plist` in the real
/// `~/Library/Preferences`) and the custom file-type list, now go to memory
/// as soon as the suite's settings are installed.
@MainActor
final class ApplicationSuiteTestHomeDefaultsTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    private var previousStore: UserSettings!
    private var previousRecords: UserDefaults!
    private var previousFileTypes: UserDefaults!

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
        previousStore = UserSettings.shared
        previousRecords = PermissionRecords.defaults
        previousFileTypes = CustomFileTypeMappings.defaults
        PermissionRecords.defaults = .standard
        CustomFileTypeMappings.defaults = .standard
    }

    override func tearDown() async throws {
        UserSettings.shared = previousStore
        PermissionRecords.defaults = previousRecords
        CustomFileTypeMappings.defaults = previousFileTypes
        scratch.remove()
        try await super.tearDown()
    }

    /// 13.5 (b): installing the suite's settings under a scratch home points
    /// the permission records and the file-type list away from the standard
    /// domain, and a keychain ledger write lands there, not in it.
    func test_13_5_b_aScratchHomeKeepsTheSideStoresOffTheStandardDomain() throws {
        UserSettings.shared = UserSettings()
        let settings = try ApplicationSuiteSettings(
            definition: ApplicationSuiteFixture.definition(), appName: "ADEmail",
            environment: scratch.testHomeEnvironment)
        settings.install(into: UserSettings.shared)
        XCTAssertFalse(PermissionRecords.defaults === UserDefaults.standard)
        XCTAssertFalse(CustomFileTypeMappings.defaults === UserDefaults.standard)
        XCTAssertTrue(PermissionRecords.defaults.bool(forKey: PermissionWalkthrough.walkthroughCompleteKey),
                      "a scratch home sees no first-launch walkthrough")

        let service = "13.5-\(UUID().uuidString)"
        KeychainPermissionLedger.record(.granted, service: service)
        XCTAssertEqual(KeychainPermissionLedger.status(service: service), .granted)
        XCTAssertNil(UserDefaults.standard.dictionaryRepresentation().keys.first { $0.contains(service) },
                     "the record is not in the standard domain")
        KeychainPermissionLedger.record(.undetermined, service: service)
    }
}
