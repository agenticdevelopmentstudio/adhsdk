import AppKit

/// The app-modal alert the host shows when a helper chosen from one of its
/// menus could not be launched: titled with the helper's name, explaining
/// why, with one OK button. Never a beep.
@MainActor
public final class ApplicationSuiteLaunchFailureAlert: ApplicationSuiteLaunchFailurePresenting {

    public init() {}

    /// `<helper> could not be opened`.
    public nonisolated static func title(helperName: String) -> String {
        "\(helperName) could not be opened"
    }

    /// The alert, built but not shown.
    public static func makeAlert(helperName: String, error: any Error) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title(helperName: helperName)
        alert.informativeText = error.localizedDescription
        let okButton = alert.addButton(withTitle: "OK")
        okButton.setAccessibilityIdentifier("alert.ok")
        return alert
    }

    public func presentLaunchFailure(helperName: String, error: any Error) {
        Self.makeAlert(helperName: helperName, error: error).runModal()
    }
}
