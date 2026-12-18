import AppKit
@preconcurrency import Sparkle

/// Sparkle's standard updater, for any bundle with a feed and a signing key.
/// A dev-channel build checks only when asked — see `AppUpdaterConfiguration`.
@MainActor
public final class AppUpdater {
    public let configuration: AppUpdaterConfiguration
    private let controller: SPUStandardUpdaterController
    /// Held here: Sparkle keeps its delegate weakly.
    let policy: AppUpdaterPolicy

    public init?(bundle: Bundle = .main) {
        guard let configuration = AppUpdaterConfiguration(infoDictionary: bundle.infoDictionary ?? [:])
        else { return nil }
        self.configuration = configuration
        policy = AppUpdaterPolicy(checksInBackground: configuration.checksInBackground)
        controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: policy, userDriverDelegate: nil)
    }

    public func checkForUpdates() { controller.checkForUpdates(nil) }
    /// A check that shows nothing unless it finds an update: what a script's
    /// `check for updates` runs, so a script never opens the progress window.
    public func checkForUpdatesInBackground() { controller.updater.checkForUpdatesInBackground() }
    public var canCheckForUpdates: Bool { controller.updater.canCheckForUpdates }

    /// Whether a found update is downloaded and installed without asking
    /// (Sparkle's `automaticallyDownloadsUpdates`). Info.plist's
    /// `SUAutomaticallyUpdate` is only the default; the person's choice is
    /// saved by Sparkle and wins over it.
    public var installsUpdatesAutomatically: Bool {
        get { controller.updater.automaticallyDownloadsUpdates }
        set { controller.updater.automaticallyDownloadsUpdates = newValue }
    }

    /// Work that must finish before Sparkle installs an update, such as a
    /// suite host quitting the helpers it carries
    /// (`ApplicationSuiteHostAppDelegate.quitsHelpersBeforeInstalling(with:)`).
    /// It is started when Sparkle announces the install, and a relaunching
    /// install waits for it. An update Sparkle installs when the app quits
    /// runs it from the app's `applicationShouldTerminate(_:)`
    /// (``prepareForInstallOnQuit()``). Nil: nothing runs.
    public var beforeInstall: (@MainActor () async -> Void)? {
        get { policy.beforeInstall }
        set { policy.beforeInstall = newValue }
    }

    /// Whether a downloaded update waits to be installed when the app quits
    /// (Sparkle's `updater(_:willInstallUpdateOnQuit:immediateInstallationBlock:)`).
    public var installsUpdateOnQuit: Bool { policy.installsUpdateOnQuit }

    /// When an update is to be installed as the app quits: starts
    /// `beforeInstall` (or returns the run already under way) for
    /// `applicationShouldTerminate(_:)` to wait for before the app exits and
    /// Sparkle replaces the bundle. Nil when no update waits for the quit or
    /// there is no `beforeInstall`: the app may quit at once.
    public func prepareForInstallOnQuit() -> Task<Void, Never>? {
        policy.preparationForInstallOnQuit()
    }

    /// Called when Sparkle aborts an update cycle with an error (an install
    /// that failed or that the user cancelled at the authorization prompt
    /// among them), so work `beforeInstall` held off can resume. Nil:
    /// nothing is called.
    public var updateDidAbort: (@MainActor () -> Void)? {
        get { policy.updateDidAbort }
        set { policy.updateDidAbort = newValue }
    }
}

/// Refuses Sparkle's background work when the channel doesn't allow it.
/// Asked per check rather than by turning `automaticallyChecksForUpdates` off:
/// that setting is saved in the bundle id's defaults, which a dev build shares
/// with a release build of the same app.
///
/// It also runs `beforeInstall` before an update is installed: started when
/// Sparkle says it will install (`updater(_:willInstallUpdate:)`), and
/// waited for before the relaunch Sparkle lets a delegate postpone
/// (`updater(_:shouldPostponeRelaunchForUpdate:untilInvokingBlock:)`). The
/// two share one run, so the work is done once per install. An update
/// Sparkle installs when the app quits
/// (`updater(_:willInstallUpdateOnQuit:immediateInstallationBlock:)`) is
/// remembered, so the app's termination can run and wait for the same work
/// (`preparationForInstallOnQuit()`): Sparkle installs it once the process
/// has exited, and nothing else would hold the exit.
final class AppUpdaterPolicy: NSObject, SPUUpdaterDelegate {
    private let checksInBackground: Bool

    /// What runs before an install; nil: nothing, and no relaunch waits.
    var beforeInstall: (@MainActor () async -> Void)?

    /// What runs when Sparkle aborts an update cycle; nil: nothing.
    var updateDidAbort: (@MainActor () -> Void)?

    /// Whether a downloaded update waits for the app to quit to be installed.
    private(set) var installsUpdateOnQuit = false

    /// The run of `beforeInstall` for the install under way, if any.
    private var preparing: Task<Void, Never>?

    init(checksInBackground: Bool) {
        self.checksInBackground = checksInBackground
    }

    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        guard !checksInBackground, updateCheck == .updatesInBackground else { return }
        throw NSError(domain: "AppUpdater", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "A dev-channel build checks for updates only when asked."
        ])
    }

    func updaterShouldPromptForPermissionToCheck(forUpdates updater: SPUUpdater) -> Bool {
        checksInBackground
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) {
        installsUpdateOnQuit = false
        let work = updateDidAbort
        Task { @MainActor in work?() }
    }

    func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) {
        prepareForInstall()
    }

    /// Remembers the install on quit and leaves it to Sparkle (false): the
    /// update cycle goes on, and Sparkle installs the update when the app
    /// terminates.
    func updater(
        _ updater: SPUUpdater,
        willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        installsUpdateOnQuit = true
        return false
    }

    /// The run of `beforeInstall` the app's termination waits for when an
    /// update is installed on quit; nil when none is, or nothing is to run.
    func preparationForInstallOnQuit() -> Task<Void, Never>? {
        guard installsUpdateOnQuit, beforeInstall != nil else { return nil }
        return prepareForInstall()
    }

    func updater(
        _ updater: SPUUpdater,
        shouldPostponeRelaunchForUpdate item: SUAppcastItem,
        untilInvokingBlock installHandler: @escaping () -> Void
    ) -> Bool {
        guard beforeInstall != nil else { return false }
        let preparation = prepareForInstall()
        Task { @MainActor in
            await preparation.value
            installHandler()
        }
        return true
    }

    /// Starts `beforeInstall`, or returns the run already under way, so the
    /// two Sparkle calls of one install run it once. A finished run is
    /// forgotten, so the next install runs it again.
    @discardableResult
    func prepareForInstall() -> Task<Void, Never> {
        if let preparing { return preparing }
        let work = beforeInstall
        let task = Task<Void, Never> { @MainActor in
            if let work {
                await work()
            }
        }
        preparing = task
        Task { @MainActor [weak self] in
            await task.value
            self?.preparing = nil
        }
        return task
    }
}
