import AgenticDeveloperHubSDKCoreUI
import AgenticDeveloperHubSDKUI
import AppKit

/// "Check for Updates…" in the app menu and the status menu, and the
/// "Install Updates Automatically" choice beside it in the status menu.
///
/// There is no feature without an updater (`init?(updater: nil)` is nil): an
/// app with no feed or signing key gets no item at all, rather than one that is
/// greyed out for a reason its user cannot act on.
///
/// The status menu carries both because an accessory app has no menu bar of its
/// own until it is frontmost, so its status menu is where people look.
///
/// The toggle appears only where the updater checks in the background. In the
/// dev channel nothing ever checks unasked, so "install automatically" would be
/// a checkmark that changes nothing.
@MainActor
public final class AppUpdatesFeature: AppFeature {
    private let checkForUpdates: () -> Void
    private let canCheckForUpdates: () -> Bool
    private let installsUpdatesAutomatically: () -> Bool
    private let setInstallsUpdatesAutomatically: (Bool) -> Void
    private let checkQuietly: () -> Void
    private let offersAutomaticInstall: Bool

    public convenience init?(updater: AppUpdater?) {
        guard let updater else { return nil }
        self.init(
            checkForUpdates: { updater.checkForUpdates() },
            canCheckForUpdates: { updater.canCheckForUpdates },
            installsUpdatesAutomatically: { updater.installsUpdatesAutomatically },
            setInstallsUpdatesAutomatically: { updater.installsUpdatesAutomatically = $0 },
            offersAutomaticInstall: updater.configuration.checksInBackground,
            checkQuietly: { updater.checkForUpdatesInBackground() })
    }

    /// The updater's four operations as closures, so a test drives the menu
    /// contract without starting Sparkle.
    init(
        checkForUpdates: @escaping () -> Void,
        canCheckForUpdates: @escaping () -> Bool,
        installsUpdatesAutomatically: @escaping () -> Bool,
        setInstallsUpdatesAutomatically: @escaping (Bool) -> Void,
        offersAutomaticInstall: Bool,
        checkQuietly: (() -> Void)? = nil
    ) {
        self.checkForUpdates = checkForUpdates
        self.canCheckForUpdates = canCheckForUpdates
        self.installsUpdatesAutomatically = installsUpdatesAutomatically
        self.setInstallsUpdatesAutomatically = setInstallsUpdatesAutomatically
        self.checkQuietly = checkQuietly ?? checkForUpdates
        self.offersAutomaticInstall = offersAutomaticInstall
        super.init()
        scriptingKeys = [ScriptingKey.installsAutomatically, ScriptingKey.canCheck]

        // Section 2: after the sections other features fill (Notes 0, AI Chat and
        // Terminal 1), so these two form their own group above Quit.
        let checkTitle = "Check for Updates…"
        // The app menu's contributions follow About directly, so order 0 puts
        // this item right under it.
        menuContributions = [
            MenuContribution(
                slot: .app, title: checkTitle, order: 0,
                isEnabled: { canCheckForUpdates() },
                action: { checkForUpdates() }),
            MenuContribution(
                slot: .statusItem(section: 2), title: checkTitle, order: 0,
                isEnabled: { canCheckForUpdates() },
                action: { checkForUpdates() })
        ]
        if offersAutomaticInstall {
            menuContributions.append(MenuContribution(
                slot: .statusItem(section: 2), title: "Install Updates Automatically", order: 10,
                isChecked: { installsUpdatesAutomatically() },
                identifier: "install-automatically",
                action: { setInstallsUpdatesAutomatically(!installsUpdatesAutomatically()) }))
        }
    }

    // MARK: - A host's status menu

    /// The targets of the items ``statusMenuItems(identifierPrefix:)`` last
    /// built, kept because a menu item holds its target weakly.
    private var statusMenuTargets: [ClosureMenuItemTarget] = []

    /// The status menu's update items as menu items, for a host that builds
    /// its status menu itself (an application suite's global menu): Check for
    /// Updates… and, where the updater checks in the background, Install
    /// Updates Automatically, each `<identifierPrefix>.<slug>` as the
    /// contributed items are named in a status menu.
    public func statusMenuItems(identifierPrefix: String = "status-item") -> [NSMenuItem] {
        let contributions = menuContributions.filter {
            if case .statusItem = $0.slot { return true }
            return false
        }.sorted { $0.order < $1.order }
        statusMenuTargets = []
        return contributions.map { contribution in
            let target = ClosureMenuItemTarget(
                action: contribution.action, isEnabled: contribution.isEnabled, isChecked: contribution.isChecked)
            statusMenuTargets.append(target)
            let item = NSMenuItem(
                title: contribution.title,
                action: #selector(ClosureMenuItemTarget.performMenuAction(_:)),
                keyEquivalent: "")
            item.target = target
            let name = contribution.identifier ?? AccessibilityID.slug(contribution.title)
            item.setAccessibilityIdentifier("\(identifierPrefix).\(name)")
            return item
        }
    }

    // MARK: - Scripting

    /// The application properties `installs updates automatically` and `can
    /// check for updates`, and the command `check for updates`.
    public enum ScriptingKey {
        public static let installsAutomatically = "scriptingInstallsUpdatesAutomatically"
        public static let canCheck = "scriptingCanCheckForUpdates"
    }

    public override func value(forScriptingKey key: String) -> Any? {
        switch key {
        case ScriptingKey.installsAutomatically: return installsUpdatesAutomatically()
        case ScriptingKey.canCheck: return canCheckForUpdates()
        default: return nil
        }
    }

    public override func setValue(_ value: Any?, forScriptingKey key: String) {
        guard key == ScriptingKey.installsAutomatically else { return }
        guard offersAutomaticInstall else {
            ScriptingError.unsupported(
                class: "application",
                operation: "installing updates automatically in a build that never checks unasked")
                .report(to: NSScriptCommand.current())
            return
        }
        guard let isOn = ScriptDescriptorValue.decode(value) as? Bool else {
            ScriptingError.wrongType(class: "application", key: "installs updates automatically")
                .report(to: NSScriptCommand.current())
            return
        }
        setInstallsUpdatesAutomatically(isOn)
    }

    /// Starts a check that shows nothing unless an update is found; false
    /// when the updater cannot check now (one is already running).
    func scriptCheckForUpdates() -> Bool {
        guard canCheckForUpdates() else { return false }
        checkQuietly()
        return true
    }
}

/// AppleScript: `check for updates` — starts a background check, as the
/// updater's own schedule does: nothing shows unless an update is found.
/// Answers whether a check started.
@objc(CheckForUpdatesCommand)
public final class CheckForUpdatesCommand: MainActorScriptCommandBase {
    public override func performMain() -> Any? {
        guard let feature = requireFeature(
            AppUpdatesFeature.self, unavailable: "This build has no update feed.") else { return nil }
        return feature.scriptCheckForUpdates()
    }
}
