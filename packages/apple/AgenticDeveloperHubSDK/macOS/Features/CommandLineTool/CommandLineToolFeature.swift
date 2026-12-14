import AppKit
import AgenticDeveloperHubSDKCore

/// Install and Uninstall items in the app menu for a command-line tool the
/// app ships in its bundle — the way an editor offers to put its command on
/// the PATH. Only the one that applies is shown.
@MainActor
public final class CommandLineToolFeature: AppFeature {

    private let link: CommandLineToolLink

    public init(link: CommandLineToolLink, commandRegistry registry: CommandRegistry) {
        self.link = link
        super.init()

        let installID = "commandLineTool.\(link.name).install"
        let uninstallID = "commandLineTool.\(link.name).uninstall"
        registry.register(AppCommand(
            id: installID, title: "Install '\(link.name)' Command", category: "App",
            run: { [weak self] in self?.install() }
        ))
        registry.register(AppCommand(
            id: uninstallID, title: "Uninstall '\(link.name)' Command", category: "App",
            run: { [weak self] in self?.uninstall() }
        ))
        menuContributions = [
            MenuContribution(
                slot: .app, title: "Install '\(link.name)' Command…",
                commandID: installID, registry: registry, order: 100,
                isHidden: { link.state == .installed }
            ),
            MenuContribution(
                slot: .app, title: "Uninstall '\(link.name)' Command",
                commandID: uninstallID, registry: registry, order: 101,
                isHidden: { link.state != .installed }
            )
        ]
        scriptingKeys = [ScriptingKey.name, ScriptingKey.state]
    }

    // MARK: - Scripting

    /// The application properties `command line tool` and `command line tool
    /// state`; the commands `install command line tool` and `uninstall
    /// command line tool` do what the menu items do, answering with an error
    /// rather than an alert.
    public enum ScriptingKey {
        public static let name = "scriptingCommandLineTool"
        public static let state = "scriptingCommandLineToolState"
    }

    public override func value(forScriptingKey key: String) -> Any? {
        switch key {
        case ScriptingKey.name: return link.name
        case ScriptingKey.state: return Self.scriptState(link.state)
        default: return nil
        }
    }

    /// `installed`, `not installed`, `linked elsewhere` or `occupied`.
    static func scriptState(_ state: CommandLineToolLink.State) -> String {
        switch state {
        case .installed: return "installed"
        case .notInstalled: return "not installed"
        case .linkedElsewhere: return "linked elsewhere"
        case .occupied: return "occupied"
        }
    }

    /// Installs or uninstalls for a script; the error is the reason.
    func scriptInstall(_ installing: Bool) throws {
        do {
            if installing { try link.install() } else { try link.uninstall() }
        } catch {
            throw ScriptingError.failed(class: "application",
                                        operation: "\(installing ? "install" : "uninstall") '\(link.name)'",
                                        reason: error.localizedDescription)
        }
    }

    private func install() {
        let replaced: String? = if case .linkedElsewhere(let old) = link.state { old } else { nil }
        do {
            try link.install()
            var detail = "\(link.linkURL.path) now runs \(link.tool.path)."
            if let replaced { detail += "\n\nIt replaced a link to \(replaced)." }
            detail += "\n\n\(link.directory.path) has to be on your PATH for the command to be found."
            report("'\(link.name)' is installed", detail, style: .informational)
        } catch {
            report("Could not install '\(link.name)'", error.localizedDescription, style: .warning)
        }
    }

    private func uninstall() {
        do {
            try link.uninstall()
            report("'\(link.name)' is uninstalled", "\(link.linkURL.path) was removed.", style: .informational)
        } catch {
            report("Could not uninstall '\(link.name)'", error.localizedDescription, style: .warning)
        }
    }

    private func report(_ title: String, _ detail: String, style: NSAlert.Style) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.alertStyle = style
        alert.runModal()
    }
}

/// AppleScript: `install command line tool` — links the app's tool into
/// `~/.local/bin` (a test home's under `APP_TEST_HOME`), as the app menu's
/// Install item does, with no alert.
@objc(InstallCommandLineToolCommand)
public final class InstallCommandLineToolCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        CommandLineToolScripting.run(self, installing: true)
    }
}

/// AppleScript: `uninstall command line tool` — removes the link.
@objc(UninstallCommandLineToolCommand)
public final class UninstallCommandLineToolCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        CommandLineToolScripting.run(self, installing: false)
    }
}

@MainActor
enum CommandLineToolScripting {
    static func run(_ command: MainActorScriptCommandBase, installing: Bool) -> Any? {
        guard let feature = command.requireFeature(
            CommandLineToolFeature.self, unavailable: "This app has no command-line tool.") else { return nil }
        do {
            try feature.scriptInstall(installing)
        } catch let error as ScriptingError {
            error.report(to: command)
        } catch {
            // Any other error still reaches the script, so a failed install
            // never reads as a success.
            ScriptingError.failed(class: "command line tool", operation: installing ? "installed" : "uninstalled",
                                  reason: error.localizedDescription)
                .report(to: command)
        }
        return feature.value(forScriptingKey: CommandLineToolFeature.ScriptingKey.state)
    }
}
