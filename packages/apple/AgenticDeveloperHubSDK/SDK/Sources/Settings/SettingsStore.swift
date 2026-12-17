//
//  SettingsStore.swift
//  AgenticDeveloperHubSDK
//
//  Created by Mike Fullerton on 4/27/26.
//
import Foundation
import Combine

@MainActor
open class SettingsStore: SettingsStorageProvider {

    private var settingsProvider: SettingsStorageProvider
    private var secureSettingsProvider: SecureSettingsStorageProvider

    /// One relay for the store's lifetime, fed from whichever providers are
    /// installed. Every `UserSetting` subscribes to `changes` once, when it is
    /// made, so swapping a provider must not hand out a new publisher: the
    /// settings made before the swap would never hear of a change again.
    private let relay = ChangeRelay()

    public init(
        with settingsProvider: SettingsStorageProvider = UserDefaultsSettingsStorageProvider(),
        secureSettingsProvider: SecureSettingsStorageProvider = KeychainSecureSettingsStorageProvider()
    ) {
        self.settingsProvider = settingsProvider
        self.secureSettingsProvider = secureSettingsProvider
        relay.settings = relay.forward(settingsProvider.changes)
        relay.secure = relay.forward(secureSettingsProvider.changes)
    }

    /// Publishes the key name whenever any value changes in either backing provider.
    ///
    /// A subscriber keeps the relay alive, so it goes on hearing the providers'
    /// changes after the store itself is released (a released
    /// `LayeredSettingsStore` passes its fallback's changes through).
    public var changes: AnyPublisher<String, Never> {
        let relay = relay
        return relay.subject
            .handleEvents(receiveCancel: { withExtendedLifetime(relay) {} })
            .eraseToAnyPublisher()
    }

    /// Publishes once each time a provider is installed
    /// (``installSettingsProvider(_:)``, ``installSecureSettingsProvider(_:)``):
    /// every key may now read a different value, so whatever mirrors one
    /// reads it again. ``changes`` names one key and cannot say "all of
    /// them"; `UserSettings.sharedChanges` turns this into its `nil`.
    public var reloads: AnyPublisher<Void, Never> {
        let relay = relay
        return relay.reloads
            .handleEvents(receiveCancel: { withExtendedLifetime(relay) {} })
            .eraseToAnyPublisher()
    }

    /// The provider non-secure keys go to now.
    public var settingsStorageProvider: SettingsStorageProvider { settingsProvider }

    /// The provider secure keys go to now.
    public var secureSettingsStorageProvider: SecureSettingsStorageProvider { secureSettingsProvider }

    /// Sends every non-secure key to `provider` from now on.
    ///
    /// The store stays the same object, so every `UserSetting` already made
    /// keeps working: ``reloads`` publishes, and each mirror reads its value
    /// from the new provider at once (a setting made before the suite opened
    /// would otherwise keep the old provider's value until its key changed). A
    /// provider that wraps the old one (`RoutedSettingsStorageProvider` does)
    /// reads `settingsStorageProvider` before installing itself.
    public func installSettingsProvider(_ provider: SettingsStorageProvider) {
        settingsProvider = provider
        relay.settings = relay.forward(provider.changes)
        relay.reloads.send()
    }

    /// Sends every secure key to `provider` from now on, as
    /// ``installSettingsProvider(_:)`` does for the non-secure keys.
    public func installSecureSettingsProvider(_ provider: SecureSettingsStorageProvider) {
        secureSettingsProvider = provider
        relay.secure = relay.forward(provider.changes)
        relay.reloads.send()
    }

    public func get<Value: Codable & Sendable>(_ key: any StorableSetting<Value>) -> Value {
        Self.readObserver?.didRead(key, from: self)
        return storageProvider(for: key).get(key)
    }

    /// Told of every read from every store, so a caller can learn which
    /// settings a piece of UI reads while it builds (the settings window's
    /// scripting catalog does). Nil, the default, costs one load per read.
    public static weak var readObserver: (any SettingsReadObserving)?

    public func set<Value>(_ value: Value, for key: any StorableSetting<Value>)
    where Value: Decodable, Value: Encodable, Value: Sendable {
        storageProvider(for: key).set(value, for: key)
    }

    public func remove<Value>(_ key: any StorableSetting<Value>)
    where Value: Decodable, Value: Encodable, Value: Sendable {
        storageProvider(for: key).remove(key)
    }

    public func contains<Value>(_ key: any StorableSetting<Value>) -> Bool
    where Value: Decodable, Value: Encodable, Value: Sendable {
        storageProvider(for: key).contains(key)
    }

    /// Non-secure keys only: secure values are never enumerated.
    public func keys(withPrefix prefix: String) -> [String] {
        settingsProvider.keys(withPrefix: prefix)
    }
}

extension SettingsStore {
    private func storageProvider<Value>(for key: any StorableSetting<Value>) -> SettingsStorageProvider {
        key.isSecure ? secureSettingsProvider : settingsProvider
    }
}

/// The subjects `SettingsStore.changes` and `reloads` publish and the subscriptions that
/// feed it from the installed providers. Held by the store and by every
/// subscriber's chain, so it outlives whichever goes first.
private final class ChangeRelay {
    let subject = PassthroughSubject<String, Never>()
    let reloads = PassthroughSubject<Void, Never>()
    var settings: AnyCancellable?
    var secure: AnyCancellable?

    func forward(_ publisher: AnyPublisher<String, Never>) -> AnyCancellable {
        let subject = subject
        return publisher.sink { name in subject.send(name) }
    }
}

/// Hears every `SettingsStore.get`: see `SettingsStore.readObserver`.
@MainActor
public protocol SettingsReadObserving: AnyObject {
    func didRead<Value: Codable & Sendable>(_ key: any StorableSetting<Value>, from store: SettingsStore)
}
