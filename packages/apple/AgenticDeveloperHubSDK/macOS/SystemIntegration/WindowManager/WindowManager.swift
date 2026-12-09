import AppKit
import Combine
import os
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase

/// Top-level coordinator for window infrastructure. Owns a
/// `WindowFrameManager` (frame persistence + screen-change handling),
/// a `WindowRegistry` (live `SingleWindowController` lookup), and the
/// recents/reopen-on-launch policy for both document and non-document
/// single windows.
///
/// Most callers go through one of the sub-services: e.g.
/// `WindowManager.shared.frames.restoreFrame(...)` or
/// `WindowManager.shared.registry.controller(forID:)`. Recents recording
/// happens automatically — `SingleWindowController` lifecycle hooks call
/// `windowDidInteract(_:kind:)` and the manager routes from there.
/// The one write `WindowManager` makes to AppKit's recent-documents limit.
/// `UserDefaults` is the production conformer; a test passes an in-memory
/// recorder so nothing reaches a shared or on-disk defaults domain.
public protocol RecentDocumentsLimitWriting: AnyObject {
    func set(_ value: Int, forKey defaultName: String)
}

extension UserDefaults: RecentDocumentsLimitWriting {}

/// A test home's limit writer: the value goes to the registration domain, which
/// lives in memory and is never saved, so a copy run with `APP_TEST_HOME` never
/// writes `NSRecentDocumentsLimit` into the owner's defaults. AppKit still reads
/// it when the owner's domain holds no value of its own.
public final class RegistrationDomainLimitWriter: RecentDocumentsLimitWriting {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func set(_ value: Int, forKey defaultName: String) {
        defaults.register(defaults: [defaultName: value])
    }
}

@MainActor
public final class WindowManager {

    /// The app's one manager. It restores the previous session's windows by
    /// itself (`scheduleAutomaticLaunchRestore()`): no host calls
    /// `restoreOnLaunch()`.
    public static let shared: WindowManager = {
        let manager = WindowManager(screenManager: .shared)
        manager.scheduleAutomaticLaunchRestore()
        return manager
    }()

    /// `true` once the automatic launch restore has run. From then on a
    /// controller that registers late — a feature started after launch —
    /// restores its own window as it registers (`controllerDidRegister(_:)`).
    private var hasRunLaunchRestore = false

    /// Window ids already given their launch restore, so building a controller
    /// a second time in one process never re-shows a window the user has since
    /// closed or moved on from.
    private var launchRestoredIDs: Set<String> = []

    /// Frame persistence + screen-change handling.
    public let frames: WindowFrameManager

    /// Live `SingleWindowController` lookup by `windowID`.
    public let registry = WindowRegistry()

    /// Factories for the host's windows, keyed by `windowID`. The host registers
    /// every window it has via `register(id:make:)`; `restoreOnLaunch()` builds
    /// them (so they self-register) and re-shows the ones whose own `WindowSpec`
    /// persists visibility and that were visible last session.
    private var windowFactories: [String: @MainActor () -> Void] = [:]

    private static let logger = Logger(
        subsystem: "com.mikefullerton.agenticdeveloperhubsdk",
        category: "WindowManager"
    )

    /// `true` once `NSApplication.willTerminateNotification` has fired. Read
    /// by `SingleWindowController.windowWillClose(_:)`: AppKit sends
    /// `windowWillClose:` to still-visible windows while the app is quitting,
    /// and persisting `visible = false` there would stop a window the user
    /// left open from reopening next launch. See `WindowManagerTerminationTests`.
    public internal(set) var isTerminating = false

    public enum InteractionKind: Sendable {
        case show
        case close
    }

    /// AppKit's UserDefaults key for the recent-documents cap. Writing this
    /// adjusts `NSDocumentController.maximumRecentDocumentCount` (which is
    /// otherwise read-only) without subclassing `NSDocumentController`.
    private static let recentDocumentsLimitKey = "NSRecentDocumentsLimit"

    private var recentCountCancellable: AnyCancellable?

