import Foundation
import Testing
@testable import AIPluginKit

/// Criterion 5.7 (b): a suite app's `Plugins` folder sits beside its database,
/// in its folder of the suite's data area under the home the app runs under,
/// `APP_TEST_HOME` included, and never under `Application Support`.
@Suite("AIPluginManager search paths")
@MainActor
struct AIPluginManagerSearchPathTests {

    private let group = "K2NA732JAX.com.agenticdevelopmentstudio.adkitchen"
    private let home = "/var/empty/p5-home"

    @Test("test_5_7_b_plugins: a suite app's Plugins folder is in the test home's group container")
    func test_5_7_b_pluginsFollowTheTestHome() {
        let manager = AIPluginManager(
            appName: "ADNotes", suiteAppGroup: group, environment: ["APP_TEST_HOME": home])

        let expected = "\(home)/Library/Group Containers/\(group)/ADNotes/Plugins"
        #expect(manager.searchPaths.map(\.path).contains(expected))
        #expect(!manager.searchPaths.contains { $0.path.contains("/Application Support/") })
    }

    @Test("test_5_7_b_plugins_no_test_home: without a test home the Plugins folder is in the user's group container")
    func test_5_7_b_pluginsWithoutATestHome() {
        let manager = AIPluginManager(appName: "ADGit", suiteAppGroup: group, environment: [:])

        let expected = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Group Containers/\(group)/ADGit/Plugins").path
        #expect(manager.searchPaths.map(\.path).contains(expected))
    }
}
