import Foundation
import Combine
import OSLog
import AIPluginKit
import AgenticDeveloperHubSDKCore

/// An `AIProviderConfigBacking` kept whole in one JSON file: the list, the
/// selection, every configuration's field values (secrets included), its model
/// and the first-run seeding flag.
///
/// It is the backing of a scratch run (`APP_TEST_HOME`), so that the AI
/// providers a test makes, edits and deletes are the scratch home's and never
/// the user's: the default backing writes the app's real defaults domain and
/// Keychain, which no test home moves. A secret sits in the file as plain
/// text, which is why nothing but a scratch home uses this backing; the file
/// is created readable by its owner only.
///
/// Everything is read once, at init, answered from memory and written through
/// on every change. A file that does not decode is moved aside
/// (`<name>.unreadable-<stamp>`) and the backing starts empty, so a later write
/// never silently overwrites what could not be read.
@MainActor
public final class FileAIProviderConfigBacking: AIProviderConfigBacking {

    /// The file's name in the folder a host gives (``init(directory:)``).
    public nonisolated static let fileName = "AIProviders.json"

    /// What the file holds.
    struct Contents: Codable, Equatable {
        var configurations: [AIProviderConfiguration] = []
        var selectedConfigurationId: String = ""
        /// Configuration uuid string -> field key -> value, non-secret fields.
        var fields: [String: [String: String]] = [:]
        /// Configuration uuid string -> field key -> value, secret fields.
        var secrets: [String: [String: String]] = [:]
        /// Configuration uuid string -> model id.
        var models: [String: String] = [:]
        /// Whether the first-run default configuration was seeded
        /// (`AIProviderDefaults`), kept here rather than in the app's defaults.
        var defaultConfigSeeded: Bool = false
    }

    public let fileURL: URL
    private var contents: Contents
    private let subject = PassthroughSubject<AIProviderConfigChange, Never>()
    private static let logger = Logger(
        subsystem: "AgenticDeveloperHubSDK", category: "FileAIProviderConfigBacking")

    /// The backing over `<directory>/AIProviders.json`.
    public convenience init(directory: URL) {
        self.init(fileURL: directory.appendingPathComponent(Self.fileName, isDirectory: false))
    }

    public init(fileURL: URL) {
        self.fileURL = fileURL
        self.contents = Self.load(fileURL)
    }

    // MARK: - AIProviderConfigBacking

    public var configurations: [AIProviderConfiguration] {
        get { contents.configurations }
        set {
            guard newValue != contents.configurations else { return }
            contents.configurations = newValue
            save(.configurations)
        }
    }

    public var selectedConfigurationId: String {
        get { contents.selectedConfigurationId }
        set {
            guard newValue != contents.selectedConfigurationId else { return }
            contents.selectedConfigurationId = newValue
            save(.selection)
        }
    }

    public func fieldValue(config id: UUID, field key: String, secure: Bool) -> String {
        (secure ? contents.secrets : contents.fields)[id.uuidString]?[key] ?? ""
    }

    public func setFieldValue(_ value: String, config id: UUID, field key: String, secure: Bool) {
        guard fieldValue(config: id, field: key, secure: secure) != value else { return }
        if secure {
            contents.secrets[id.uuidString, default: [:]][key] = value.isEmpty ? nil : value
        } else {
            contents.fields[id.uuidString, default: [:]][key] = value.isEmpty ? nil : value
        }
        save(.values(id))
    }

    public func model(config id: UUID) -> String {
        contents.models[id.uuidString] ?? ""
    }

    public func setModel(_ model: String, config id: UUID) {
        guard self.model(config: id) != model else { return }
        contents.models[id.uuidString] = model.isEmpty ? nil : model
        save(.values(id))
    }

    /// Removes everything stored for the configuration, whatever `fields`
    /// names: the file is the backing's own, so nothing else keys by its id.
    public func clear(config id: UUID, fields: [AIPluginDescriptor.Field]) {
        let key = id.uuidString
        guard contents.fields[key] != nil || contents.secrets[key] != nil || contents.models[key] != nil
        else { return }
        contents.fields[key] = nil
        contents.secrets[key] = nil
        contents.models[key] = nil
        save(.values(id))
    }

    public var changes: AnyPublisher<Void, Never> {
        subject.map { _ in () }.eraseToAnyPublisher()
    }

    public var detailedChanges: AnyPublisher<AIProviderConfigChange, Never> {
        subject.eraseToAnyPublisher()
    }

    // MARK: - Seeding

    /// Whether the first-run default configuration was seeded into this file.
    public var defaultConfigSeeded: Bool {
        get { contents.defaultConfigSeeded }
        set {
            guard newValue != contents.defaultConfigSeeded else { return }
            contents.defaultConfigSeeded = newValue
            save(nil)
        }
    }

    // MARK: - The file

    private func save(_ change: AIProviderConfigChange?) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(contents)
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: fileURL, options: [.atomic])
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        } catch {
            let path = fileURL.path
            let reason = error.localizedDescription
            Self.logger.error("could not write \(path, privacy: .public): \(reason, privacy: .public)")
        }
        if let change { subject.send(change) }
    }

    private static func load(_ url: URL) -> Contents {
        guard let data = try? Data(contentsOf: url) else { return Contents() }
        do {
            return try JSONDecoder().decode(Contents.self, from: data)
        } catch {
            let stamp = Int(Date().timeIntervalSince1970)
            let aside = url.appendingPathExtension("unreadable-\(stamp)")
            try? FileManager.default.moveItem(at: url, to: aside)
            let path = url.path
            let moved = aside.lastPathComponent
            let reason = error.localizedDescription
            let message = "\(path) did not decode, moved to \(moved): \(reason)"
            logger.error("\(message, privacy: .public)")
            return Contents()
        }
    }
}
