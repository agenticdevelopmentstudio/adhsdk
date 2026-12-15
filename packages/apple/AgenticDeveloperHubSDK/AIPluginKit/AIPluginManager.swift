import AgenticDeveloperHubSDKCore
import Foundation
import os
import OSLog

/// Discovers, loads, and manages LLM plugin bundles.
///
/// Plugins are macOS `.aiplugin` bundles whose `NSPrincipalClass` conforms to
/// `AIPluginKit.AIPlugin`. The manager reads each bundle's `descriptor.json` at
/// discovery time (cheap, no binary load) and only `dlopen`s the binary on
/// demand. Discovery never loads code, so the settings UI can list and configure
/// a plugin from its descriptor alone.
@MainActor
public final class AIPluginManager {

    // MARK: - Properties

    /// Descriptors for every discovered plugin. Binaries are not yet loaded.
    public var descriptors: [AIPluginDescriptor] { records.map(\.descriptor) }

    /// A provider template paired with the plugin that serves it. The picker's
    /// data source: every template every discovered plugin advertises.
    public struct AvailableProviderTemplate: Sendable, Equatable {
        public let pluginIdentifier: String
        public let template: AIPluginDescriptor.ProviderTemplate
    }

    /// Every advertised template across all discovered plugins, in descriptor
    /// order then template order.
    public var availableTemplates: [AvailableProviderTemplate] {
        records.flatMap { record in
            record.descriptor.resolvedTemplates.map {
                AvailableProviderTemplate(pluginIdentifier: record.descriptor.identifier, template: $0)
            }
        }
    }

    /// The template with `templateId` advertised by `pluginIdentifier`, if any.
    public func template(pluginIdentifier: String, templateId: String) -> AIPluginDescriptor.ProviderTemplate? {
        descriptor(for: pluginIdentifier)?.resolvedTemplates.first { $0.id == templateId }
    }

    /// The fields to render/seed for a configuration: the plugin descriptor's
    /// per-template fields, else the template's own, else none. One source of truth
    /// for the editor, the list view model, and first-run seeding.
    public func fields(
        pluginIdentifier: String, template: AIPluginDescriptor.ProviderTemplate
    ) -> [AIPluginDescriptor.Field] {
        descriptor(for: pluginIdentifier)?.fields(for: template) ?? (template.fields ?? [])
    }

    /// Internal storage pairing each descriptor with the bundle it came from.
    private var records: [Record] = []

    /// The plugins discovery refused because their AIPluginKit ABI stamp is
    /// missing or differs from `AIPluginABI.version`, one per identifier, in
    /// the order first refused. `loadAllPlugins()` reports them as failures.
    public private(set) var discoveryFailures: [PluginLoadFailure] = []

    /// Loaded plugin instances, keyed by identifier.
    private var loadedPlugins: [String: any AIPlugin] = [:]

    /// Loaded bundles, keyed by identifier (kept alive so the binary stays mapped).
    private var loadedBundles: [String: Bundle] = [:]

    /// Directories to scan for `.aiplugin` bundles, in order. Internal so a
    /// test can read where the manager looks.
    let searchPaths: [URL]

    /// App name used for the user plugins directory under Application Support.
    private let appName: String

    // MARK: - Errors

    public enum AIPluginError: Error, LocalizedError {
        case notFound(String)
        case loadFailed(String)
        case noPrincipalClass(String)
        case principalClassNotPlugin(String)
        /// The bundle's AIPluginKit ABI stamp does not match this host's; the
        /// message says which it has and what to do.
        case incompatibleABI(String, message: String)

        public var errorDescription: String? {
            switch self {
            case .notFound(let id):
                return "Plugin not found: \(id)"
            case .loadFailed(let id):
                return "Failed to load plugin bundle: \(id)"
            case .noPrincipalClass(let id):
                return "Plugin '\(id)' has no NSPrincipalClass"
            case .principalClassNotPlugin(let id):
                return "Plugin '\(id)' principal class does not conform to AIPlugin"
            case .incompatibleABI(_, let message):
                return message
            }
        }
    }

