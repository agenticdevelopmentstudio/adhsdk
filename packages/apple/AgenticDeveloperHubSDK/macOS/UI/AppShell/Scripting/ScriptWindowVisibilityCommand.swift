import AppKit

/// The base of every `show <window>` and `hide <window>` command a feature's
/// fragment declares for one of its `ScriptWindow`s.
///
/// A subclass names the window and whether it shows or hides it, and nothing
/// else: the command finds the window among the registered `ScriptWindows`
/// and calls its `present` or `close`, which are the feature's own Show path
/// and dismissal, so a scripted show is the menu's show, quiet presentation
/// included, and never activates the app. The `<window> visible` property
/// (`ScriptWindow.visibleKey`, served by `ScriptingRouter`) goes through the
/// same two closures, so the commands and the property cannot disagree.
///
/// Each command still needs a class of its own because a dictionary's
/// `<cocoa class>` names exactly one class per command.
///
/// A window no feature registered (the host does not compose the feature)
/// answers with a script error naming it, never a quiet success that did
/// nothing.
open class ScriptWindowVisibilityCommand: MainActorScriptCommandBase {

    /// The `ScriptWindow` name the command acts on (`sessions`, `palette`).
    open class var scriptWindowName: String { "" }

    /// `true` for a `show` command, `false` for a `hide` command.
    open class var showsWindow: Bool { true }

    /// What the window is called in the error a host without it answers
    /// with: "<title> is not available."
    open class var windowTitle: String { scriptWindowName }

    public override func performMain() -> Any? {
        guard let window = ScriptWindows.named(Self.scriptWindowName) else {
            scriptErrorNumber = errOSACantAssign
            scriptErrorString = "\(Self.windowTitle) is not available."
            return nil
        }
        window.setVisible(Self.showsWindow)
        return nil
    }
}
