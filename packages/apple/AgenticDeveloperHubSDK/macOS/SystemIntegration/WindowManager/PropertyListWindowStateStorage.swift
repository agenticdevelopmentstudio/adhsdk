import Foundation
import os

/// `WindowStateStorage` kept in one property-list file of its own, outside
/// every defaults domain.
///
/// For a run under a scratch home (`APP_TEST_HOME`): the default storage is
/// the app's real defaults domain, which a scratch home does not move, so a
/// test copy's windows would otherwise overwrite the owner's saved layout and
/// visibility (and reopen the owner's windows in the test copy).
/// `WindowManager.defaultStorage(environment:sharedSettings:)` puts this file in
/// the scratch home's support folder, which goes away with the scratch home.
///
/// Keys are spelled as `SettingsStoreWindowStateStorage` spells them,
/// namespace included, with the state as JSON data and the visibility as a
/// native `Bool`, so a file read beside a defaults domain reads the same.
/// The file is read once, on first use, and rewritten atomically after every
/// change: window state changes at the pace of a person moving windows.
@MainActor
public final class PropertyListWindowStateStorage: WindowStateStorage {

    public let fileURL: URL
    private let keyPrefix: String
    private let visibilityKeyPrefix: String
    private var cache: [String: Any]?

    private static let logger = Logger(
        subsystem: "com.mikefullerton.agenticdeveloperhubsdk",
        category: "PropertyListWindowStateStorage"
    )

    public init(
        fileURL: URL,
        keyPrefix: String = "WindowState_",
        visibilityKeyPrefix: String = "WindowVisible_"
    ) {
        self.fileURL = fileURL
        self.keyPrefix = keyPrefix
        self.visibilityKeyPrefix = visibilityKeyPrefix
    }

    public func loadState(for id: String) -> PersistedWindowState? {
        guard let data = values[stateKey(id)] as? Data else { return nil }
        return try? JSONDecoder().decode(PersistedWindowState.self, from: data)
    }

    public func saveState(_ state: PersistedWindowState, for id: String) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        write(data, forKey: stateKey(id))
    }

    public func removeState(for id: String) {
        write(nil, forKey: stateKey(id))
    }

    public func loadVisibility(for id: String) -> Bool? {
        values[visibilityKey(id)] as? Bool
    }

    public func saveVisibility(_ visible: Bool, for id: String) {
        write(visible, forKey: visibilityKey(id))
    }

    public func removeVisibility(for id: String) {
        write(nil, forKey: visibilityKey(id))
    }

    public func visibleWindowIDs() -> [String] {
        let prefix = WindowStateNamespace.qualify(visibilityKeyPrefix)
        return values.compactMap { key, value in
            guard key.hasPrefix(prefix), value as? Bool == true else { return nil }
            return String(key.dropFirst(prefix.count))
        }
    }

    // MARK: - Keys

    private func stateKey(_ id: String) -> String {
        WindowStateNamespace.qualify(keyPrefix + id)
    }

    private func visibilityKey(_ id: String) -> String {
        WindowStateNamespace.qualify(visibilityKeyPrefix + id)
    }

    // MARK: - File

    private var values: [String: Any] {
        if let cache { return cache }
        let loaded = Self.read(fileURL)
        cache = loaded
        return loaded
    }

    private func write(_ value: Any?, forKey key: String) {
        var next = values
        next[key] = value
        cache = next
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            let data = try PropertyListSerialization.data(fromPropertyList: next, format: .binary, options: 0)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            Self.logger.error("Could not write window state to \(self.fileURL.path, privacy: .public): \(error)")
        }
    }

    /// The file's dictionary, or empty when there is no file yet or it does
    /// not hold one (a damaged file starts the layout over, as a new home does).
    private static func read(_ url: URL) -> [String: Any] {
        guard let data = try? Data(contentsOf: url),
              let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dictionary = object as? [String: Any] else { return [:] }
        return dictionary
    }
}
