import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import Foundation

/// A scratch root for one Application Suite test: a scratch home for
/// `APP_TEST_HOME` and a stand-in for the real home, both under the
/// process's temporary folder, never the owner's home.
struct ApplicationSuiteScratch {
    let root: URL
    let testHome: URL
    let realHome: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ApplicationSuiteTests-\(UUID().uuidString)", isDirectory: true)
        testHome = root.appendingPathComponent("scratch-home", isDirectory: true)
        realHome = root.appendingPathComponent("real-home", isDirectory: true)
        try FileManager.default.createDirectory(at: testHome, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: realHome, withIntermediateDirectories: true)
    }

    /// The environment of a process run under the scratch home.
    var testHomeEnvironment: [String: String] { [AppStorageLocation.testHomeVariable: testHome.path] }

    /// A stand-in for the real group suite: the defaults suite of the
    /// preferences file the real home's group container would hold.
    func realGroupSuite(groupID: String) -> UserDefaults {
        let file = ApplicationSuiteDataArea.containerURL(groupID: groupID, home: realHome)
            .appendingPathComponent("Library/Preferences/\(groupID).plist", isDirectory: false)
        // swiftlint:disable:next force_unwrapping
        return UserDefaults(suiteName: file.path)!
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}

/// The Kitchen-shaped suite the tests describe.
enum ApplicationSuiteFixture {
    static let suiteID = "com.agenticdevelopmentstudio.adkitchen"
    static let groupID = "K2NA732JAX.com.agenticdevelopmentstudio.adkitchen"
    static let hostName = "Agentic Developer Kitchen"

    static func definition(
        helpers: [String] = ["ADEmail", "ADWeb"], daemon: String? = nil, sandboxed: Bool = false
    ) -> ApplicationSuiteDefinition {
        .scheme(
            id: suiteID, hostName: hostName, helperNames: helpers, daemonName: daemon,
            appGroupID: groupID, isSandboxed: sandboxed)
    }
}

/// A setting key that does not touch `UserSettings.shared` as `UserSetting` does.
@MainActor
struct SuiteTestKey<Value: Codable & Sendable>: StorableSetting {
    let name: String
    let defaultValue: Value
    var isSecure = false
}
