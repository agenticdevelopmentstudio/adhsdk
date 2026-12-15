import AgenticDeveloperHubSDKCore
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Criteria 6.8 (a ship suite works) and 5.7 (each app keeps its data in the
/// suite's data area), on a fresh Mac: an app outside a scratch home asks the
/// system for the suite's group container
/// (`FileManager.containerURL(forSecurityApplicationGroupIdentifier:)`)
/// before it makes its folder there, because a folder made by path alone is
/// refused with `NSCocoaErrorDomain` 513 (the mini, 2026-12-15). The system is
/// stood in for by an injected resolver that answers a scratch folder; no test
/// asks the real system or touches the real home.
@MainActor
final class ApplicationSuiteContainerResolutionTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    private let suite = ApplicationSuiteFixture.definition()
    private let host = ApplicationSuiteFixture.hostName

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    /// The container the stand-in system answers: not the path the home
    /// would give, so a test can tell which one was used.
    private var resolvedContainer: URL {
        scratch.root.appendingPathComponent("system-container", isDirectory: true)
    }

    /// 6.8: a ship suite's data area is the container the system answers for
    /// the suite's group, asked once with the group id.
    func test_6_8_aShipSuitesDataAreaIsTheContainerTheSystemAnswers() throws {
        let asked = ResolverCalls()
        let container = resolvedContainer
        let area = try ApplicationSuiteDataArea.resolve(
            definition: suite, environment: [:],
            containerResolver: { asked.record($0); return container })
        XCTAssertEqual(asked.groups, [ApplicationSuiteFixture.groupID])
        XCTAssertEqual(area.url.standardizedFileURL, container.standardizedFileURL)
        XCTAssertFalse(area.isTestHome)
    }

    /// 6.8: opening a ship suite's settings makes the app's folder under the
    /// container the system answered, never under a path built from the home.
    func test_6_8_aShipSuitesSettingsMakeTheAppsFolderInTheResolvedContainer() throws {
        let container = resolvedContainer
        let settings = try ApplicationSuiteSettings(
            definition: suite, appName: host, environment: [:],
            containerResolver: { _ in container },
            realSharedDefaults: { [scratch] in scratch?.realGroupSuite(groupID: $0) },
            sharedKeychain: InMemorySuiteSecretKeychain(),
            perAppSecure: InMemorySecureSettingsStorageProvider())
        let folder = container.appendingPathComponent(host, isDirectory: true)
        var isDirectory: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory))
        XCTAssertTrue(isDirectory.boolValue)
        XCTAssertEqual(
            settings.dataArea.folder(forApp: host).standardizedFileURL, folder.standardizedFileURL)
        let database = try settings.dataArea.openDatabase(forApp: host)
        XCTAssertEqual(
            database.url.standardizedFileURL,
            folder.appendingPathComponent("\(host).db").standardizedFileURL)
    }

    /// 6.8: when the system gives no container the open fails with an error
    /// that names the cause (the group and its entitlement), and makes nothing.
    func test_6_8_noContainerFromTheSystemIsAClearErrorNamingTheEntitlement() {
        XCTAssertThrowsError(try ApplicationSuiteSettings(
            definition: suite, appName: host, environment: [:],
            containerResolver: { _ in nil },
            realSharedDefaults: { _ in XCTFail("nothing is opened without a container"); return nil },
            sharedKeychain: InMemorySuiteSecretKeychain(),
            perAppSecure: InMemorySecureSettingsStorageProvider())
        ) { error in
            XCTAssertEqual(
                error as? ApplicationSuiteDataRule.ContainerError,
                .unavailable(appGroup: ApplicationSuiteFixture.groupID))
            let message = error.localizedDescription
            XCTAssertTrue(message.contains(ApplicationSuiteFixture.groupID), message)
            XCTAssertTrue(message.contains("com.apple.security.application-groups"), message)
        }
    }

    /// 5.7: under a scratch home the system is never asked; the data area is
    /// the plain path in the scratch home.
    func test_5_7_aTestHomeNeverAsksTheSystemForTheContainer() throws {
        let asked = ResolverCalls()
        let area = try ApplicationSuiteDataArea.resolve(
            definition: suite, environment: scratch.testHomeEnvironment,
            containerResolver: { asked.record($0); return nil })
        XCTAssertEqual(asked.groups, [])
        XCTAssertTrue(area.isTestHome)
        XCTAssertEqual(
            area.url.standardizedFileURL,
            scratch.testHome.appendingPathComponent(
                "Library/Group Containers/\(ApplicationSuiteFixture.groupID)", isDirectory: true
            ).standardizedFileURL)
    }

    /// 5.7: an app's stores in the real home's group container ask the system
    /// for it before the folder is made; with no container nothing is made.
    func test_5_7_theStoresAskTheSystemBeforeMakingTheirFolderInTheRealContainer() throws {
        let asked = ResolverCalls()
        let container = resolvedContainer
        let realHome = scratch.realHome
        let stores = try AppDataStores.open(
            home: realHome, suiteAppGroup: ApplicationSuiteFixture.groupID, realHome: realHome,
            containerResolver: { asked.record($0); return container })
        XCTAssertEqual(asked.groups, [ApplicationSuiteFixture.groupID])
        XCTAssertTrue(stores.supportDirectory.path.hasPrefix(
            ApplicationSuiteDataRule.dataArea(inHome: realHome, appGroup: ApplicationSuiteFixture.groupID).path))

        let otherHome = scratch.root.appendingPathComponent("refused-home", isDirectory: true)
        XCTAssertThrowsError(try AppDataStores.open(
            home: otherHome, suiteAppGroup: ApplicationSuiteFixture.groupID, realHome: otherHome,
            containerResolver: { _ in nil })
        ) { error in
            XCTAssertEqual(
                error as? ApplicationSuiteDataRule.ContainerError,
                .unavailable(appGroup: ApplicationSuiteFixture.groupID))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: otherHome.path))
    }

    /// 5.7: stores under a scratch home (any home but the real one) never ask.
    func test_5_7_storesUnderAScratchHomeNeverAskTheSystem() throws {
        let asked = ResolverCalls()
        _ = try AppDataStores.open(
            home: scratch.testHome, suiteAppGroup: ApplicationSuiteFixture.groupID, realHome: scratch.realHome,
            containerResolver: { asked.record($0); return nil })
        XCTAssertEqual(asked.groups, [])
    }
}

/// The group ids a stand-in resolver was asked for.
private final class ResolverCalls: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [String] = []

    func record(_ group: String) {
        lock.lock(); defer { lock.unlock() }
        recorded.append(group)
    }

    var groups: [String] {
        lock.lock(); defer { lock.unlock() }
        return recorded
    }
}
