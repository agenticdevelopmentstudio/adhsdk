import AppKit
import KeyboardShortcuts

/// The key commands the toolkit registers in every app of a suite: one
/// shared section (`KeyCommandSection.isShared`), so its bindings are one
/// value for the whole suite and Keyboard Shortcuts lists it under the
/// Shared card. Commands an app registers itself are its own.
@MainActor
public enum ApplicationSuiteKeyCommands {

    /// The shared section's title.
    public static let sectionTitle = "Settings"

    /// Settings…: shows the app's settings window. Its chord is the Settings…
    /// menu item's (`KeyCommandMenuBridge`), ⌘, until the user rebinds it.
    public static let showSettingsID = "application_suite.show_settings"

    /// The section, each command performed by `showSettings`.
    public static func section(showSettings: @escaping @MainActor () -> Void) -> KeyCommandSection {
        KeyCommandSection(
            title: sectionTitle,
            scope: .app,
            isShared: true,
            commands: [
                KeyCommandDescriptor(
                    id: showSettingsID,
                    title: "Settings…",
                    defaultShortcut: KeyboardShortcuts.Shortcut(.comma, modifiers: .command),
                    run: { MainActor.assumeIsolated { showSettings() } })
            ])
    }
}
