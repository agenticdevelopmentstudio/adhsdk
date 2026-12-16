import Foundation
import Security

/// The items one service keeps in the file-based login keychain, outside
/// every access group: where `KeychainHelper` and the hub client's
/// `HubKeychainHelper` filed an app's secrets under its bundle id, with no
/// access group and no data-protection keychain. A retired bundle id's
/// secrets are still there after the app was given a new one.
public struct LoginKeychainLocation: SecretKeychainLocation {

    /// The service the items are filed under.
    public let service: String

    public init(service: String) {
        self.service = service
    }

    private func query(forAccount account: String) -> [String: Any] {
        KeychainHelper.makeQuery(account: account, accessGroup: nil, dataProtection: false, service: service)
    }

    public func value(forAccount account: String) -> String? {
        try? read(forAccount: account)
    }

    public func read(forAccount account: String) throws -> String? {
        var query = query(forAccount: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            return (result as? Data).flatMap { String(data: $0, encoding: .utf8) }
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainReadError(status: status)
        }
    }

    @discardableResult
    public func set(_ value: String, forAccount account: String) -> Bool {
        delete(forAccount: account)
        var query = query(forAccount: account)
        query[kSecValueData as String] = Data(value.utf8)
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    @discardableResult
    public func delete(forAccount account: String) -> Bool {
        let status = SecItemDelete(query(forAccount: account) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    public func exists(forAccount account: String) -> Bool {
        var query = query(forAccount: account)
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }
}
