import XCTest
@testable import AgenticDeveloperHubSDKCore

/// `PrivacyTestingWords.stop()`: what a test that composed testing words
/// calls when it ends, so the process-wide `isAvailable` does not leak into
/// the next test (application-suite phase 11 review, finding 4).
@MainActor
final class PrivacyTestingWordsTests: XCTestCase {

    private func makeTestingWords() -> PrivacyTestingWords {
        let vault = PrivacyWordsVault(store: InMemoryPrivacyWordStore(), authenticator: UnattendedOwnerAuthenticator())
        let settings = UserSettings(
            with: InMemorySettingsStorageProvider(),
            secureSettingsProvider: InMemorySecureSettingsStorageProvider())
        return PrivacyTestingWords(vault: vault, settings: settings)
    }

    func test_11_4_k_startThenStopLeavesTestingWordsUnavailable() {
        let testingWords = makeTestingWords()
        testingWords.start()
        XCTAssertTrue(PrivacyTestingWords.isAvailable)
        testingWords.stop()
        XCTAssertFalse(PrivacyTestingWords.isAvailable)
    }
}
