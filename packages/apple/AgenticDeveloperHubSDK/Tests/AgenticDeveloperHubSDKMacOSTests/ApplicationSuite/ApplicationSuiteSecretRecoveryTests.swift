import AgenticDeveloperHubSDKCore
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Criterion 7.3: secrets filed under the old bundle ids are still found.
/// The suite's shared secure location (AI provider keys, the hub session)
/// recovers a secret from the old shared AI provider service and from each
/// retired bundle id in the login keychain, stores it again in the shared
/// group and leaves the old item. Every Keychain here is in memory
/// (`InMemorySuiteSecretKeychain`, `RetiredKeychainWorld`); the home is a
/// scratch folder.
@MainActor
final class ApplicationSuiteSecretRecoveryTests: XCTestCase {

    private static let adkitchen = "com.agenticdevelopmentstudio.adkitchen"
    private static let agenticdeveloperkitchen = "com.agenticdevelopmentstudio.agenticdeveloperkitchen"
    private static let kitchenide = "com.agenticdevelopmentstudio.kitchenide"
    private static let whippet = "com.mikefullerton.Whippet"
    private static let teamGroup = "TEAMID." + SharedGroupAIProviderKeychain.groupName

    /// The six apps' old ids, newest first, as the suite's Info.plist spells them.
    private static let retiredText = [
        "ADCode=\(adkitchen)",
        "ADNotes=com.agenticdevelopmentstudio.adnotes",
        "ADTerminal=com.agenticdevelopmentstudio.adterminal",
        "ADGit=com.agenticdevelopmentstudio.adgit",
        "ADWeb=com.agenticdevelopmentstudio.adweb",
        "ADEmail=com.agenticdevelopmentstudio.ademail",
        "ADCode=\(agenticdeveloperkitchen)",
        "ADCode=\(kitchenide)",
        "ADCode=\(whippet)"
    ].joined(separator: ",")

    private let suite = ApplicationSuiteDefinition.scheme(
        id: ApplicationSuiteFixture.suiteID, hostName: ApplicationSuiteFixture.hostName,
        helperNames: ["ADCode", "ADWeb", "ADEmail", "ADTerminal", "ADNotes", "ADGit"],
        appGroupID: ApplicationSuiteFixture.groupID,
        retiredIdentities: ApplicationSuiteRetiredIdentity.parse(retiredText))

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

    /// One app's settings in a real (scratch) home, over the in-memory shared
    /// group and the in-memory retired locations.
    private func open(_ app: String) throws -> ApplicationSuiteSettings {
        try ApplicationSuiteSettings(
            definition: suite, appName: app, environment: [:], realHome: scratch.realHome,
            realSharedDefaults: { [scratch] in scratch?.realGroupSuite(groupID: $0) },
            sharedKeychain: shared,
            perAppSecure: InMemorySecureSettingsStorageProvider(),
            entitledAccessGroup: { "TEAMID." + $0 },
            retiredKeychain: world.opener)
    }

    private func login(_ service: String) -> InMemorySuiteSecretKeychain {
        world.location(service: service)
    }

    private func fileSession(under service: String, token: String) {
        let location = login(service)
        location.set(token, forAccount: ApplicationSuiteHubSession.tokenKey)
        location.set("jwt", forAccount: ApplicationSuiteHubSession.kindKey)
        location.set("refresh-" + token, forAccount: ApplicationSuiteHubSession.refreshKey)
    }

    // MARK: - (a) AI provider keys

    /// 7.3.1: a key filed under `com.agenticdevelopmentstudio.adkitchen` is
    /// found by the suite's secure settings when ADCode reads it.
    func test_7_3_1_aiKeyUnderADKitchenFoundFromADCode() throws {
        login(Self.adkitchen).set("sk-adkitchen", forAccount: apiKey.name)
        let adcode = try open("ADCode")
        XCTAssertEqual(adcode.secureProvider.get(apiKey), "sk-adkitchen")
        XCTAssertTrue(adcode.secureProvider.contains(apiKey))
    }

    /// 7.3.2: a key under Agentic Developer Kitchen's retired id is found.
    func test_7_3_2_aiKeyUnderAgenticDeveloperKitchenFound() throws {
        login(Self.agenticdeveloperkitchen).set("sk-adk", forAccount: apiKey.name)
        XCTAssertEqual(try open("ADCode").secureProvider.get(apiKey), "sk-adk")
    }

