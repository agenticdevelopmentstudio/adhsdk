import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase
import AppKit
import AudioToolbox
import os

/// Records every alert sound a checked copy plays, so a check can fail on it.
///
/// A beep is AppKit saying "no" to something a script or an accessibility
/// action did: a key nobody handles, a refused close, a control that is not
/// there to press, a `RefusalFeedback.refuse()`. It reaches the speaker of
/// whoever sits at the machine and leaves nothing in the run, so a check that
/// beeps passes and goes on beeping. The audits found it only because the
/// owner heard them.
///
/// `NSBeep`, and so `NSSound.beep()`, plays the system sound
/// `kSystemSoundID_UserPreferredAlert` in the process. AudioToolbox's public
/// `AudioServicesAddSystemSoundCompletion` calls back each time that sound
/// finishes playing in this process, whoever asked for it, AppKit's own beeps
/// included. The witness registers that callback and logs one line per beep,
/// `beep: …` in the category `beep`, with what AppKit was handling then, for
/// `dev.py logs` and `scripting_ax_audit.py` to read by pid, and one
/// `refusal: …` line per `RefusalFeedback.refuse()` with its call site, the
/// sound or no sound. It is installed
/// only in a Debug build under `APP_TEST_HOME` (a copy a script or a check
/// drives), changes nothing about the sound, and is never in a release.
@MainActor
public enum BeepWitness {

    /// The log category the lines go to; the audit's `log show` filters on it.
    public static let category = "beep"

    /// The prefix of every line, so a reader can tell a beep from the rest.
    public static let prefix = "beep:"

    /// Logged once the callback is registered (not a beep: no `prefix`).
    public static let installedLine = "beep witness: installed"

    /// The prefix of the line, logged once beside `installedLine`, saying
    /// whether full keyboard access is on for this copy and why
    /// (`FullKeyboardAccess.summary`), so a check records the keyboard mode
    /// the app ran under rather than the one it asked for.
    public static let keyboardPrefix = "keyboard:"

    /// The prefix of a refusal's line: `RefusalFeedback.refuse()` was called,
    /// and where from. Logged whether or not a sound follows (an alert volume
    /// of zero plays none, and a host may replace `announce`), so a check
    /// fails on the refusal itself.
    public static let refusalPrefix = "refusal:"

    private static var installed = false
    private static var logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "AgenticDeveloperHubSDK", category: category)

    /// Installs the witness in a Debug build under `APP_TEST_HOME`; returns
    /// whether it is installed. Installing twice installs it once.
    @discardableResult
    public static func installIfNeeded(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        #if DEBUG
        guard let home = environment[AppStorageLocation.testHomeVariable], !home.isEmpty else {
            return false
        }
        return install()
        #else
        return false
        #endif
    }

    /// Registers the completion callback, whatever the build. Tests and the
    /// Debug path above call it.
    @discardableResult
    public static func install() -> Bool {
        if installed { return true }
        // The common modes, not the default one: a beep while a menu is
        // tracking or a control is being dragged runs the loop in another
        // mode, and a callback held back until that ends would miss it or
        // name the wrong moment.
        let status = AudioServicesAddSystemSoundCompletion(
            kSystemSoundID_UserPreferredAlert, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue,
            { _, _ in
                // The main run loop runs this, so the main actor is current.
                MainActor.assumeIsolated { BeepWitness.record() }
            }, nil)
        installed = status == noErr
        // Every refusal in the toolkit and the apps goes through
        // `RefusalFeedback.refuse()`, which names its call site here.
        RefusalFeedback.observer = { site in BeepWitness.recordRefusal(at: site) }
        if installed {
            // The audit requires this line, so a copy without the witness
            // cannot pass as one that never beeped.
            logger.notice("\(installedLine, privacy: .public)")
            let keyboard = "\(keyboardPrefix) \(FullKeyboardAccess.summary)"
            logger.notice("\(keyboard, privacy: .public)")
        } else {
            logger.error("beep witness: could not register (\(status, privacy: .public))")
        }
        return installed
    }

    /// A refusal's line: the call site `RefusalFeedback.refuse()` gave.
    static func refusalLine(site: String) -> String {
        "\(refusalPrefix) RefusalFeedback.refuse() at \(site)"
    }

    private static func recordRefusal(at site: String) {
        let text = refusalLine(site: site)
        logger.notice("\(text, privacy: .public)")
    }

    /// What one beep's line says, from what AppKit is handling when it ends.
    static func line(event: NSEvent?, keyWindow: NSWindow?, firstResponder: NSResponder?) -> String {
        var parts = [prefix, "alert sound played"]
        if let event {
            var text = "event \(describe(event.type))"
            if event.type == .keyDown || event.type == .keyUp {
                text += " keyCode \(event.keyCode)"
                if let characters = event.charactersIgnoringModifiers, !characters.isEmpty {
                    text += " chars \(characters.debugDescription)"
                }
            }
            parts.append(text)
        } else {
            parts.append("event none")
        }
        if let keyWindow {
            let ident = keyWindow.identifier?.rawValue ?? "-"
            parts.append("key window \(ident) \(keyWindow.title.debugDescription)")
        } else {
            parts.append("key window none")
        }
        if let firstResponder {
            parts.append("first responder \(type(of: firstResponder))")
        }
        return parts.joined(separator: "; ")
    }

    private static func describe(_ type: NSEvent.EventType) -> String {
        switch type {
        case .keyDown: "keyDown"
        case .keyUp: "keyUp"
        case .leftMouseDown: "leftMouseDown"
        case .leftMouseUp: "leftMouseUp"
        case .appKitDefined: "appKitDefined"
        case .systemDefined: "systemDefined"
        case .applicationDefined: "applicationDefined"
        case .flagsChanged: "flagsChanged"
        default: "type \(type.rawValue)"
        }
    }

    private static func record() {
        let window = NSApp?.keyWindow
        let text = line(event: NSApp?.currentEvent, keyWindow: window,
                        firstResponder: window?.firstResponder)
        logger.notice("\(text, privacy: .public)")
    }
}
