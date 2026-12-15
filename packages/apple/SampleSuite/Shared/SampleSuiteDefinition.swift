import AgenticDeveloperHubSDKMacOS
import AppKit

/// The sample suite, described once: the host SampleSuite, its two helpers
/// SampleHelper and SampleHelperTwo, and its daemon SampleDaemon (in the
/// host's `Contents/Library/LoginItems/`), declared to the apps only when
/// `SAMPLE_SUITE_DAEMON=1`, so the one build proves a suite with a daemon
/// and one without. The daemon process always declares itself.
///
/// Built with `SAMPLE_SUITE_SANDBOXED` it is the sandboxed build of the same
/// suite: SampleSuiteSandboxed with SampleSandboxedHelper and
/// SampleSandboxedDaemon, sharing the App Group. The targets' bundle ids in
/// `project.yml` follow this definition's scheme.
enum SampleSuite {

    static let hostName = "SampleSuite"
    static let helperName = "SampleHelper"
    static let secondHelperName = "SampleHelperTwo"
    static let daemonName = "SampleDaemon"

    static let sandboxedHostName = "SampleSuiteSandboxed"
    static let sandboxedHelperName = "SampleSandboxedHelper"
    static let sandboxedDaemonName = "SampleSandboxedDaemon"

    static let suiteID = "com.agenticdevelopmentstudio.samplesuite"
    static let sandboxedSuiteID = "com.agenticdevelopmentstudio.samplesuitesandboxed"
    static let appGroupID = "K2NA732JAX.com.agenticdevelopmentstudio.samplesuite"

    /// Declares the daemon when set to `1`. The host hands its environment
    /// to the helpers it launches, so the whole suite agrees.
    static let daemonVariable = "SAMPLE_SUITE_DAEMON"

    /// Whether this build is the sandboxed one.
    static var isSandboxedBuild: Bool {
        #if SAMPLE_SUITE_SANDBOXED
        true
        #else
        false
        #endif
    }

    /// This build's host's helper (`Helper/main.swift`).
    static var buildHelperName: String { isSandboxedBuild ? sandboxedHelperName : helperName }

    static var definition: ApplicationSuiteDefinition {
        definition(environment: ProcessInfo.processInfo.environment)
    }

    static func definition(environment: [String: String]) -> ApplicationSuiteDefinition {
        definition(sandboxed: isSandboxedBuild, environment: environment)
    }

    /// The unsandboxed or the sandboxed suite, with its daemon declared when
    /// `environment` sets `SAMPLE_SUITE_DAEMON=1`.
    static func definition(sandboxed: Bool, environment: [String: String]) -> ApplicationSuiteDefinition {
        let declaresDaemon = environment[daemonVariable] == "1"
        if sandboxed {
            return .scheme(
                id: sandboxedSuiteID,
                hostName: sandboxedHostName,
                helperNames: [sandboxedHelperName],
                daemonName: declaresDaemon ? sandboxedDaemonName : nil,
                appGroupID: appGroupID,
                isSandboxed: true)
        }
        return .scheme(
            id: suiteID,
            hostName: hostName,
            helperNames: [helperName, secondHelperName],
            daemonName: declaresDaemon ? daemonName : nil,
            appGroupID: appGroupID,
            isSandboxed: false)
    }

    /// Turns the host's global menu off when set to `0`, so the one sample
    /// host proves both a host with the global menu and one without.
    static let globalMenuVariable = "SAMPLE_SUITE_GLOBAL_MENU"

    /// The host's global menu: two menu bar icons, a colour one and a
    /// single-colour template. Nil when `SAMPLE_SUITE_GLOBAL_MENU=0`.
    @MainActor
    static func globalMenu(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> ApplicationSuiteGlobalMenu? {
        guard environment[globalMenuVariable] != "0" else { return nil }
        return ApplicationSuiteGlobalMenu(icons: [
            ApplicationSuiteMenuBarIcon(id: "colour", name: "Colour", image: colourIcon, isTemplate: false),
            ApplicationSuiteMenuBarIcon(
                id: "single-colour", name: "Single colour", image: singleColourIcon, isTemplate: true)
        ])
    }

    @MainActor
    private static var colourIcon: NSImage {
        let symbol = NSImage(systemSymbolName: "square.grid.2x2.fill", accessibilityDescription: "Sample Suite")
            ?? NSImage()
        let colours = NSImage.SymbolConfiguration(paletteColors: [.systemOrange])
        return symbol.withSymbolConfiguration(colours) ?? symbol
    }

    @MainActor
    private static var singleColourIcon: NSImage {
        NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: "Sample Suite") ?? NSImage()
    }
}
