import AppKit

/// AppleScript command: `open document "<path>"` — opens a file in a
/// Document window, as a tab or in a window of its own as Settings > General >
/// Tab Behavior says, or brings forward the window already showing it,
/// without making the app active.
@objc(OpenDocumentCommand)
public final class OpenDocumentCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        guard let path = directParameter as? String,
              !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            scriptErrorNumber = errOSACantAssign
            scriptErrorString = "A file path is required."
            return nil
        }
        guard let feature = requireFeature(
            DocumentWindowsFeature.self, unavailable: "Document windows are not available.") else {
            return nil
        }
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        // Quiet, like every script command: a script never takes the foreground.
        guard feature.open(file: url, activates: false) != nil else {
            scriptErrorNumber = errOSACantAssign
            scriptErrorString = "Not a file: \(path)"
            return nil
        }
        return nil
    }
}
