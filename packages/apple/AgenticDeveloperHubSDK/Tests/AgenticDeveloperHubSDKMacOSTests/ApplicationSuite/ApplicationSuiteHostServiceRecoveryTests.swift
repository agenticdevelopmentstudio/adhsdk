import AgenticDeveloperHubSDKCore
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Review finding 8.8: the shared secure location also recovers from the
/// host's own service in the login keychain, the suite's id, which is the
/// host's bundle id. A host that was never renamed filed its secrets there
/// before the suite (the hub session's `adh.api.*` items under
/// `HubKeychainHelper.service`, the main bundle id), and no retired id names
/// it. Every Keychain here is in memory (`InMemorySuiteSecretKeychain`,
/// `RetiredKeychainWorld`); the home is a scratch folder.
@MainActor
final class ApplicationSuiteHostServiceRecoveryTests: XCTestCase {

    private static let oldHost = "com.example.oldhost"
    private static let teamGroup = "TEAMID." + SharedGroupAIProviderKeychain.groupName

    private let apiKey = SuiteTestKey<String>(
        name: SharedSettingKeys.aiProviderConfigPrefix + "claude.field.api_key", defaultValue: "", isSecure: true)

    private var scratch: ApplicationSuiteScratch!
    private var shared: InMemorySuiteSecretKeychain!
    private var world: RetiredKeychainWorld!

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
        shared = InMemorySuiteSecretKeychain()
        world = RetiredKeychainWorld()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    private func suite(retired: String = "") -> ApplicationSuiteDefinition {
        .scheme(
            id: ApplicationSuiteFixture.suiteID, hostName: ApplicationSuiteFixture.hostName,
            helperNames: ["ADEmail", "ADWeb"], appGroupID: ApplicationSuiteFixture.groupID,
            retiredIdentities: ApplicationSuiteRetiredIdentity.parse(retired))
    }

    private func open(_ app: String, in definition: ApplicationSuiteDefinition) throws -> ApplicationSuiteSettings {
        try ApplicationSuiteSettings(
            definition: definition, appName: app, environment: [:], realHome: scratch.realHome,
            realSharedDefaults: { [scratch] in scratch?.realGroupSuite(groupID: $0) },
            sharedKeychain: shared,
            perAppSecure: InMemorySecureSettingsStorageProvider(),
            entitledAccessGroup: { "TEAMID." + $0 },
            retiredKeychain: world.opener)
    }

    private func hostLogin() -> InMemorySuiteSecretKeychain {
        world.location(service: ApplicationSuiteFixture.suiteID)
    }

    /// 8.8 (a): the hub session the host filed under its own bundle id before
    /// the suite, with no retired id at all, signs a helper in.
    func test_8_8_k_hubSessionUnderHostsOwnServiceFound() throws {
        let host = hostLogin()
        host.set("token-host", forAccount: ApplicationSuiteHubSession.tokenKey)
        host.set("jwt", forAccount: ApplicationSuiteHubSession.kindKey)
        host.set("refresh-host", forAccount: ApplicationSuiteHubSession.refreshKey)
        let session = ApplicationSuiteHubSession(settings: try open("ADEmail", in: suite()))
        XCTAssertTrue(session.isSignedIn)
        XCTAssertEqual(session.value(forKey: ApplicationSuiteHubSession.refreshKey), "refresh-host")
        XCTAssertEqual(shared.value(forAccount: ApplicationSuiteHubSession.tokenKey), "token-host")
        XCTAssertEqual(host.value(forAccount: ApplicationSuiteHubSession.tokenKey), "token-host", "old item left")
    }

    /// 8.8 (b): a shared AI key under the host's own service is found ahead
    /// of a retired id's.
    func test_8_8_k_hostsOwnServiceAheadOfRetiredIds() throws {
        hostLogin().set("sk-host", forAccount: apiKey.name)
        world.location(service: Self.oldHost).set("sk-old", forAccount: apiKey.name)
        let definition = suite(retired: "ADEmail=\(Self.oldHost)")
        XCTAssertEqual(try open("ADWeb", in: definition).secureProvider.get(apiKey), "sk-host")
    }

    /// 8.8 (c): the order of the retired locations: the old shared AI
    /// provider service, the host's own service, then the retired ids, the
    /// host's own never searched twice when it is also a retired id.
    func test_8_8_k_retiredLocationOrderSearchesHostServiceOnce() {
        var opened: [String] = []
        let definition = suite(retired: "ADEmail=\(Self.oldHost),ADWeb=\(ApplicationSuiteFixture.suiteID)")
        _ = ApplicationSuiteSettings.recovering(
            shared, definition: definition, sharedGroup: Self.teamGroup,
            opener: { service, group in
                opened.append(service + "|" + (group ?? "login"))
                return InMemorySuiteSecretKeychain()
            })
        XCTAssertEqual(opened, [
            SharedGroupAIProviderKeychain.service + "|" + Self.teamGroup,
            ApplicationSuiteFixture.suiteID + "|login",
            Self.oldHost + "|login"
        ])
    }
}