    /// 7.3.2: a key under Kitchen IDE's retired id is found.
    func test_7_3_2_aiKeyUnderKitchenIDEFound() throws {
        login(Self.kitchenide).set("sk-kide", forAccount: apiKey.name)
        XCTAssertEqual(try open("ADCode").secureProvider.get(apiKey), "sk-kide")
    }

    /// 7.3.2: a key under Whippet's retired id is found.
    func test_7_3_2_aiKeyUnderWhippetFound() throws {
        login(Self.whippet).set("sk-whippet", forAccount: apiKey.name)
        XCTAssertEqual(try open("ADCode").secureProvider.get(apiKey), "sk-whippet")
    }

    /// 7.3.2: a key the apps had already moved to the studio's old shared AI
    /// provider service (`SharedGroupAIProviderKeychain.service`) is found,
    /// ahead of every bundle id.
    func test_7_3_2_aiKeyInOldSharedAIProviderServiceFoundFirst() throws {
        world.location(service: SharedGroupAIProviderKeychain.service, accessGroup: Self.teamGroup)
            .set("sk-shared-old", forAccount: apiKey.name)
        login(Self.adkitchen).set("sk-adkitchen", forAccount: apiKey.name)
        XCTAssertEqual(try open("ADCode").secureProvider.get(apiKey), "sk-shared-old")
    }

    /// 7.3.3: two retired ids hold different values; the newest id's is found.
    func test_7_3_3_newestRetiredIdWins() throws {
        login(Self.kitchenide).set("sk-older", forAccount: apiKey.name)
        login(Self.agenticdeveloperkitchen).set("sk-newer", forAccount: apiKey.name)
        login(Self.whippet).set("sk-oldest", forAccount: apiKey.name)
        XCTAssertEqual(try open("ADCode").secureProvider.get(apiKey), "sk-newer")
        XCTAssertEqual(shared.value(forAccount: apiKey.name), "sk-newer")
    }

    // MARK: - (c) the hub session

    private func assertSessionFound(under service: String, file: StaticString = #filePath, line: UInt = #line) throws {
        fileSession(under: service, token: "token-" + service)
        let session = ApplicationSuiteHubSession(settings: try open("ADNotes"))
        XCTAssertTrue(session.isSignedIn, file: file, line: line)
        XCTAssertEqual(session.value(forKey: ApplicationSuiteHubSession.tokenKey), "token-" + service,
                       file: file, line: line)
        XCTAssertEqual(session.value(forKey: ApplicationSuiteHubSession.kindKey), "jwt", file: file, line: line)
        XCTAssertEqual(session.value(forKey: ApplicationSuiteHubSession.refreshKey), "refresh-token-" + service,
                       file: file, line: line)
    }

    /// 7.3.6: the session `KeychainSessionStore(keyPrefix: "adh.api")` filed
    /// under ADKitchen's old id is found.
    func test_7_3_6_hubSessionUnderADKitchenFound() throws {
        try assertSessionFound(under: Self.adkitchen)
    }

    /// 7.3.6: under ADNotes' old id.
    func test_7_3_6_hubSessionUnderADNotesFound() throws {
        try assertSessionFound(under: "com.agenticdevelopmentstudio.adnotes")
    }

    /// 7.3.6: under ADTerminal's old id.
    func test_7_3_6_hubSessionUnderADTerminalFound() throws {
        try assertSessionFound(under: "com.agenticdevelopmentstudio.adterminal")
    }

    /// 7.3.6: under ADGit's old id.
    func test_7_3_6_hubSessionUnderADGitFound() throws {
        try assertSessionFound(under: "com.agenticdevelopmentstudio.adgit")
    }

    /// 7.3.6: under ADWeb's old id.
    func test_7_3_6_hubSessionUnderADWebFound() throws {
        try assertSessionFound(under: "com.agenticdevelopmentstudio.adweb")
    }

    /// 7.3.6: under ADEmail's old id.
    func test_7_3_6_hubSessionUnderADEmailFound() throws {
        try assertSessionFound(under: "com.agenticdevelopmentstudio.ademail")
    }