    // MARK: - Initialization

    /// Creates a plugin manager.
    ///
    /// Default search paths:
    /// - `Contents/PlugIns/` inside the app bundle
    /// - `~/.agenticplugins/`
    /// - `~/Library/Application Support/<appName>/Plugins/`, or for an app of
    ///   an application suite `~/Library/Group Containers/<group>/<appName>/Plugins/`,
    ///   beside the app's database; `~` is `APP_TEST_HOME` when it is set
    ///   (`InstalledContentLocation.applicationSupport`)
    ///
    /// `suiteAppGroup` and `environment` default to the running bundle's and
    /// process's; a test passes its own.
    public init(
        appName: String, additionalSearchPaths: [URL] = [],
        suiteAppGroup: String? = ApplicationSuiteDataRule.mainBundleAppGroup,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.appName = appName

        var paths: [URL] = []

        if let builtInPath = Bundle.main.builtInPlugInsURL {
            paths.append(builtInPath)
        }

        // The two locations, and the order, are the host's: `InstalledContentLocation`
        // derives where user-installed content lives, and this init says that for
        // plugins the bundle's own copy wins, then the hand-filled dotfolder, then
        // what an installer wrote.
        paths.append(InstalledContentLocation.homeDotDirectory(named: "agenticplugins"))

        if let userPlugins = InstalledContentLocation.applicationSupport(
            appName: appName, subdirectory: "Plugins",
            suiteAppGroup: suiteAppGroup, environment: environment) {
            paths.append(userPlugins)
        }

        paths.append(contentsOf: additionalSearchPaths)
        self.searchPaths = paths
    }

    /// Creates a plugin manager with explicit search paths only (no defaults).
    /// Useful for testing.
    public init(searchPaths: [URL], appName: String = "AgenticPlugins") {
        self.appName = appName
        self.searchPaths = searchPaths
    }

    // MARK: - Discovery

    /// Scans all search paths for `.aiplugin` bundles and reads their
    /// `descriptor.json`. Does not load any plugin binaries. Bundles without a
    /// descriptor, or whose `schemaVersion` the host does not understand, are
    /// skipped (this is how old v1 plugins are ignored). A bundle built against
    /// a different AIPluginKit is refused and kept in `discoveryFailures`, which
    /// each pass rebuilds and which never names a plugin a loadable copy of has
    /// been discovered.
    public func discoverPlugins() {
        let scan = Self.scanPlugins(in: searchPaths)
        for found in scan.plugins
        where !records.contains(where: { $0.descriptor.identifier == found.descriptor.identifier }) {
            records.append(Record(descriptor: found.descriptor, bundleURL: found.bundleURL))
            let descriptor = found.descriptor
            // swiftlint:disable:next line_length
            logger.info("Discovered plugin: \(descriptor.displayName, privacy: .public) (\(descriptor.identifier, privacy: .public))")
        }
        discoveryFailures = scan.refused.filter { refusal in
            !records.contains(where: { $0.descriptor.identifier == refusal.identifier })
        }
    }

    /// A `.aiplugin` bundle on disk and its decoded descriptor.
    public struct DiscoveredPlugin: Sendable, Equatable {
        public let descriptor: AIPluginDescriptor
        public let bundleURL: URL
    }

    /// Every `.aiplugin` bundle under `searchPaths` with a readable descriptor
    /// whose schema the host understands, in search-path order; a later bundle
    /// with an identifier already found is skipped. Reads `descriptor.json`
    /// only, never loads a binary, and touches no manager state, so a daemon or
    /// any other non-main-actor caller can use it.
    public nonisolated static func scanDescriptors(in searchPaths: [URL]) -> [DiscoveredPlugin] {
        scanPlugins(in: searchPaths).plugins
    }