    /// Where the recent-documents limit is written. AppKit reads it from
    /// `UserDefaults.standard`, which is the production value; a test passes an
    /// in-memory recorder, because `.standard` is one defaults domain for every
    /// process of a parallel test run (another worker's manager writing its own
    /// count there lands between a test's write and its read), and a defaults
    /// suite of the test's own leaves an empty plist behind after its domain
    /// is removed.
    private let recentDocumentsDefaults: RecentDocumentsLimitWriting

    /// True under a test home: the copy neither adds to nor reopens the
    /// owner's recent documents (AppKit keeps that list per bundle id, outside
    /// the scratch home), and writes no recents limit to the owner's defaults.
    private let isTestHome: Bool

    public init(
        screenProvider: ScreenProvider = RealScreenProvider(),
        storage: WindowStateStorage = WindowManager.defaultStorage(),
        screenManager: ScreenManager? = nil,
        recentDocumentsDefaults: RecentDocumentsLimitWriting? = nil,
        isTestHome: Bool = AppStorageLocation.isTestHome()
    ) {
        self.isTestHome = isTestHome
        self.recentDocumentsDefaults = recentDocumentsDefaults
            ?? (isTestHome ? RegistrationDomainLimitWriter() : UserDefaults.standard)
        // Exactly one ScreenManager owns the persisted screen-set list and the
        // screen-change observer. Production shares `.shared`; tests inject an
        // isolated one. Never let this default to a fresh orphan — a second
        // ScreenManager on the same persistence key would clobber the real
        // one's state and double-register the notification observer.
        self.frames = WindowFrameManager(
            screenProvider: screenProvider,
            storage: storage,
            screenManager: screenManager ?? .shared
        )
        applyRecentDocumentCountFromSettings()
        // Mirror future setting changes through to AppKit.
        recentCountCancellable = UserSettings.recentWindowsCount.$currentValue
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.applyRecentDocumentCountFromSettings() }
        // Latch app termination so window teardown can tell a user-initiated
        // close (persist hidden) apart from windows closing only because the
        // app is quitting (must not clobber persisted visibility).
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppWillTerminate),
            name: NSApplication.willTerminateNotification,
            object: nil
        )
    }

    /// The window-state storage a manager gets when its host names none: the
    /// app's settings (`UserSettings.shared`, its real defaults domain), or,
    /// under `APP_TEST_HOME`, a file in the scratch home's support folder.
    ///
    /// A scratch home moves the app's database but not its defaults domain, so
    /// a test copy keeping its windows in `UserSettings.shared` would write its
    /// frames and visibility over the owner's (every app, every window: the
    /// browser's Downloads window, the notes, the settings) and reopen the
    /// owner's windows at its own launch. Chosen here, the one place every
    /// manager's default storage is made, rather than in each window.
    public static func defaultStorage(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        sharedSettings: SettingsStore = UserSettings.shared
    ) -> WindowStateStorage {
        guard let testHome = AppStorageLocation.testHome(environment: environment) else {
            return SettingsStoreWindowStateStorage(settings: sharedSettings)
        }
        return PropertyListWindowStateStorage(fileURL: testHomeStorageURL(inHome: testHome))
    }

    /// `<test home>/Library/Application Support/<app>/WindowState.plist`.
    public static func testHomeStorageURL(inHome home: URL) -> URL {
        AppStorageLocation.supportDirectory(inHome: home)
            .appendingPathComponent("WindowState.plist", isDirectory: false)
    }

    @objc private func handleAppWillTerminate() {
        isTerminating = true
    }

    // MARK: - Recents recording

    /// Lifecycle event from `SingleWindowController`. The manager owns the
    /// policy: spec lookup, behavior gating, OS-level recents call for
    /// document windows. AppKit auto-discovers the Open Recent submenu by
    /// finding any menu item whose action is `clearRecentDocuments:` — no
    /// explicit binding is needed here.
    public func windowDidInteract(_ controller: SingleWindowController, kind: InteractionKind) {
        guard kind == .show else { return }
        guard let spec = controller.windowSpec, spec.behavior.contains(.includeInRecents) else { return }

        if let url = controller.documentURL, !isTestHome {
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
        }
        // Single-window (non-document) tracking is intentionally a no-op
        // here; it lands in a follow-up slice with `WindowRecentsTracker`.
    }

    // MARK: - Eviction count

    /// Mirrors `UserSettings.recentWindowsCount` into AppKit's recent-
    /// documents limit. Writing the `NSRecentDocumentsLimit` user default
    /// is the public knob — `maximumRecentDocumentCount` itself is
    /// read-only. AppKit honors the new limit on the next
    /// `noteNewRecentDocumentURL` call.
    public func applyRecentDocumentCountFromSettings() {
        let count = UserSettings.recentWindowsCount.currentValue
        recentDocumentsDefaults.set(count, forKey: Self.recentDocumentsLimitKey)
    }

    // MARK: - Launch restore

    /// Tells the manager how to build the window `id`: `make` constructs its
    /// controller (which self-registers with `registry`) **without** showing it.
    /// The host registers every window it has, once, from
    /// `applicationDidFinishLaunching`; the framework's automatic launch
    /// restore runs after that.
    ///
    /// The host does not decide, and does not need to know, whether a window
    /// comes back at launch. That is the window's own `WindowSpec.behavior`,
    /// chosen where the window is built — `.canReopenOnLaunch` and
    /// `.persistsVisibility` are on by default, and a window that should not
    /// reopen turns them off there.
    public func register(id: String, make: @escaping @MainActor () -> Void) {
        windowFactories[id] = make
    }

    @available(*, deprecated, renamed: "register(id:make:)",
               message: "Register every window; whether it reopens is its WindowSpec's call.")
    public func registerRestorable(id: String, make: @escaping @MainActor () -> Void) {
        register(id: id, make: make)
    }

    /// One-shot restore for everything window-related. **The framework calls
    /// this; a host never does.** `WindowManager.shared` runs it on the main
    /// queue's turn after `applicationDidFinishLaunching`, once the host has
    /// built its controllers and `register(id:make:)`-ed its factories, and a
    /// controller built after that restores itself as it registers. Every
    /// window saved as visible is built and handed to its controller's
    /// `restoreVisibilityIfNeeded()`, which re-shows it if its
    /// spec opts in. Windows saved as closed are not built at all. Then routes
    /// through `reopenRecentsOnLaunch()` to repopulate document windows.
    ///
    /// **Unconditional.** A window the user left open comes back — after a
    /// quit, an update, a crash or a restart — whatever macOS's "Close windows
    /// when quitting an application" says. That preference and
    /// `reopenOnLaunchPolicy` govern document windows only
    /// (`reopenRecentsOnLaunch()`); a window that should never come back says
    /// so in its own `WindowSpec` (drop `.canReopenOnLaunch`).
    ///
    /// A visible flag that no registered window and no live controller claims
    /// yet is logged and kept: a feature that builds its controller after
    /// launch restores it as it registers (`controllerDidRegister(_:)`), and
    /// clearing the flag here would leave that window closed.
    ///
    /// Re-invoke on reactivation (e.g. a second-launch
    /// `DistributedNotification`) so persisted-visible windows reappear
    /// when an LSUIElement app is re-frontmost.
    public func restoreOnLaunch() {
        hasRunLaunchRestore = true
        restoreSavedVisibleWindows()
        reopenRecentsOnLaunch()
    }

    // MARK: - Automatic launch restore

    /// Runs `restoreOnLaunch()` on the main queue's next turn after the app
    /// finishes launching, which is after the host's
    /// `applicationDidFinishLaunching(_:)` has built and registered its
    /// windows. Restoring is the framework's job; a host only builds its
    /// windows. Skipped under XCTest, where a test host must not reopen the
    /// developer's windows.
    func scheduleAutomaticLaunchRestore() {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        let run: @MainActor () -> Void = { [weak self] in
            guard let self, !self.hasRunLaunchRestore else { return }
            self.restoreOnLaunch()
        }
        if NSRunningApplication.current.isFinishedLaunching {
            DispatchQueue.main.async { MainActor.assumeIsolated { run() } }
        } else {
            launchObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    if let observer = self?.launchObserver {
                        NotificationCenter.default.removeObserver(observer)
                        self?.launchObserver = nil
                    }
                    DispatchQueue.main.async { MainActor.assumeIsolated { run() } }
                }
            }
        }
    }

    private var launchObserver: NSObjectProtocol?

    /// Called by `SingleWindowController` as it registers. Once the launch
    /// restore has run, a controller built later restores its own window, so a
    /// feature that starts after launch still gets its window back. Deferred a
    /// turn so the subclass finishes initialising first.
    func controllerDidRegister(_ controller: SingleWindowController) {
        guard hasRunLaunchRestore, !launchRestoredIDs.contains(controller.windowID) else { return }
        launchRestoredIDs.insert(controller.windowID)
        DispatchQueue.main.async { [weak controller] in
            MainActor.assumeIsolated { controller?.restoreVisibilityIfNeeded() }
        }
    }

    /// Forgets everything kept under `controller`'s window id: its spec, its
    /// registry entry and its launch-restore mark. For a window whose id is
    /// made fresh for each opening (`<kind>-<UUID>`), called as it closes —
    /// nothing will ask for that id again, so whatever stays under it is kept
    /// for the life of the process, one entry per opening.
    public func forgetOneOffWindow(_ controller: SingleWindowController) {
        controller.windowSpec = nil
        registry.unregister(controller)
        launchRestoredIDs.remove(controller.windowID)
    }

    private func restoreSavedVisibleWindows() {
        for (id, make) in windowFactories
        where registry.controller(forID: id) == nil && frames.savedVisibility(for: id) == true {
            make()
        }

        for id in registry.registeredIDs {
            launchRestoredIDs.insert(id)
            registry.controller(forID: id)?.restoreVisibilityIfNeeded()
        }

        for id in frames.visibleWindowIDs()
        where windowFactories[id] == nil && registry.controller(forID: id) == nil {
            Self.logger.info(
                """
                restoreOnLaunch: visible window '\(id, privacy: .public)' has no controller yet; \
                restored if one registers
                """
            )
        }
    }

    // MARK: - Reopen on launch

    /// Decides whether to re-show document windows from
    /// `NSDocumentController.recentDocumentURLs` based on the user's
    /// `reopenOnLaunchPolicy`. Called by `restoreOnLaunch()`; hosts should
    /// not normally invoke this directly.
    public func reopenRecentsOnLaunch() {
        // No running application (e.g. a headless unit test) → nothing to reopen.
        // `NSApp` is an implicitly-unwrapped optional that's nil until NSApplication
        // is initialized, so guard it rather than crashing on `NSApp.windows`.
        guard let app = NSApp else { return }
        // The owner's recent documents are not a test home's to open.
        guard !isTestHome else { return }

        let policy = UserSettings.reopenOnLaunchPolicy.currentValue
        let shouldReopen = policy.shouldReopen(systemDefault: ReopenOnLaunchPolicy.systemDefault)

        if !shouldReopen {
            // Override AppKit's own state restoration: close any document
            // windows it auto-restored. Iterate windowControllers so we
            // close the controller (not just the window).
            for window in app.windows {
                guard let controller = window.windowController, controller.document != nil else { continue }
                controller.close()
            }
            return
        }

        // Skip URLs AppKit has already restored to avoid duplicate windows.
        let alreadyOpen: Set<URL> = Set(
            app.windows.compactMap {
                ($0.windowController?.document as? NSDocument)?.fileURL
            }
        )
        for url in NSDocumentController.shared.recentDocumentURLs where !alreadyOpen.contains(url) {
            NSDocumentController.shared.openDocument(
                withContentsOf: url,
                display: true
            ) { _, _, _ in }
        }
    }
}

extension SingleWindowController {

    /// URL of this controller's `NSDocument`, if any. Used by
    /// `WindowManager.windowDidInteract(_:kind:)` to route document windows
    /// through `NSDocumentController.shared.noteNewRecentDocumentURL(_:)`.
    public var documentURL: URL? {
        (document as? NSDocument)?.fileURL
    }
}