    /// 7.3.6: the session is recovered whole from one old id: a token from
    /// one id is never joined to a refresh token from another, and an item
    /// the shared group already lacks beside a token it holds is not filled in.
    func test_7_3_6_hubSessionRecoveredWholeFromOneId() throws {
        login(Self.adkitchen).set("token-new", forAccount: ApplicationSuiteHubSession.tokenKey)
        fileSession(under: "com.agenticdevelopmentstudio.adnotes", token: "token-old")
        let session = ApplicationSuiteHubSession(settings: try open("ADGit"))
        XCTAssertEqual(session.value(forKey: ApplicationSuiteHubSession.refreshKey), nil)
        XCTAssertEqual(session.value(forKey: ApplicationSuiteHubSession.tokenKey), "token-new")

        let signedIn = InMemorySuiteSecretKeychain(items: [ApplicationSuiteHubSession.tokenKey: "api-token"])
        shared = signedIn
        let current = ApplicationSuiteHubSession(settings: try open("ADGit"))
        XCTAssertNil(current.value(forKey: ApplicationSuiteHubSession.refreshKey),
                     "an API token's session has no refresh token; none is borrowed from an old id")
    }

    /// 7.3.7: once one app recovers the session, every app of the suite is
    /// signed in: the others read the shared group, with nothing left to
    /// recover.
    func test_7_3_7_recoveredSessionSignsInEveryApp() throws {
        fileSession(under: "com.agenticdevelopmentstudio.adterminal", token: "token-t")
        XCTAssertTrue(ApplicationSuiteHubSession(settings: try open("ADTerminal")).isSignedIn)
        for app in suite.apps.map(\.name) {
            XCTAssertTrue(ApplicationSuiteHubSession(keychain: shared).isSignedIn, app)
            XCTAssertEqual(ApplicationSuiteHubSession(settings: try open(app))
                .value(forKey: ApplicationSuiteHubSession.tokenKey), "token-t", app)
        }
    }

    // MARK: - (d) stored again, old item left

    /// 7.3.8: an AI key and the hub session found under an old id are stored
    /// again in the shared group under the suite's id.
    func test_7_3_8_foundSecretsStoredAgainInSharedGroup() throws {
        login(Self.adkitchen).set("sk-adkitchen", forAccount: apiKey.name)
        fileSession(under: "com.agenticdevelopmentstudio.ademail", token: "token-e")
        let settings = try open("ADEmail")
        XCTAssertNil(shared.value(forAccount: apiKey.name))
        _ = settings.secureProvider.get(apiKey)
        _ = ApplicationSuiteHubSession(settings: settings).isSignedIn
        XCTAssertEqual(shared.value(forAccount: apiKey.name), "sk-adkitchen")
        XCTAssertEqual(shared.value(forAccount: ApplicationSuiteHubSession.tokenKey), "token-e")
        XCTAssertEqual(shared.value(forAccount: ApplicationSuiteHubSession.kindKey), "jwt")
        XCTAssertEqual(shared.value(forAccount: ApplicationSuiteHubSession.refreshKey), "refresh-token-e")
    }

    /// 7.3.9: the old items are still there after the recovery.
    func test_7_3_9_oldItemsLeftAfterRecovery() throws {
        login(Self.adkitchen).set("sk-adkitchen", forAccount: apiKey.name)
        fileSession(under: "com.agenticdevelopmentstudio.adweb", token: "token-w")
        let settings = try open("ADWeb")
        _ = settings.secureProvider.get(apiKey)
        _ = ApplicationSuiteHubSession(settings: settings).isSignedIn
        XCTAssertEqual(login(Self.adkitchen).value(forAccount: apiKey.name), "sk-adkitchen")
        let web = login("com.agenticdevelopmentstudio.adweb")
        XCTAssertEqual(web.value(forAccount: ApplicationSuiteHubSession.tokenKey), "token-w")
        XCTAssertEqual(web.value(forAccount: ApplicationSuiteHubSession.refreshKey), "refresh-token-w")
    }

    /// 7.3.10: a second read is answered by the shared group (the old item is
    /// gone and the value is still there), and a secret absent everywhere
    /// reads as the default with nothing written anywhere.
    func test_7_3_10_secondReadFromSharedGroupAndAbsentWritesNothing() throws {
        login(Self.adkitchen).set("sk-adkitchen", forAccount: apiKey.name)
        let settings = try open("ADCode")
        XCTAssertEqual(settings.secureProvider.get(apiKey), "sk-adkitchen")
        login(Self.adkitchen).delete(forAccount: apiKey.name)
        XCTAssertEqual(settings.secureProvider.get(apiKey), "sk-adkitchen")

        let absent = SuiteTestKey<String>(
            name: SharedSettingKeys.aiProviderConfigPrefix + "none.field.api_key", defaultValue: "", isSecure: true)
        XCTAssertEqual(settings.secureProvider.get(absent), "")
        XCTAssertFalse(settings.secureProvider.contains(absent))
        XCTAssertNil(shared.value(forAccount: absent.name))
        for id in suite.retiredBundleIdentifiers {
            XCTAssertNil(login(id).value(forAccount: absent.name), id)
        }
    }

