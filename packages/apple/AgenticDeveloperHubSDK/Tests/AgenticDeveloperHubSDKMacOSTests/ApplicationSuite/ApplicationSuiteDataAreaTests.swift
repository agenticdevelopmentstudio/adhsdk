import AgenticDeveloperHubSDKCore
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Criterion 1.2: the data area is the App Group container, each app with its
/// own folder and database in it. One test per case (1.2.1 to 1.2.8; 1.2.9 is
/// this class passing). Every path is under a scratch root.
final class ApplicationSuiteDataAreaTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    private let suite = ApplicationSuiteFixture.definition()

    override func setUpWithError() throws {
        scratch = try ApplicationSuiteScratch()
    }

    override func tearDown() {
        scratch.remove()
        super.tearDown()
    }

    private func groupContainer(in home: URL) -> URL {
        home.appendingPathComponent("Library/Group Containers/\(ApplicationSuiteFixture.groupID)", isDirectory: true)
    }

    /// 1.2.1: the data area is `<home>/Library/Group Containers/<group id>/`.
    func test_1_2_1_dataAreaIsAppGroupContainer() {
        let area = ApplicationSuiteDataArea(definition: suite, environment: [:], realHome: scratch.realHome)
        XCTAssertEqual(area.url.standardizedFileURL, groupContainer(in: scratch.realHome).standardizedFileURL)
        XCTAssertEqual(area.groupID, ApplicationSuiteFixture.groupID)
    }

    /// 1.2.2 (a): an app named X opens `<area>/X/X.db`.
    func test_1_2_2_appNamedXOpensXFolderXdb() throws {
        let area = ApplicationSuiteDataArea(definition: suite, environment: scratch.testHomeEnvironment)
        let expected = area.url.appendingPathComponent("ADEmail/ADEmail.db")
        XCTAssertEqual(area.databaseURL(forApp: "ADEmail").standardizedFileURL, expected.standardizedFileURL)
        let database = try area.openDatabase(forApp: "ADEmail")
        XCTAssertEqual(database.url.standardizedFileURL, expected.standardizedFileURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: expected.path))
    }

    /// 1.2.3 (a): the folder is made when absent; an existing file is opened, not replaced.
    func test_1_2_3_openCreatesFolderAndReopensExistingFile() throws {
        let area = ApplicationSuiteDataArea(definition: suite, environment: scratch.testHomeEnvironment)
        let folder = area.folder(forApp: "ADWeb")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
        let first = try area.openDatabase(forApp: "ADWeb")
        var isDirectory: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory))
        XCTAssertTrue(isDirectory.boolValue)
        let inode = try FileManager.default.attributesOfItem(atPath: first.path)[.systemFileNumber] as? UInt64
        let second = try area.openDatabase(forApp: "ADWeb")
        let reopened = try FileManager.default.attributesOfItem(atPath: second.path)[.systemFileNumber] as? UInt64
        XCTAssertNotNil(inode)
        XCTAssertEqual(inode, reopened)
    }

    /// 1.2.4 (b): the host and a helper resolve the identical data area.
    func test_1_2_4_twoAppsResolveIdenticalDataArea() {
        let host = ApplicationSuiteDataArea(definition: suite, environment: scratch.testHomeEnvironment)
        let helper = ApplicationSuiteDataArea(definition: suite, environment: scratch.testHomeEnvironment)
        XCTAssertEqual(host.url, helper.url)
    }

    /// 1.2.5 (b): the two apps resolve different folders and databases.
    func test_1_2_5_twoAppsResolveDifferentFoldersAndFiles() {
        let area = ApplicationSuiteDataArea(definition: suite, environment: scratch.testHomeEnvironment)
        let host = ApplicationSuiteFixture.hostName
        XCTAssertNotEqual(area.folder(forApp: host), area.folder(forApp: "ADEmail"))
        XCTAssertNotEqual(area.databaseURL(forApp: host), area.databaseURL(forApp: "ADEmail"))
        XCTAssertEqual(
            area.folder(forApp: host).deletingLastPathComponent(),
            area.folder(forApp: "ADEmail").deletingLastPathComponent())
    }

    /// 1.2.6 (c): with `APP_TEST_HOME=H` the area is under H and nothing under the real home.
    func test_1_2_6_testHomePutsDataAreaUnderScratchHome() throws {
        let area = ApplicationSuiteDataArea(
            definition: suite, environment: scratch.testHomeEnvironment, realHome: scratch.realHome)
        XCTAssertTrue(area.isTestHome)
        XCTAssertEqual(area.url.standardizedFileURL, groupContainer(in: scratch.testHome).standardizedFileURL)
        _ = try area.openDatabase(forApp: "ADEmail")
        let realContents = try FileManager.default.contentsOfDirectory(atPath: scratch.realHome.path)
        XCTAssertEqual(realContents, [])
    }

    /// 1.2.7 (c): `APP_TEST_HOME` unset or empty gives the real home's path.
    func test_1_2_7_unsetOrEmptyTestHomeGivesRealHome() {
        let unset = ApplicationSuiteDataArea(definition: suite, environment: [:], realHome: scratch.realHome)
        let empty = ApplicationSuiteDataArea(
            definition: suite, environment: [AppStorageLocation.testHomeVariable: ""], realHome: scratch.realHome)
        XCTAssertFalse(unset.isTestHome)
        XCTAssertFalse(empty.isTestHome)
        XCTAssertEqual(unset.url.standardizedFileURL, groupContainer(in: scratch.realHome).standardizedFileURL)
        XCTAssertEqual(empty.url, unset.url)
    }

    /// 1.2.8 (d): sandboxed or not, the same group id gives the same path.
    func test_1_2_8_pathIdenticalSandboxedOrNot() {
        let sandboxed = ApplicationSuiteFixture.definition(sandboxed: true)
        let open = ApplicationSuiteFixture.definition(sandboxed: false)
        for environment in [[:], scratch.testHomeEnvironment] {
            let one = ApplicationSuiteDataArea(
                definition: sandboxed, environment: environment, realHome: scratch.realHome)
            let other = ApplicationSuiteDataArea(definition: open, environment: environment, realHome: scratch.realHome)
            XCTAssertEqual(one.url, other.url)
            XCTAssertEqual(one.databaseURL(forApp: "ADEmail"), other.databaseURL(forApp: "ADEmail"))
        }
    }
}