    /// What a scan of `searchPaths` found: the plugins the host can load (as
    /// `scanDescriptors` returns them) and the bundles it refused because
    /// their AIPluginKit ABI stamp is missing or differs (see `AIPluginABI`),
    /// each logged at error level. A refused copy of an identifier that also has
    /// a loadable copy is not listed: the loadable one is what the host uses.
    /// Reads Info.plist and `descriptor.json` only, never loads a binary, and
    /// touches no manager state.
    public nonisolated static func scanPlugins(
        in searchPaths: [URL]
    ) -> (plugins: [DiscoveredPlugin], refused: [PluginLoadFailure]) {
        let fileManager = FileManager.default
        var found: [DiscoveredPlugin] = []
        var refused: [PluginLoadFailure] = []
        for searchPath in searchPaths {
            guard fileManager.fileExists(atPath: searchPath.path) else { continue }

            guard let contents = try? fileManager.contentsOfDirectory(
                at: searchPath,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }

            for url in contents where url.pathExtension == "aiplugin" {
                if let bundle = Bundle(url: url), let refusal = abiRefusal(of: bundle, at: url) {
                    // swiftlint:disable:next line_length
                    logger.error("Refusing plugin \(url.lastPathComponent, privacy: .public): \(refusal.message, privacy: .public)")
                    if !refused.contains(where: { $0.identifier == refusal.identifier }) {
                        refused.append(refusal)
                    }
                    continue
                }
                guard let bundle = Bundle(url: url),
                      let descriptor = readDescriptor(from: bundle) else {
                    // swiftlint:disable:next line_length
                    logger.warning("Skipping plugin without a readable descriptor: \(url.lastPathComponent, privacy: .public)")
                    continue
                }

                guard (2...AIPluginDescriptor.currentSchemaVersion).contains(descriptor.schemaVersion) else {
                    // swiftlint:disable:next line_length
                    logger.warning("Skipping incompatible plugin '\(descriptor.displayName, privacy: .public)': schema \(descriptor.schemaVersion) not in 2...\(AIPluginDescriptor.currentSchemaVersion)")
                    continue
                }

                guard !found.contains(where: { $0.descriptor.identifier == descriptor.identifier }) else { continue }
                found.append(DiscoveredPlugin(descriptor: descriptor, bundleURL: url))
            }
        }
        refused.removeAll { refusal in found.contains(where: { $0.descriptor.identifier == refusal.identifier }) }
        return (found, refused)
    }

    /// The failure that refuses `bundle` for its ABI stamp, or nil when the
    /// stamp matches. Named from the descriptor when it reads, else the file.
    private nonisolated static func abiRefusal(of bundle: Bundle, at url: URL) -> PluginLoadFailure? {
        let descriptor = readDescriptor(from: bundle)
        let name = descriptor?.displayName ?? url.lastPathComponent
        guard let message = AIPluginABI.incompatibility(of: bundle, name: name) else { return nil }
        let identifier = descriptor?.identifier ?? bundle.bundleIdentifier ?? url.lastPathComponent
        return PluginLoadFailure(identifier: identifier, displayName: name, message: message)
    }

