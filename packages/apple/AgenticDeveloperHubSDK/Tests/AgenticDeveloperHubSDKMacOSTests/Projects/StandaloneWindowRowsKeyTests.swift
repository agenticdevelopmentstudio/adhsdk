import Foundation
import Testing
@testable import AgenticDeveloperHubSDKMacOS

/// The key a standalone window kind's reopen-at-launch list is stored under:
/// the user's own key at home, one per scratch home under `APP_TEST_HOME`, so
/// a scratch home's windows reopen on relaunch (keeping their rows and the ids
/// built from them) and the user's list is never read or written.
@Suite("StandaloneWindowRows.restoreListKey")
struct StandaloneWindowRowsKeyTests {

    @Test("The user's own home keeps the bare key")
    func theUsersHomeKeepsTheBareKey() {
        #expect(StandaloneWindowRows.restoreListKey("open_git_window_roots", environment: [:])
            == "open_git_window_roots")
    }

    @Test("An empty APP_TEST_HOME counts as unset")
    func anEmptyTestHomeCountsAsUnset() {
        #expect(StandaloneWindowRows.restoreListKey("open_git_window_roots", environment: ["APP_TEST_HOME": ""])
            == "open_git_window_roots")
    }

    @Test("A scratch home gets a key of its own, the same on every launch")
    func aScratchHomeGetsAKeyOfItsOwn() {
        let environment = ["APP_TEST_HOME": "/tmp/scratch/home-git"]
        let first = StandaloneWindowRows.restoreListKey("open_git_window_roots", environment: environment)
        let second = StandaloneWindowRows.restoreListKey("open_git_window_roots", environment: environment)
        #expect(first == "open_git_window_roots@/tmp/scratch/home-git")
        #expect(first == second)
    }

    @Test("Two scratch homes never share a list")
    func twoScratchHomesNeverShareAList() {
        let one = StandaloneWindowRows.restoreListKey("open_file_browser_directories",
                                                      environment: ["APP_TEST_HOME": "/tmp/a"])
        let two = StandaloneWindowRows.restoreListKey("open_file_browser_directories",
                                                      environment: ["APP_TEST_HOME": "/tmp/b"])
        #expect(one != two)
    }
}
