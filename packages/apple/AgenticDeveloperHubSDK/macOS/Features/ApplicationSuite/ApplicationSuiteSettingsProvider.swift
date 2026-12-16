import AgenticDeveloperHubSDKCore
import Combine
import Foundation

/// The non-secure settings of one app of a suite: each key goes where its
/// scope (`ApplicationSuiteSettingScope`) says.
///
/// - A **shared** key reads and writes the suite's shared preferences, so
///   every app of the suite reads the same value. Each write or removal is
///   followed by `ApplicationSuiteSharedPreferences.noteLocalChange(keys:)`, which
///   tells the other processes; their changes come back on ``changes``.
/// - A **per-app** key reads and writes `perApp`, the app's own preferences
///   file in its folder of the data area, which no other app opens.
@MainActor
public final class ApplicationSuiteSettingsProvider: SettingsStorageProvider {

    /// The suite's shared preferences, and the other processes' changes.
    public let sharedPreferences: ApplicationSuiteSharedPreferences

    /// The app's own preferences.
    public let perAppDefaults: UserDefaults

    private let shared: UserDefaultsSettingsStorageProvider
    private let perApp: UserDefaultsSettingsStorageProvider
    private let changeStream: AnyPublisher<String, Never>

    public init(sharedPreferences: ApplicationSuiteSharedPreferences, perAppDefaults: UserDefaults) {
        self.sharedPreferences = sharedPreferences
        self.perAppDefaults = perAppDefaults
        let shared = UserDefaultsSettingsStorageProvider(defaults: sharedPreferences.defaults)
        let perApp = UserDefaultsSettingsStorageProvider(defaults: perAppDefaults)
        self.shared = shared
        self.perApp = perApp
        changeStream = shared.changes
            .merge(with: perApp.changes, sharedPreferences.changes)
            .eraseToAnyPublisher()
    }

    /// The scope a key is stored by.
    public func scope(of name: String) -> ApplicationSuiteSettingScope {
        ApplicationSuiteSettingScope.scope(of: name, sharedKeys: sharedPreferences.sharedKeys)
    }

    private func provider(for name: String) -> UserDefaultsSettingsStorageProvider {
        scope(of: name) == .shared ? shared : perApp
    }

    // MARK: - SettingsStorageProvider

    public var changes: AnyPublisher<String, Never> { changeStream }

    public func get<Value: Codable & Sendable>(_ key: any StorableSetting<Value>) -> Value {
        provider(for: key.name).get(key)
    }

    public func set<Value: Codable & Sendable>(_ value: Value, for key: any StorableSetting<Value>) {
        provider(for: key.name).set(value, for: key)
        if scope(of: key.name) == .shared {
            sharedPreferences.noteLocalChange(keys: [key.name])
        }
    }

    public func remove<Value: Codable & Sendable>(_ key: any StorableSetting<Value>) {
        provider(for: key.name).remove(key)
        if scope(of: key.name) == .shared {
            sharedPreferences.noteLocalChange(keys: [key.name])
        }
    }

    public func contains<Value: Codable & Sendable>(_ key: any StorableSetting<Value>) -> Bool {
        provider(for: key.name).contains(key)
    }

    public func keys(withPrefix prefix: String) -> [String] {
        let sharedNames = shared.keys(withPrefix: prefix).filter { scope(of: $0) == .shared }
        let ownNames = perApp.keys(withPrefix: prefix).filter { scope(of: $0) == .perApp }
        return Array(Set(sharedNames).union(ownNames)).sorted()
    }
}
