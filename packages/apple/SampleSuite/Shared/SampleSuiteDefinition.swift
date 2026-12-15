import AgenticDeveloperHubSDKMacOS
import AppKit

/// The sample suite, described once: the host SampleSuite and its two
/// helpers SampleHelper and SampleHelperTwo, not sandboxed, and no daemon
/// unless `SAMPLE_SUITE_DAEMON=1` declares one (SampleDaemon, for the
/// settings layout's Daemon panel; nothing runs it). The targets' bundle ids
/// in `project.yml` follow this definition's scheme.
enum SampleSuite {

    static let hostName = "SampleSuite"
    static let helperName = "SampleHelper"
    static let secondHelperName = "SampleHelperTwo"
    static let daemonName = "SampleDaemon"

    /// Declares the daemon when set to `1`. The host hands its environment
    /// to the helpers it launches, so the whole suite agrees.
    static let daemonVariable = "SAMPLE_SUITE_DAEMON"

    static var definition: ApplicationSuiteDefinition {
        definition(environment: ProcessInfo.processInfo.environment)
    }

    static func definition(environment: [String: String]) -> ApplicationSuiteDefinition {
        .scheme(
            id: "com.agenticdevelopmentstudio.samplesuite",
            hostName: hostName,
            helperNames: [helperName, secondHelperName],
            daemonName: environment[daemonVariable] == "1" ? daemonName : nil,
            appGroupID: "K2NA732JAX.com.agenticdevelopmentstudio.samplesuite",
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
