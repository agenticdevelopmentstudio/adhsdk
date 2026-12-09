import Foundation
import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKAgents

/// Where an app's AI provider configurations are kept, chosen when the app
/// composes its `AIPluginsCoordinator`.
public enum AIProviderStorage: Equatable, Sendable {
    /// The app's own settings and Keychain (`UserSettingsAIProviderConfigBacking`):
    /// the defaults keys `aiplugin.configurations`, `aiplugin.config.<uuid>.*`
    /// and the Keychain items under the app's service, as always.
    case appSettings
    /// One JSON file holding everything, secrets included
    /// (`FileAIProviderConfigBacking`). A scratch home's only.
    case file(URL)

    /// ``appSettings``, or under `APP_TEST_HOME` the file
    /// `<APP_TEST_HOME>/Library/Application Support/<Name>/AIProviders.json`:
    /// the app's real defaults domain and Keychain follow no test home, so a
    /// scratch run that kept its providers there would edit the user's.
    public static func forLaunch(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        displayName: String = AppStorageLocation.displayName
    ) -> AIProviderStorage {
        guard let home = environment[AppStorageLocation.testHomeVariable], !home.isEmpty else {
            return .appSettings
        }
        let support = AppStorageLocation.supportDirectory(
            inHome: URL(fileURLWithPath: home, isDirectory: true), displayName: displayName)
        return .file(support.appendingPathComponent(FileAIProviderConfigBacking.fileName, isDirectory: false))
    }
}
