import AgenticDeveloperHubSDKCore
import Foundation

/// Where a suite's helpers sit in the host's bundle, and which of them are
/// there: `<host bundle>/Contents/Helpers/<Name>.app`, for each helper the
/// suite definition names.
public struct ApplicationSuiteHelperCatalog: Sendable {

    /// The suite.
    public let definition: ApplicationSuiteDefinition

    /// The host's bundle, whose `Contents/Helpers/` holds the helpers.
    public let hostBundleURL: URL

    public init(definition: ApplicationSuiteDefinition, hostBundleURL: URL = RunningAppBundle.current.bundleURL) {
        self.definition = definition
        self.hostBundleURL = hostBundleURL
    }

    /// `<host bundle>/Contents/Helpers/`.
    public var helpersFolderURL: URL {
        hostBundleURL.appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Helpers", isDirectory: true)
    }

    /// The URL the helper named `name` has inside the host, whether or not
    /// its bundle is there.
    public func url(forHelperNamed name: String) -> URL {
        helpersFolderURL.appendingPathComponent("\(name).app", isDirectory: true)
    }

    /// The definition's helpers whose bundle is in the host, in the
    /// definition's order. A named helper the bundle lacks is left out; an
    /// `.app` in the folder that the definition does not name is never
    /// looked at.
    public func installedHelpers(fileManager: FileManager = .default) -> [ApplicationSuiteInstalledHelper] {
        definition.helpers.compactMap { installedHelper(for: $0, fileManager: fileManager) }
    }

    /// The installed helper named `name`, or nil when the definition does
    /// not name it or the bundle lacks it.
    public func installedHelper(
        named name: String, fileManager: FileManager = .default
    ) -> ApplicationSuiteInstalledHelper? {
        guard let member = definition.helpers.first(where: { $0.name == name }) else { return nil }
        return installedHelper(for: member, fileManager: fileManager)
    }

    private func installedHelper(
        for member: ApplicationSuiteMember, fileManager: FileManager
    ) -> ApplicationSuiteInstalledHelper? {
        let url = url(forHelperNamed: member.name)
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return nil
        }
        return ApplicationSuiteInstalledHelper(
            member: member, url: url,
            displayName: ApplicationSuiteInstalledHelper.displayName(ofBundleAt: url, fallback: member.name))
    }
}
