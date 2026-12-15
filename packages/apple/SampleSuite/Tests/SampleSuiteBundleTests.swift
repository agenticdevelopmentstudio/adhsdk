import AgenticDeveloperHubSDKMacOS
import XCTest

/// Criterion 1.6: the sample suite is built from the abstraction, and the
/// helper's bundle sits in the host's `Contents/Helpers/`.
final class SampleSuiteBundleTests: XCTestCase {

    /// 1.6.1, 1.6.2, 1.6.3: the scheme built a host and a helper app.
    func test_1_6_3_sampleSuiteSchemeBuildsHostAndHelper() {
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: SampleSuiteCrossProcessTests.hostApp.appendingPathComponent("Contents/MacOS/SampleSuite").path))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: SampleSuiteCrossProcessTests.helperApp.appendingPathComponent("Contents/MacOS/SampleHelper").path))
    }

    /// 1.6.4 (b): the host's `Contents/Helpers/` holds the helper's `.app`.
    func test_1_6_4_hostHelpersFolderHoldsHelperApp() throws {
        let helpers = SampleSuiteCrossProcessTests.hostApp.appendingPathComponent("Contents/Helpers")
        let contents = try FileManager.default.contentsOfDirectory(atPath: helpers.path)
        XCTAssertEqual(contents.sorted(), ["SampleHelper.app", "SampleHelperTwo.app"])
    }

    /// 1.6.5 (b): the embedded helper's bundle id follows the scheme, as the
    /// built bundles' ids validate against the sample's definition.
    func test_1_6_5_embeddedHelperBundleIDFollowsScheme() throws {
        let hostID = try XCTUnwrap(Bundle(url: SampleSuiteCrossProcessTests.hostApp)?.bundleIdentifier)
        let helperID = try XCTUnwrap(Bundle(url: SampleSuiteCrossProcessTests.helperApp)?.bundleIdentifier)
        XCTAssertEqual(helperID, hostID + ".samplehelper")
        let built = ApplicationSuiteDefinition(
            id: SampleSuite.definition.id,
            host: ApplicationSuiteMember(name: SampleSuite.hostName, bundleIdentifier: hostID),
            helpers: [ApplicationSuiteMember(name: SampleSuite.helperName, bundleIdentifier: helperID)],
            appGroupID: SampleSuite.definition.appGroupID)
        XCTAssertNoThrow(try built.validate())
    }
}
