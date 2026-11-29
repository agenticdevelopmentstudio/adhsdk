import XCTest
@testable import AgenticDeveloperHubSDKDatabase

final class AppStorageLocationTests: XCTestCase {

    func testStripsSpacesFromADisplayName() {
        XCTAssertEqual(AppStorageLocation.token(for: "Coffee Grinder"), "CoffeeGrinder")
    }

    func testLeavesASingleWordNameAlone() {
        XCTAssertEqual(AppStorageLocation.token(for: "Percolator"), "Percolator")
    }

    func testStripsPunctuationAndPathSeparators() {
        XCTAssertEqual(AppStorageLocation.token(for: "Coffee/Grinder 2.0"), "CoffeeGrinder20")
    }

    func testFallsBackWhenNothingUsableSurvives() {
        XCTAssertEqual(AppStorageLocation.token(for: "   "), "AgenticDeveloperHubSDK")
    }

    func testDirectoryIsTheLowercasedTokenAsADotfolder() {
        let home = URL(fileURLWithPath: "/tmp/home")
        XCTAssertEqual(
            AppStorageLocation.directory(inHome: home, token: "CoffeeGrinder").path,
            "/tmp/home/.coffeegrinder")
    }

    /// Capitalization in a display name is cosmetic, so it must not move the
    /// store. This is the property that makes it safe for the files inside the
    /// directory to be named for their contents rather than for the app.
    func testDirectoryIgnoresTheCaseOfTheToken() {
        let home = URL(fileURLWithPath: "/tmp/home")
        XCTAssertEqual(
            AppStorageLocation.directory(inHome: home, token: "COFFEEgrinder").path,
            AppStorageLocation.directory(inHome: home, token: "CoffeeGrinder").path)
    }

    // MARK: - Support folder and database

    func testSupportDirectoryIsTheDisplayNameUnderApplicationSupport() {
        let home = URL(fileURLWithPath: "/tmp/home")
        XCTAssertEqual(
            AppStorageLocation.supportDirectory(inHome: home, displayName: "Coffee Grinder").path,
            "/tmp/home/Library/Application Support/Coffee Grinder")
    }

    func testDatabaseIsNamedForTheAppInsideItsSupportDirectory() {
        let support = AppStorageLocation.supportDirectory(
            inHome: URL(fileURLWithPath: "/tmp/home"), displayName: "ADKitchen")
        XCTAssertEqual(
            AppStorageLocation.databaseURL(inSupportDirectory: support, displayName: "ADKitchen").path,
            "/tmp/home/Library/Application Support/ADKitchen/ADKitchen.db")
    }

    func testSupportDirectoryFollowsTheTestHome() {
        let directory = AppStorageLocation.supportDirectory(
            environment: ["APP_TEST_HOME": "/tmp/scratch"],
            home: URL(fileURLWithPath: "/tmp/home"), displayName: "ADNotes")
        XCTAssertEqual(directory.path, "/tmp/scratch/Library/Application Support/ADNotes")
    }

    func testAnEmptyTestHomeCountsAsUnset() {
        let directory = AppStorageLocation.supportDirectory(
            environment: ["APP_TEST_HOME": ""],
            home: URL(fileURLWithPath: "/tmp/home"), displayName: "ADNotes")
        XCTAssertEqual(directory.path, "/tmp/home/Library/Application Support/ADNotes")
    }

    func testFolderNameReplacesPathSeparatorsAndFallsBackWhenEmpty() {
        XCTAssertEqual(AppStorageLocation.folderName(for: "Coffee/Grinder: 2"), "Coffee-Grinder- 2")
        XCTAssertEqual(AppStorageLocation.folderName(for: "  "), "AgenticDeveloperHubSDK")
        XCTAssertEqual(AppStorageLocation.folderName(for: ".."), "AgenticDeveloperHubSDK")
    }

    /// On macOS the platform switch must give the same home it replaced. The
    /// iOS branch (`NSHomeDirectory()`) is guarded by adh-daemon's iOS build
    /// of this framework, since this bundle is macOS only.
    func testCurrentUserHomeIsTheUsersHomeOnMacOS() {
        XCTAssertEqual(
            AppStorageLocation.currentUserHome.standardizedFileURL.path,
            FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path)
    }
}
