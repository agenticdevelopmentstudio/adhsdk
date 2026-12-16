import Foundation
import AgenticDeveloperHubSDKCore

/// A `SecretStoring` that still finds a secret filed under a retired service:
/// `store` first, then each retired location, newest first. A secret found in
/// a retired location is stored again in `store` and the retired item is left
/// where it is (`RecoveringKeychainLocation`, the one recovery every renamed
/// app's secrets go through).
///
/// Writes go to `store` alone; a delete removes the retired copies too, so a
/// cleared secret stays cleared.
public struct RecoveringSecretStore: SecretStoring {

    /// Where the secrets are kept now.
    public let store: any SecretStoring

    private let location: RecoveringKeychainLocation

    /// - Parameters:
    ///   - store: where the secrets are kept now.
    ///   - retired: where they were kept before, newest first.
    public init(store: any SecretStoring, retired: [any SecretKeychainLocation]) {
        self.store = store
        self.location = RecoveringKeychainLocation(
            current: SecretStoringKeychainLocation(store: store), retired: retired)
    }

    public func get(forKey key: String) -> String? {
        location.value(forAccount: key)
    }

    public func read(forKey key: String) throws -> String? {
        try location.read(forAccount: key)
    }

    @discardableResult
    public func set(_ value: String, forKey key: String) -> Bool {
        store.set(value, forKey: key)
    }

    @discardableResult
    public func delete(forKey key: String) -> Bool {
        location.delete(forAccount: key)
    }

    @discardableResult
    public func deleteLegacy(forKey key: String) -> Bool {
        store.deleteLegacy(forKey: key)
    }
}

extension RecoveringSecretStore {

    /// The Keychain under `service` (`KeychainSecretStore(service:)`), finding
    /// a secret still filed under one of `retiredServices`, newest first, in
    /// the login keychain where `KeychainHelper` filed it under the old id.
    public static func keychain(service: String?, retiredServices: [String]) -> RecoveringSecretStore {
        RecoveringSecretStore(
            store: KeychainSecretStore(service: service),
            retired: retiredServices.map { LoginKeychainLocation(service: $0) })
    }
}
