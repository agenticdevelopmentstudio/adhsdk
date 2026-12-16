import AgenticDeveloperHubSDKCore
import Combine
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Review finding 8.6: a process's own write folds only the keys it wrote
/// into the snapshot, so another process's change that is still waiting for
/// its reload is published when the reload runs. The defaults suite is a
/// scratch preferences file; "another process" is a write straight to the
/// suite with no reload yet, which is what a change looks like between its
/// stamp arriving and the queued reload running.
@MainActor
final class ApplicationSuiteSharedPreferencesTests: XCTestCase {

    private var scratch: ApplicationSuiteScratch!
    private var defaults: UserDefaults!
    private var preferences: ApplicationSuiteSharedPreferences!
    private var published: [String] = []
    private var subscription: AnyCancellable?

    override func setUp() async throws {
        try await super.setUp()
        scratch = try ApplicationSuiteScratch()
        let file = scratch.testHome.appendingPathComponent("SharedPreferencesTests.plist", isDirectory: false)
        defaults = try XCTUnwrap(UserDefaults(suiteName: file.path))
        preferences = ApplicationSuiteSharedPreferences(defaults: defaults)
        published = []
        subscription = preferences.changes.sink { [weak self] in self?.published.append($0) }
    }

    override func tearDown() async throws {
        subscription = nil
        preferences = nil
        scratch.remove()
        try await super.tearDown()
    }

    /// 8.6 (a): a remote change pending when this process writes another
    /// shared key is still published by the next reload.
    func test_8_6_k_remoteChangePendingAtLocalWriteIsPublished() {
        defaults.set("dark", forKey: SharedSettingKeys.appearanceMode)  // another process, not reloaded yet
        defaults.set("solarized-dark", forKey: SharedSettingKeys.activeThemeID)
        preferences.noteLocalChange(keys: [SharedSettingKeys.activeThemeID])
        preferences.reload()
        XCTAssertEqual(published, [SharedSettingKeys.appearanceMode])
    }

    /// 8.6 (b): the key this process wrote is never published back to it,
    /// and a removal is folded as well as a write.
    func test_8_6_k_localWriteAndRemovalNotPublished() {
        defaults.set("solarized-dark", forKey: SharedSettingKeys.activeThemeID)
        preferences.noteLocalChange(keys: [SharedSettingKeys.activeThemeID])
        preferences.reload()
        defaults.removeObject(forKey: SharedSettingKeys.activeThemeID)
        preferences.noteLocalChange(keys: [SharedSettingKeys.activeThemeID])
        preferences.reload()
        XCTAssertEqual(published, [])
    }
}
