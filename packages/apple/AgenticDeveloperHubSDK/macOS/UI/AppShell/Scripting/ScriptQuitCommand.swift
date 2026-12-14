import AppKit

/// AppleScript's `quit`, the Standard Suite's `aevtquit`.
///
/// Every app's dictionary names this class for `quit` and gives the
/// `application` class no `responds-to quit`, so Cocoa Scripting runs this
/// command's own implementation rather than a method on `NSApplication`. It
/// asks to quit the way the Quit menu item does, `NSApp.terminate(nil)`, so
/// the delegate's `applicationShouldTerminate` and its flush run as for any
/// other quit.
///
/// It also quits while an app-modal session is running. AppKit answers a quit
/// that arrives during `runModal` with "User canceled" (-128) and keeps
/// running, so an app showing a modal alert (the Kitchen's permission
/// walkthrough at a first launch) could not be quit by a script at all. Here
/// the modal session is stopped with `.abort` first, and the terminate is
/// sent from the default run-loop mode, which only runs once every modal
/// session has ended.
@objc(ScriptQuitCommand)
public final class ScriptQuitCommand: NSQuitCommand {
    public override func performDefaultImplementation() -> Any? {
        performScriptCommandOnMainActor(self) { _ in
            ScriptQuit.quit()
            return nil
        }
    }
}

/// The quit itself, apart from the Apple Event, so it is testable without one.
@MainActor
public enum ScriptQuit {

    /// What a quit has to do first, given whether a modal session is running.
    public enum Step: Equatable {
        /// No modal session: terminate now.
        case terminate
        /// A modal session is running: stop it, then terminate once it has ended.
        case stopModalThenTerminate
    }

    /// `stopsSoFar` counts the stops this quit already made; at
    /// `modalStopLimit` it terminates whatever modal is left.
    public static func step(modalSessionRunning: Bool, stopsSoFar: Int = 0) -> Step {
        modalSessionRunning && stopsSoFar < modalStopLimit ? .stopModalThenTerminate : .terminate
    }

    /// How many times a quit stops a modal session before it terminates
    /// whatever is left: `stopModal` ends only a `runModal` loop, so a modal
    /// that survives it (a `beginModalSession` session) must not make the
    /// quit re-queue itself for ever.
    public static let modalStopLimit = 3

    /// Quits `app`, ending its modal session first when one is running.
    public static func quit(_ app: NSApplication = NSApp, stopsSoFar: Int = 0) {
        switch step(modalSessionRunning: app.modalWindow != nil, stopsSoFar: stopsSoFar) {
        case .terminate:
            app.terminate(nil)
        case .stopModalThenTerminate:
            app.stopModal(withCode: .abort)
            RunLoop.main.perform(inModes: [.default]) {
                MainActor.assumeIsolated { quit(app, stopsSoFar: stopsSoFar + 1) }
            }
        }
    }
}
