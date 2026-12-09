import AppKit

/// AppleScript command: `open file browser "<path>"` — opens a File Browser
/// window on a directory, or brings forward the one already open on it,
/// without making the app active.
@objc(OpenFileBrowserCommand)
public final class OpenFileBrowserCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        guard let path = directParameter as? String,
              !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            scriptErrorNumber = errOSACantAssign
            scriptErrorString = "A directory path is required."
            return nil
        }
        guard let feature = requireFeature(
            FileBrowserWindowsFeature.self, unavailable: "File Browser windows are not available.") else {
            return nil
        }
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        // Quiet, like every script command: a script never takes the foreground.
        guard feature.open(directory: url, activates: false) != nil else {
            scriptErrorNumber = errOSACantAssign
            scriptErrorString = "Not a directory: \(path)"
            return nil
        }
        return nil
    }
}

/// `expand folder "<path>" [in <file browser window>]` and `collapse folder`:
/// open or close one folder's row in a File Browser window's tree (the front
/// one when none is named), opening its ancestors first when expanding.
/// Answers whether the folder's row is now the way the command asked. A row
/// whose parent is still loading its children is retried for up to three
/// seconds.
public class SetFolderExpandedCommand: MainActorScriptCommandBase {

    var expands: Bool { true }

    public override func performMain() -> Any? {
        guard let feature = requireFeature(
            FileBrowserWindowsFeature.self, unavailable: "File Browser windows are not available.") else {
            return false
        }
        guard let path = (directParameter as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !path.isEmpty else {
            report(errOSACantAssign, "A folder path is required.")
            return false
        }
        guard let browser = scriptedBrowser(feature) else { return false }
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).canonicalFileURL
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue,
              browser.directories.root(containing: url) != nil else {
            report(errOSACantAssign, "“\(path)” is not a folder in the window's tree.")
            return false
        }
        let expands = self.expands
        if browser.setExpanded(url, expands) { return true }
        suspendExecution()
        Task { @MainActor in
            var done = false
            for _ in 0..<30 where !done {
                try? await Task.sleep(for: .milliseconds(100))
                done = browser.setExpanded(url, expands)
            }
            if !done {
                self.report(errOSACantAssign,
                            "“\(path)” has no row in the window's tree to \(expands ? "expand" : "collapse").")
            }
            self.resumeExecution(withResult: done)
        }
        return nil
    }

    private func report(_ number: Int, _ message: String) {
        scriptErrorNumber = number
        scriptErrorString = message
    }

    /// The browser of the window the `in` argument names: a file browser
    /// window, or its id. The front File Browser window when none.
    @MainActor
    private func scriptedBrowser(_ feature: FileBrowserWindowsFeature) -> FileBrowserViewController? {
        var reference = ScriptDescriptorValue.decode(evaluatedArguments?["Window"])
        if let specifier = reference as? NSScriptObjectSpecifier {
            reference = specifier.objectsByEvaluatingSpecifier
                ?? (specifier as? NSUniqueIDSpecifier)?.uniqueID
        }
        let window: ScriptableFileBrowserWindow?
        switch reference {
        case nil, is NSNull: window = feature.frontScriptableWindow
        case let found as ScriptableFileBrowserWindow: window = found
        case let id as String: window = feature.scriptableWindow(uniqueID: id)
        default: window = nil
        }
        guard let window else {
            report(Int(errAENoSuchObject),
                   reference == nil ? "No File Browser window is open." : "No such file browser window.")
            return nil
        }
        guard let browser = window.browser else {
            report(Int(errAENoSuchObject), "That window's file browser has not been built yet.")
            return nil
        }
        return browser
    }
}

/// `expand folder`: `SetFolderExpandedCommand`, expanding.
@objc(ExpandFolderCommand)
public final class ExpandFolderCommand: SetFolderExpandedCommand {}

/// `collapse folder`: `SetFolderExpandedCommand`, collapsing.
@objc(CollapseFolderCommand)
public final class CollapseFolderCommand: SetFolderExpandedCommand {
    override var expands: Bool { false }
}
