@testable import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import XCTest

/// `RunningAppBundle`: `Bundle.main` by default, refused outside `xctest`,
/// every reader that follows it redirected by ``RunningAppBundle/use(_:)``,
/// and `Bundle.main` again after ``RunningAppBundle/reset()`` (phase 11
/// review findings 1 and 3).
final class RunningAppBundleTests: XCTestCase {

    private var scratch: URL!

    override func setUpWithError() throws {
        RunningAppBundle.reset()
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("RunningAppBundleTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        RunningAppBundle.reset()
        try? FileManager.default.removeItem(at: scratch)
    }

    /// A helper `<scratch>/Host.app/Contents/Helpers/ADFake.app` whose
    /// Info.plist names a suite.
    private func makeHelperBundle() throws -> Bundle {
        let app = scratch.appendingPathComponent("Host.app/Contents/Helpers/ADFake.app", isDirectory: true)
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info: [String: Any] = [
            "CFBundleName": "ADFake",
            "CFBundleIdentifier": "com.example.fakesuite.adfake",
            "CFBundlePackageType": "APPL",
            ApplicationSuiteDefinition.InfoKey.identifier: "com.example.fakesuite",
            ApplicationSuiteDefinition.InfoKey.hostName: "Host",
            ApplicationSuiteDefinition.InfoKey.helperNames: "ADFake",
            ApplicationSuiteDefinition.InfoKey.appGroupIdentifier: "TEAM.com.example.fakesuite",
            ApplicationSuiteDefinition.InfoKey.daemonName: "fakd"
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
        return try XCTUnwrap(Bundle(url: app))
    }

    func test_11_r1_3_k_default_is_the_main_bundle() {
        XCTAssertEqual(RunningAppBundle.current.bundleURL, Bundle.main.bundleURL)
        XCTAssertEqual(ApplicationSuiteDataRule.mainBundleAppGroup,
                       ApplicationSuiteDataRule.appGroup(infoDictionary: Bundle.main.infoDictionary ?? [:]))
    }

    func test_11_r1_1_k_use_is_refused_outside_the_xctest_runner() throws {
        let bundle = try makeHelperBundle()
        for identifier in ["com.example.fakesuite.adfake", nil] as [String?] {
            XCTAssertThrowsError(try RunningAppBundle.use(bundle, processBundleIdentifier: identifier)) { error in
                XCTAssertEqual(error as? RunningAppBundle.Refusal, .notATestRunner(identifier))
            }
            XCTAssertEqual(RunningAppBundle.current.bundleURL, Bundle.main.bundleURL)
        }
    }

    func test_11_r1_1_k_xctest_runner_check_is_the_shared_one() {
        XCTAssertTrue(XCTestRunnerProcess.isCurrent, "these tests run in a bare xctest")
        XCTAssertTrue(XCTestRunnerProcess.isRunner(bundleIdentifier: "com.apple.dt.xctest.tool"))
        XCTAssertFalse(XCTestRunnerProcess.isRunner(bundleIdentifier: "com.example.app"))
        XCTAssertFalse(XCTestRunnerProcess.isRunner(bundleIdentifier: nil))
    }

    func test_11_r1_3_k_use_redirects_every_reader_that_follows_it() throws {
        let bundle = try makeHelperBundle()
        try RunningAppBundle.use(bundle)

        XCTAssertEqual(RunningAppBundle.current.bundleURL, bundle.bundleURL)
        XCTAssertEqual(AppStorageLocation.displayName, "ADFake")
        XCTAssertEqual(ApplicationSuiteDataRule.mainBundleAppGroup, "TEAM.com.example.fakesuite")
        let definition = try XCTUnwrap(ApplicationSuiteDefinition.mainBundle)
        XCTAssertEqual(definition.id, "com.example.fakesuite")
        XCTAssertEqual(definition.helpers.map(\.name), ["ADFake"])
        let catalog = ApplicationSuiteHelperCatalog(definition: definition)
        XCTAssertEqual(catalog.hostBundleURL, bundle.bundleURL)
    }

    /// The host delegate's default host location and the daemon factory's
    /// are the redirected app's too: the delegate's catalog sits at it, and
    /// a helper's factory finds the daemon in the host three levels above it.
    @MainActor
    func test_11_r1_3_k_use_redirects_the_suites_bundle_locations() throws {
        let bundle = try makeHelperBundle()
        let host = scratch.appendingPathComponent("Host.app", isDirectory: true)
        let daemonApp = ApplicationSuiteDaemonLocation.bundleURL(daemonName: "fakd", hostBundleURL: host)
        try FileManager.default.createDirectory(at: daemonApp, withIntermediateDirectories: true)
        let definition = ApplicationSuiteFixture.definition(helpers: ["ADFake"], daemon: "fakd")
        let suiteScratch = try ApplicationSuiteScratch()
        defer { suiteScratch.remove() }
        let real = suiteScratch.realGroupSuite(groupID: definition.appGroupID)
        let settings = try ApplicationSuiteSettings(
            definition: definition, appName: "ADFake", environment: suiteScratch.testHomeEnvironment,
            realHome: suiteScratch.realHome, realSharedDefaults: { _ in real })
        func daemonState() -> ApplicationSuiteDaemonState? {
            ApplicationSuiteDaemonControllerFactory.make(
                definition: definition, appName: "ADFake", settings: settings, isHost: false)?.state
        }
        XCTAssertEqual(daemonState(), .notFoundInBundle, "xctest's own bundle holds no daemon")

        try RunningAppBundle.use(bundle)

        let delegate = ApplicationSuiteHostAppDelegate(
            definition: definition, globalMenu: GlobalMenuFixture.menu(),
            processes: FakeProcessControl(), statusItemHost: FakeStatusItemHost(),
            presentationStore: InMemoryHostPresentationStore(showsInDock: false, showsInMenuBar: true))
        XCTAssertEqual(delegate.launcher.catalog.hostBundleURL, bundle.bundleURL)
        XCTAssertEqual(daemonState(), .notRegistered, "the helper's host holds the daemon")
    }

    func test_11_r1_3_k_reset_puts_the_main_bundle_back() throws {
        let bundle = try makeHelperBundle()
        try RunningAppBundle.use(bundle)
        RunningAppBundle.reset()

        XCTAssertEqual(RunningAppBundle.current.bundleURL, Bundle.main.bundleURL)
        XCTAssertNotEqual(AppStorageLocation.displayName, "ADFake")
        XCTAssertNil(ApplicationSuiteDefinition.mainBundle)
    }
}
