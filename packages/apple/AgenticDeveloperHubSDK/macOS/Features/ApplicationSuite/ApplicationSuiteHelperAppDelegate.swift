import AppKit

/// The one starting type of a suite's helper app: the suite's parts
/// (`ApplicationSuiteAppDelegate`), a Dock app with the standard main menu
/// and no status item, and a General panel with no Dock or menu bar
/// switches.
///
/// ```swift
/// ApplicationSuiteHelperAppDelegate(definition: MySuite.definition, helperName: "ADNotes").run()
/// ```
///
/// Launched directly, with the host not running, it starts and works the
/// same: everything it opens comes from the definition and its own bundle,
/// and it never starts the host.
@MainActor
open class ApplicationSuiteHelperAppDelegate: ApplicationSuiteAppDelegate {

    /// - Parameters:
    ///   - definition: the suite.
    ///   - helperName: one of the definition's helpers.
    ///   - environment: read for `APP_TEST_HOME`.
    public init(
        definition: ApplicationSuiteDefinition,
        helperName: String,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        super.init(definition: definition, appName: helperName, environment: environment)
    }

    /// Only the definition's helpers.
    open override var acceptsAppName: Bool {
        definition.helpers.contains { $0.name == appName }
    }
}
