import Foundation
import AgenticDeveloperHubSDKCore

/// A `SecretStoring` seen as a `SecretKeychainLocation`, so a store can be
/// the current location a `RecoveringKeychainLocation` recovers into.
struct SecretStoringKeychainLocation: SecretKeychainLocation {

    let store: any SecretStoring

    func value(forAccount account: String) -> String? {
        store.get(forKey: account)
    }

    func read(forAccount account: String) throws -> String? {
        try store.read(forKey: account)
    }

    @discardableResult
    func set(_ value: String, forAccount account: String) -> Bool {
        store.set(value, forKey: account)
    }

    @discardableResult
    func delete(forAccount account: String) -> Bool {
        store.delete(forKey: account)
    }

    func exists(forAccount account: String) -> Bool {
        store.get(forKey: account) != nil
    }
}
