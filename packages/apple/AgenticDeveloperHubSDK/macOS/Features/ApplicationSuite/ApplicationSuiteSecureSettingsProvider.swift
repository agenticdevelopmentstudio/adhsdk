import AgenticDeveloperHubSDKCore
import Combine
import Foundation
import os

/// The secure settings of one app of a suite: a shared secure key goes to
/// `sharedKeychain`, the Keychain access group every app of the suite shares
/// (`com.agenticdevelopmentstudio.shared`, team-prefixed), filed under the
/// suite's id; a per-app secure key goes to `perApp`, the app's own secure
/// provider. A secure value is never written anywhere else.
///
/// Values are stored as strings, as `KeychainSecureSettingsStorageProvider`
/// stores them: a `String` as it is, anything else as its JSON.
@MainActor
public final class ApplicationSuiteSecureSettingsProvider: SecureSettingsStorageProvider, Loggable {
    public static nonisolated let logger = makeLogger()

    /// The shared Keychain location.
    public let sharedKeychain: any AIProviderSecretKeychain

    /// The app's own secure provider.
    public let perApp: SecureSettingsStorageProvider

    /// Which keys are shared.
    public let sharedKeys: SharedSettingKeys

    private let changeSubject = PassthroughSubject<String, Never>()
    private let changeStream: AnyPublisher<String, Never>
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(
        sharedKeychain: any AIProviderSecretKeychain,
        perApp: SecureSettingsStorageProvider,
        sharedKeys: SharedSettingKeys = .applicationSuite
    ) {
        self.sharedKeychain = sharedKeychain
        self.perApp = perApp
        self.sharedKeys = sharedKeys
        changeStream = changeSubject.merge(with: perApp.changes).eraseToAnyPublisher()
    }

    private func isShared(_ name: String) -> Bool {
        ApplicationSuiteSettingScope.scope(of: name, sharedKeys: sharedKeys) == .shared
    }

    // MARK: - SettingsStorageProvider

    public var changes: AnyPublisher<String, Never> { changeStream }

    public func get<Value: Codable & Sendable>(_ key: any StorableSetting<Value>) -> Value {
        guard isShared(key.name) else { return perApp.get(key) }
        guard let stored = sharedKeychain.value(forAccount: key.name) else { return key.defaultValue }
        if Value.self == String.self, let string = stored as? Value { return string }
        guard let data = stored.data(using: .utf8), let value = try? decoder.decode(Value.self, from: data) else {
            return key.defaultValue
        }
        return value
    }

    public func set<Value: Codable & Sendable>(_ value: Value, for key: any StorableSetting<Value>) {
        guard isShared(key.name) else {
            perApp.set(value, for: key)
            return
        }
        let string: String?
        if let raw = value as? String {
            string = raw
        } else {
            string = (try? encoder.encode(value)).flatMap { String(data: $0, encoding: .utf8) }
        }
        let name = key.name
        guard let string else {
            Self.logger.error("Secure shared setting \(name, privacy: .public) does not encode")
            return
        }
        guard sharedKeychain.set(string, forAccount: name) else {
            Self.logger.error("Secure shared setting \(name, privacy: .public): the Keychain refused the write")
            return
        }
        changeSubject.send(name)
    }

    public func remove<Value: Codable & Sendable>(_ key: any StorableSetting<Value>) {
        guard isShared(key.name) else {
            perApp.remove(key)
            return
        }
        sharedKeychain.delete(forAccount: key.name)
        changeSubject.send(key.name)
    }

    public func contains<Value: Codable & Sendable>(_ key: any StorableSetting<Value>) -> Bool {
        isShared(key.name) ? sharedKeychain.exists(forAccount: key.name) : perApp.contains(key)
    }
}
