import AppKit
import os

/// Asks before a quit drops running downloads (contract
/// `adbrowser-downloads`, criterion 3.3).
///
/// A host that keeps a download history calls ``holdsQuit(retry:)`` first
/// thing in `applicationShouldTerminate(_:)`. With no download running it
/// holds nothing and the quit goes on. With one running it shows an alert
/// and holds the quit (the host answers `.terminateCancel`):
///
/// - **Finish Downloading** (the default) leaves the app running. Nothing
///   quits later by itself: the quit was canceled, not deferred.
/// - **Cancel Downloads and Quit** cancels every running download, which the
///   manager records as canceled, and quits again through `retry`, which now
///   finds nothing running.
///
/// The alert is a sheet on a window of the app, so it neither blocks the
/// main thread nor brings the app forward; with no window to hang it on it
/// runs as an app-modal alert instead.
@MainActor
public final class BrowserDownloadsQuitPrompt {

    public enum Choice: Equatable, Sendable {
        case finishDownloading
        case cancelDownloadsAndQuit
    }

    static let finishTitle = "Finish Downloading"
    static let cancelTitle = "Cancel Downloads and Quit"
    static let finishIdentifier = "alert.finish-downloading"
    static let cancelIdentifier = "alert.cancel-downloads-and-quit"
    private static let logger = Logger(subsystem: "AgenticDeveloperHubSDK", category: "BrowserDownloads")

    /// Shows the alert built from these words and reports the choice: a
    /// sheet, or an app-modal alert. Tests answer it themselves.
    typealias Presenter = @MainActor (_ alert: NSAlert, _ choose: @escaping @MainActor (Choice) -> Void) -> Void

    /// Runs the retried quit once the current event is done: on the main
    /// run loop's next turn, never as a main-queue job (see
    /// ``onTheNextRunLoopTurn(_:)``). Tests may swap it.
    typealias RetryScheduler = @MainActor (_ retry: @escaping @MainActor () -> Void) -> Void

    private let manager: BrowserDownloadManager
    private let present: Presenter
    private let scheduleRetry: RetryScheduler
    /// Whether the alert is up now: a second quit while it shows is held
    /// without a second alert.
    private(set) var isShowing = false

    public convenience init(manager: BrowserDownloadManager = .shared) {
        self.init(manager: manager, present: BrowserDownloadsQuitPrompt.presentOnAWindow)
    }

    init(
        manager: BrowserDownloadManager,
        present: @escaping Presenter,
        scheduleRetry: @escaping RetryScheduler = BrowserDownloadsQuitPrompt.onTheNextRunLoopTurn
    ) {
        self.manager = manager
        self.present = present
        self.scheduleRetry = scheduleRetry
    }

    /// Whether the quit asked for now must stop here.
    ///
    /// - Parameter retry: Quits again, once the user chose to cancel the
    ///   downloads (`NSApp.terminate(nil)`).
    /// - Returns: `false` when no download runs (quit on); `true` while the
    ///   alert decides, whatever it decides (the host cancels this quit).
    public func holdsQuit(retry: @escaping @MainActor () -> Void) -> Bool {
        if isShowing { return true }
        let running = manager.running
        guard !running.isEmpty else { return false }
        isShowing = true
        let alert = Self.makeAlert(names: running.map(\.fileName))
        Self.logger.info("quit held: \(running.count) downloads running, asking")
        present(alert) { [weak self] choice in
            guard let self else { return }
            self.isShowing = false
            Self.logger.info("quit prompt answered: \(String(describing: choice), privacy: .public)")
            switch choice {
            case .finishDownloading:
                break
            case .cancelDownloadsAndQuit:
                self.manager.cancelAll()
                // On the next turn of the run loop: the alert may have
                // answered inside this very quit's `applicationShouldTerminate`
                // (the app-modal path), which must return before a new quit.
                self.scheduleRetry(retry)
            }
        }
        return true
    }

    /// Runs `retry` on the main run loop's next turn, as a run-loop block
    /// rather than a main-queue job (`Task { @MainActor }`,
    /// `DispatchQueue.main.async`).
    ///
    /// The retry is `NSApp.terminate(nil)`, and a host whose delegate answers
    /// `.terminateLater` (the toolkit's `ApplicationShutdownCoordinator`)
    /// makes `terminate` spin a nested run loop until the reply comes. A run
    /// loop nested inside a main-queue job never drains the main queue (it is
    /// serial and not re-entered), so neither the main actor's flush and its
    /// budget timer nor an `OperationQueue.main` observer could ever run: the
    /// quit hung for good, a history write blocked behind it (contract
    /// adbrowser-downloads, 3.3(d)). A run-loop block is not a main-queue job,
    /// so the nested loop drains the main queue as the outer one does.
    static func onTheNextRunLoopTurn(_ retry: @escaping @MainActor () -> Void) {
        let main = CFRunLoopGetMain()
        CFRunLoopPerformBlock(main, CFRunLoopMode.commonModes.rawValue) {
            MainActor.assumeIsolated { retry() }
        }
        CFRunLoopWakeUp(main)
    }

    // MARK: - The alert

    /// The alert for these running downloads' names: Finish Downloading
    /// first (the default, Return), Cancel Downloads and Quit second.
    static func makeAlert(names: [String]) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = messageText(count: names.count)
        alert.informativeText = informativeText(names: names)
        let finish = alert.addButton(withTitle: finishTitle)
        finish.setAccessibilityIdentifier(finishIdentifier)
        finish.setAccessibilityLabel(finishTitle)
        let cancel = alert.addButton(withTitle: cancelTitle)
        cancel.setAccessibilityIdentifier(cancelIdentifier)
        cancel.setAccessibilityLabel(cancelTitle)
        return alert
    }

    static func messageText(count: Int) -> String {
        count == 1 ? "A download is still running." : "\(count) downloads are still running."
    }

    static func informativeText(names: [String]) -> String {
        guard let first = names.first else { return "" }
        switch names.count {
        case 1: return "If you quit now, \u{201C}\(first)\u{201D} will be canceled."
        case 2: return "If you quit now, \u{201C}\(first)\u{201D} and 1 other download will be canceled."
        default:
            return "If you quit now, \u{201C}\(first)\u{201D} and \(names.count - 1) other downloads will be canceled."
        }
    }

    static func choice(for response: NSApplication.ModalResponse) -> Choice {
        response == .alertSecondButtonReturn ? .cancelDownloadsAndQuit : .finishDownloading
    }

    /// A sheet on the frontmost browser window (the downloads are the
    /// browser's), else on the app's main or first visible ordinary window
    /// (a quiet app has no main window); app-modal when there is none.
    static func presentOnAWindow(_ alert: NSAlert, _ choose: @escaping @MainActor (Choice) -> Void) {
        let browserWindows = Set(
            WebBrowserWindowController.openWindows.compactMap { $0.window.map(ObjectIdentifier.init) })
        let usable: (NSWindow) -> Bool = { $0.isVisible && $0.attachedSheet == nil }
        let ordered = NSApp.orderedWindows
        let window = ordered.first { usable($0) && browserWindows.contains(ObjectIdentifier($0)) }
            ?? [NSApp.mainWindow, NSApp.keyWindow].compactMap { $0 }.first(where: usable)
            ?? ordered.first { usable($0) && !($0 is NSPanel) && $0.canBecomeMain }
        if let window, window.attachedSheet == nil {
            alert.beginSheetModal(for: window) { response in
                MainActor.assumeIsolated { choose(choice(for: response)) }
            }
        } else {
            choose(choice(for: alert.runModal()))
        }
    }
}
