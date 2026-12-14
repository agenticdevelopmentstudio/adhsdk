import XCTest
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// `WindowManager.defaultStorage(environment:sharedSettings:)`: a run under a
/// scratch home keeps its windows in a file inside that home, never in the
/// app's settings (its real defaults domain); a run without one keeps them in
/// the settings, as every installation always has.
///
/// The settings are an in-memory store standing in for `UserSettings.shared`,
/// so nothing here reaches a real defaults domain either way.
@MainActor
final class WindowManagerDefaultStorageTests: XCTestCase {

    private var home: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        home = FileManager.default.temporaryDirectory
            .appendingPathComponent("WindowManagerDefaultStorageTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: home)
        try super.tearDownWithError()
    }

    private func makeSettings() -> SettingsStore {
        SettingsStore(
            with: InMemorySettingsStorageProvider(),
            secureSettingsProvider: InMemorySecureSettingsStorageProvider()
        )
    }

    func testUnderATestHomeTheDefaultStorageWritesIntoTheTestHomeAndNotTheSharedSettings() throws {
        let settings = makeSettings()
        let storage = WindowManager.defaultStorage(
            environment: ["APP_TEST_HOME": home.path], sharedSettings: settings
        )

        storage.saveVisibility(true, for: "web-downloads")
        storage.saveState(PersistedWindowState(placements: [:]), for: "web-downloads")

        let file = WindowManager.testHomeStorageURL(inHome: home)
        XCTAssertTrue(file.path.hasPrefix(home.path + "/"), "the file lies inside the test home")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(settings.keys(withPrefix: ""), [], "nothing reaches the app's settings")

        // A second launch under the same home reads its own windows back.
        let relaunched = PropertyListWindowStateStorage(fileURL: file)
        XCTAssertEqual(relaunched.loadVisibility(for: "web-downloads"), true)
        XCTAssertNotNil(relaunched.loadState(for: "web-downloads"))
        XCTAssertEqual(relaunched.visibleWindowIDs(), ["web-downloads"])
    }

    func testWithoutATestHomeTheDefaultStorageIsTheSharedSettings() {
        let environments: [[String: String]] = [[:], ["APP_TEST_HOME": ""]]
        for environment in environments {
            let settings = makeSettings()
            let storage = WindowManager.defaultStorage(environment: environment, sharedSettings: settings)

            storage.saveVisibility(true, for: "web-downloads")

            XCTAssertEqual(
                settings.keys(withPrefix: WindowStateNamespace.qualify("WindowVisible_")),
                [WindowStateNamespace.qualify("WindowVisible_web-downloads")],
                "environment \(environment)"
            )
            XCTAssertFalse(FileManager.default.fileExists(atPath: home.path))
        }
    }

    func testRemovingAWindowsStateFromTheTestHomeFileForgetsIt() {
        let storage = PropertyListWindowStateStorage(fileURL: WindowManager.testHomeStorageURL(inHome: home))
        storage.saveVisibility(true, for: "notes")
        storage.removeVisibility(for: "notes")

        let relaunched = PropertyListWindowStateStorage(fileURL: WindowManager.testHomeStorageURL(inHome: home))
        XCTAssertNil(relaunched.loadVisibility(for: "notes"))
        XCTAssertEqual(relaunched.visibleWindowIDs(), [])
    }
}
