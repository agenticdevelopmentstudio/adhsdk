import AgenticDeveloperHubSDKCore
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Criterion 1.5: under `APP_TEST_HOME` the shared preferences are the
/// scratch home's. The "real" group suite is a stand-in under an injected
/// real-home root (`ApplicationSuiteScratch.realGroupSuite`), never the
/// owner's. One test per case (1.5.1 to 1.5.4; 1.5.5 is this class passing).
@MainActor
final class ApplicationSuiteTestHomeTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    private let suite = ApplicationSuiteFixture.definition()
    private let theme = SuiteTestKey<String>(name: SharedSettingKeys.activeThemeID, defaultValue: "default-theme")

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() async throws {
        scratch.remove()
        try await super.tearDown()
    }

    /// Settings under the scratch home whose real suite is the stand-in;
    /// `onAsk` runs each time the real suite is asked for.
    private func openUnderTestHome(onAsk: () -> Void = {}) throws -> ApplicationSuiteSettings {
        let real = scratch.realGroupSuite(groupID: suite.appGroupID)
        return try ApplicationSuiteSettings(
            definition: suite, appName: suite.host.name, environment: scratch.testHomeEnvironment,
            realHome: scratch.realHome,
            realSharedDefaults: { _ in
                onAsk()
                return real
            })
    }

    /// 1.5.1 (a): a shared setting written under a scratch home is absent
    /// from the real group suite and its container.
    func test_1_5_1_writeUnderScratchHomeAbsentFromRealSuite() throws {
        var asked = 0
        let settings = try openUnderTestHome(onAsk: { asked += 1 })
        settings.provider.set("scratch-theme", for: theme)
        let real = scratch.realGroupSuite(groupID: suite.appGroupID)
        XCTAssertEqual(asked, 0, "the real suite was opened under a scratch home")
        // cfprefsd maps a path-named suite whose file is `<group id>.plist` to the
        // real group container in an entitled process, so the scratch file never has that name.
        let scratchFile = settings.dataArea.sharedPreferencesFileURL
        XCTAssertNotEqual(scratchFile.lastPathComponent, suite.appGroupID + ".plist")
        XCTAssertTrue(scratchFile.path.hasPrefix(scratch.testHome.path))
        XCTAssertNil(real.object(forKey: theme.name))
        let realContainer = ApplicationSuiteDataArea.containerURL(groupID: suite.appGroupID, home: scratch.realHome)
        let realFile = realContainer.appendingPathComponent("Library/Preferences/\(suite.appGroupID).plist")
        CFPreferencesAppSynchronize(realFile.path as CFString)
        let stored = NSDictionary(contentsOf: realFile)
        XCTAssertNil(stored?[theme.name])
        let scratchValues = settings.sharedPreferences.defaults.dictionaryRepresentation()
        XCTAssertEqual(scratchValues[theme.name] as? String, "scratch-theme")
    }

    /// 1.5.2 (b): a shared setting in the real suite is not read under a scratch home.
    func test_1_5_2_realSuiteValueNotReadUnderScratchHome() throws {
        let real = scratch.realGroupSuite(groupID: suite.appGroupID)
        real.set("real-theme", forKey: theme.name)
        let settings = try openUnderTestHome()
        XCTAssertEqual(settings.provider.get(theme), "default-theme")
        real.removeObject(forKey: theme.name)
    }

    /// 1.5.3 (b): a secure shared setting in the real Keychain group is not
    /// read under a scratch home: the scratch home's secrets are in memory.
    func test_1_5_3_realKeychainGroupNotReadUnderScratchHome() throws {
        var groupsAsked: [String] = []
        let settings = try ApplicationSuiteSettings(
            definition: suite, appName: suite.host.name, environment: scratch.testHomeEnvironment,
            realHome: scratch.realHome, realSharedDefaults: { _ in nil },
            entitledAccessGroup: { groupsAsked.append($0); return "TEAMID." + $0 })
        XCTAssertTrue(settings.secureProvider.sharedKeychain is InMemorySuiteSecretKeychain)
        XCTAssertEqual(groupsAsked, [])
        let secret = SuiteTestKey<String>(
            name: SharedSettingKeys.aiProviderConfigPrefix + "z.field.api_key", defaultValue: "none", isSecure: true)
        XCTAssertEqual(settings.secureProvider.get(secret), "none")
    }

    /// 1.5.4: the tests' "real" suite lives under an injected root in the
    /// temporary folder, never under the owner's home.
    func test_1_5_4_testsUseInjectedRealHomeRootNotHome() {
        let owner = ApplicationSuiteDataArea.realUserHome.standardizedFileURL.path
        XCTAssertFalse(scratch.realHome.standardizedFileURL.path.hasPrefix(owner + "/Library/Group Containers"))
        // temp-leak-check: ok — compares a path; the scratch fixture removes what it made.
        XCTAssertTrue(scratch.realHome.path.hasPrefix(FileManager.default.temporaryDirectory.path))
        let area = ApplicationSuiteDataArea(definition: suite, environment: [:], realHome: scratch.realHome)
        XCTAssertTrue(area.url.path.hasPrefix(scratch.root.path))
        XCTAssertNotEqual(area.url.standardizedFileURL,
            ApplicationSuiteDataArea.containerURL(
                groupID: suite.appGroupID, home: ApplicationSuiteDataArea.realUserHome)
                .standardizedFileURL)
    }
}
