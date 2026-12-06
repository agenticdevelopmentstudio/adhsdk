import Foundation
import AgenticDeveloperHubSDKCore
import AIPluginKit

/// Where a model entry's secret field values live, one value per entry and
/// field. The seam tests replace; the live one is `SharedGroupModelSecrets`.
public protocol ModelSecretStore: Sendable {
    func value(for entry: UUID, field: String) -> String?
    func set(_ value: String, for entry: UUID, field: String) throws
    /// Removes the secret; an absent one is not an error.
    func remove(for entry: UUID, field: String) throws
    /// The value the app's own provider settings hold for `field` of the
    /// configuration with this id: the account registry secrets shared before
    /// they had their own namespace. Read only by
    /// `ModelRegistry.migrateLegacySecrets`; a store never writes or removes it.
    func legacyValue(for entry: UUID, field: String) -> String?
}

extension ModelSecretStore {
    /// A store with no legacy accounts has nothing to migrate.
    public func legacyValue(for entry: UUID, field: String) -> String? { nil }
}

public enum ModelSecretStoreError: Error, LocalizedError, Equatable {
    case writeFailed(field: String)
    case removeFailed(field: String)

    public var errorDescription: String? {
        switch self {
        case .writeFailed(let field): return "Could not store the secret '\(field)' in the Keychain"
        case .removeFailed(let field): return "Could not remove the secret '\(field)' from the Keychain"
        }
    }
}

/// The registry's secrets in the studio's shared Keychain group, under the
/// same service the apps' own AI provider settings use but in an account
/// namespace of their own (`account(entry:field:)`: `model-registry.` before
/// the provider account name). An imported entry keeps its configuration's
/// id, so sharing the provider accounts let removing or editing the entry
/// delete or overwrite the app's own key; the import copies the values
/// instead. A write posts the apps' change notification, so a process
/// memoizing a secret re-reads it.
public struct SharedGroupModelSecrets: ModelSecretStore {

    private let keychain: any AIProviderSecretKeychain
    private let changeNotificationName: String?

    /// - Parameters:
    ///   - keychain: where the values go. Nil picks the shared group when this
    ///     process is entitled to it, else the same service in the process's
    ///     own Keychain (a build without the entitlement still works, alone).
    ///   - changeNotificationName: the Darwin notification posted after a
    ///     write; nil posts nothing.
    public init(
        keychain: (any AIProviderSecretKeychain)? = nil,
        changeNotificationName: String? = AIProviderSharedSecretsProvider.changeNotificationName
    ) {
        if let keychain {
            self.keychain = keychain
        } else if let group = KeychainHelper.entitledAccessGroup(SharedGroupAIProviderKeychain.groupName) {
            self.keychain = SharedGroupAIProviderKeychain(accessGroup: group)
        } else {
            self.keychain = ServiceKeychain(service: SharedGroupAIProviderKeychain.service)
        }
        self.changeNotificationName = changeNotificationName
    }

    /// The prefix that keeps the registry's accounts apart from the providers'.
    public static let accountPrefix = "model-registry."

    /// The Keychain account of one registry secret:
    /// `model-registry.aiplugin.config.<UUID>.field.<field>`.
    public static func account(entry: UUID, field: String) -> String {
        accountPrefix + AIProviderConfigKeys.fieldKey(config: entry, field: field)
    }

    public func value(for entry: UUID, field: String) -> String? {
        keychain.value(forAccount: Self.account(entry: entry, field: field))
    }

    /// The app's own provider account (`AIProviderConfigKeys.fieldKey`) in the
    /// same Keychain location. Read only: this type never writes or deletes it.
    public func legacyValue(for entry: UUID, field: String) -> String? {
        keychain.value(forAccount: AIProviderConfigKeys.fieldKey(config: entry, field: field))
    }

    public func set(_ value: String, for entry: UUID, field: String) throws {
        guard keychain.set(value, forAccount: Self.account(entry: entry, field: field)) else {
            throw ModelSecretStoreError.writeFailed(field: field)
        }
        announce()
    }

    public func remove(for entry: UUID, field: String) throws {
        guard keychain.delete(forAccount: Self.account(entry: entry, field: field)) else {
            throw ModelSecretStoreError.removeFailed(field: field)
        }
        announce()
    }

    private func announce() {
        guard let changeNotificationName else { return }
        DarwinNotificationSignal(name: changeNotificationName).post()
    }

    /// One service in the process's default Keychain, for a binary without the
    /// shared-group entitlement.
    struct ServiceKeychain: AIProviderSecretKeychain {
        let service: String

        func value(forAccount account: String) -> String? {
            KeychainHelper.get(forKey: account, service: service)
        }

        func set(_ value: String, forAccount account: String) -> Bool {
            KeychainHelper.set(value, forKey: account, service: service)
        }

        func delete(forAccount account: String) -> Bool {
            KeychainHelper.delete(forKey: account, service: service)
        }

        func exists(forAccount account: String) -> Bool {
            value(forAccount: account) != nil
        }
    }
}