    /// 7.3 (d): removing a secret removes the old copies too, so it is not
    /// recovered on the next read.
    func test_7_3_removedSecretIsNotRecoveredAgain() throws {
        login(Self.adkitchen).set("sk-adkitchen", forAccount: apiKey.name)
        let settings = try open("ADCode")
        XCTAssertEqual(settings.secureProvider.get(apiKey), "sk-adkitchen")
        settings.secureProvider.remove(apiKey)
        XCTAssertEqual(try open("ADCode").secureProvider.get(apiKey), "")
    }

    /// 10.6: the old shared AI provider service is live for the studio's
    /// apps outside the suite: removing a key in the suite leaves it there,
    /// and the key is not recovered from it again, by this app or another
    /// app of the suite opened later.
    func test_10_6_k_removingASecretLeavesTheOldSharedGroupsCopyAndIsNotRecoveredAgain() throws {
        let oldShared = world.location(service: SharedGroupAIProviderKeychain.service, accessGroup: Self.teamGroup)
        oldShared.set("sk-studio", forAccount: apiKey.name)
        let settings = try open("ADCode")
        XCTAssertEqual(settings.secureProvider.get(apiKey), "sk-studio")

        settings.secureProvider.remove(apiKey)

        XCTAssertEqual(oldShared.value(forAccount: apiKey.name), "sk-studio", "never deleted for the other apps")
        XCTAssertEqual(try open("ADCode").secureProvider.get(apiKey), "")
        XCTAssertEqual(try open("ADNotes").secureProvider.get(apiKey), "")
        XCTAssertNil(shared.value(forAccount: apiKey.name))
    }

    // MARK: - Where the retired ids come from

    /// The definition reads the retired ids from the bundle's Info.plist,
    /// newest first, and keeps them per app.
    func test_7_3_definitionReadsRetiredIdentifiersFromInfoPlist() throws {
        let info: [String: Any] = [
            ApplicationSuiteDefinition.InfoKey.identifier: ApplicationSuiteFixture.suiteID,
            ApplicationSuiteDefinition.InfoKey.hostName: ApplicationSuiteFixture.hostName,
            ApplicationSuiteDefinition.InfoKey.helperNames: "ADCode,ADEmail",
            ApplicationSuiteDefinition.InfoKey.appGroupIdentifier: ApplicationSuiteFixture.groupID,
            ApplicationSuiteDefinition.InfoKey.retiredIdentifiers: Self.retiredText
        ]
        let definition = try XCTUnwrap(ApplicationSuiteDefinition(infoDictionary: info))
        XCTAssertEqual(definition.retiredBundleIdentifiers(ofApp: "ADCode"),
                       [Self.adkitchen, Self.agenticdeveloperkitchen, Self.kitchenide, Self.whippet])
        XCTAssertEqual(definition.retiredBundleIdentifiers(ofApp: "ADEmail"), ["com.agenticdevelopmentstudio.ademail"])
        XCTAssertEqual(definition.retiredBundleIdentifiers.first, Self.adkitchen)
        XCTAssertEqual(definition.retiredBundleIdentifiers.count, 9)
        XCTAssertEqual(ApplicationSuiteRetiredIdentity.parse("ADCode=, =x, junk ,ADGit= a.b "),
                       [ApplicationSuiteRetiredIdentity(appName: "ADGit", bundleIdentifier: "a.b")])
    }

    /// Under a scratch home nothing is recovered: a test run never reads the
    /// owner's old Keychain items.
    func test_7_3_testHomeRecoversNothing() throws {
        let settings = try ApplicationSuiteSettings(
            definition: suite, appName: "ADCode", environment: scratch.testHomeEnvironment,
            realHome: scratch.realHome)
        XCTAssertTrue(settings.secureProvider.sharedKeychain is InMemorySuiteSecretKeychain)
    }
}