    /// Reads and decodes `descriptor.json` from a bundle's resources.
    private nonisolated static func readDescriptor(from bundle: Bundle) -> AIPluginDescriptor? {
        guard let url = bundle.url(forResource: "descriptor", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? JSONDecoder().decode(AIPluginDescriptor.self, from: data)
    }

    // MARK: - Loading

    /// Loads every discovered plugin. Resilient: a failure loading one plugin is
    /// logged and recorded in `failures` without aborting the others. The
    /// plugins discovery refused (`discoveryFailures`) are reported there too.
    public func loadAllPlugins() -> PluginLoadResult {
        var loaded: [any AIPlugin] = []
        var failures: [PluginLoadFailure] = discoveryFailures
        for descriptor in descriptors {
            do {
                loaded.append(try loadPlugin(identifier: descriptor.identifier))
            } catch {
                let message = error.localizedDescription
                // swiftlint:disable:next line_length
                logger.error("Failed to load plugin '\(descriptor.displayName, privacy: .public)' (\(descriptor.identifier, privacy: .public)): \(message, privacy: .public)")
                failures.append(
                    PluginLoadFailure(
                        identifier: descriptor.identifier,
                        displayName: descriptor.displayName,
                        message: message
                    )
                )
            }
        }
        return PluginLoadResult(loaded: loaded, failures: failures)
    }

    /// Loads a plugin's binary and instantiates it. Returns a cached instance if
    /// already loaded.
    public func loadPlugin(identifier: String) throws -> any AIPlugin {
        if let existing = loadedPlugins[identifier] {
            return existing
        }

        guard let record = records.first(where: { $0.descriptor.identifier == identifier }) else {
            throw AIPluginError.notFound(identifier)
        }

        guard let bundle = Bundle(url: record.bundleURL) else {
            throw AIPluginError.loadFailed(identifier)
        }

        // Checked again here, before any code is mapped: the bundle on disk
        // may have been replaced since discovery.
        if !bundle.isLoaded,
           let message = AIPluginABI.incompatibility(of: bundle, name: record.descriptor.displayName) {
            throw AIPluginError.incompatibleABI(identifier, message: message)
        }

        if !bundle.isLoaded {
            guard bundle.load() else {
                throw AIPluginError.loadFailed(identifier)
            }
        }

        guard let principalClass = bundle.principalClass else {
            throw AIPluginError.noPrincipalClass(identifier)
        }

        guard let pluginClass = principalClass as? any AIPlugin.Type else {
            throw AIPluginError.principalClassNotPlugin(identifier)
        }

        let instance = pluginClass.init()

        loadedPlugins[identifier] = instance
        loadedBundles[identifier] = bundle
        logger.info("Loaded plugin: \(record.descriptor.displayName, privacy: .public)")

        return instance
    }

    /// Unloads a plugin instance (releases the reference).
    /// The bundle remains loaded in memory (macOS does not support unloading bundles).
    public func unloadPlugin(identifier: String) {
        loadedPlugins.removeValue(forKey: identifier)
        logger.info("Unloaded plugin: \(identifier, privacy: .public)")
    }

    // MARK: - Query

    /// Returns the descriptor for a plugin without loading it.
    public func descriptor(for identifier: String) -> AIPluginDescriptor? {
        records.first { $0.descriptor.identifier == identifier }?.descriptor
    }

    /// Returns a loaded plugin instance, or nil if not loaded.
    public func plugin(for identifier: String) -> (any AIPlugin)? {
        loadedPlugins[identifier]
    }

    #if DEBUG
    /// Test-only: inject a descriptor without an on-disk bundle so store/resolver
    /// tests need no `.aiplugin` fixtures. `loadPlugin` still fails for it (no
    /// binary), which resolver/store tests don't exercise.
    public func registerForTesting(_ descriptor: AIPluginDescriptor) {
        records.append(Record(descriptor: descriptor, bundleURL: URL(fileURLWithPath: "/dev/null")))
    }
    #endif

    // MARK: - Internal record

    /// Pairs a discovered descriptor with the bundle URL the manager needs for
    /// lazy loading.
    private struct Record {
        let descriptor: AIPluginDescriptor
        let bundleURL: URL
    }
}

// MARK: - Load result

/// One plugin's load failure: identity + a human-readable reason.
public struct PluginLoadFailure: Sendable, Equatable {
    public let identifier: String
    public let displayName: String
    public let message: String

    public init(identifier: String, displayName: String, message: String) {
        self.identifier = identifier
        self.displayName = displayName
        self.message = message
    }
}

/// Outcome of loading every discovered plugin: what loaded, and what didn't.
public struct PluginLoadResult {
    public let loaded: [any AIPlugin]
    public let failures: [PluginLoadFailure]
}

extension AIPluginManager: Loggable {
    public static nonisolated let logger = makeLogger()
}
