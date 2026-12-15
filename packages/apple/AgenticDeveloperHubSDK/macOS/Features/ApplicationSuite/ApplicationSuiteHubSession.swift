import AgenticDeveloperHubSDKCore
import Foundation

/// The hub account's session as one value for the whole suite: the three
/// items `KeychainSessionStore(keyPrefix: "adh.api")` keeps (the token, its
/// kind and the refresh token, `SharedSettingKeys.hubSession`), kept instead
/// in the suite's shared secure location: the shared Keychain group under
/// the suite's id, or under a scratch home the in-memory one every app's
/// settings share (`ApplicationSuiteSettings.secureProvider.sharedKeychain`).
/// They are the suite's secure shared settings of the same names, so a
/// `SettingsStore` with the suite's providers reads the same values.
///
/// Signing in through one app is signing in for every app of the suite;
/// signing out in any app signs every app out. A hub `SessionStore` over
/// this (`KeyValueSessionStore` in the hub's sign-in) is what an app hands
/// its hub account. Thread-safe as its location is, so the sign-in may call
/// it from any thread.
public struct ApplicationSuiteHubSession: Sendable {

    /// The token's item.
    public static let tokenKey = SharedSettingKeys.hubSession[0]
    /// The token kind's item.
    public static let kindKey = SharedSettingKeys.hubSession[1]
    /// The refresh token's item.
    public static let refreshKey = SharedSettingKeys.hubSession[2]

    /// The shared secure location.
    public let keychain: any AIProviderSecretKeychain

    public init(keychain: any AIProviderSecretKeychain) {
        self.keychain = keychain
    }

    /// The session of the suite whose settings are `settings`.
    @MainActor
    public init(settings: ApplicationSuiteSettings) {
        self.init(keychain: settings.secureProvider.sharedKeychain)
    }

    /// The item called `key`, or nil when there is none.
    public func value(forKey key: String) -> String? {
        keychain.value(forAccount: key)
    }

    /// Stores `value` as the item called `key`.
    public func set(_ value: String, forKey key: String) {
        keychain.set(value, forAccount: key)
    }

    /// Removes the item called `key`.
    public func delete(forKey key: String) {
        keychain.delete(forAccount: key)
    }

    /// Whether a token is stored: the suite is signed in.
    public var isSignedIn: Bool { value(forKey: Self.tokenKey) != nil }

    /// Removes every item: signs every app of the suite out.
    public func clear() {
        SharedSettingKeys.hubSession.forEach { delete(forKey: $0) }
    }
}
