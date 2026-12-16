import AgenticDeveloperHubSDKUI
import AppKit

/// The host's Applications menu: one item per helper installed in the host's
/// bundle, in the suite definition's order, each with the helper's display
/// name and icon and launching it; then a separator and `Quit All
/// Applications`, which quits the running helpers and never the host.
///
/// The same object answers the global menu bar menu's helper items
/// (`ApplicationSuiteStatusMenu`), so the two menus do the same thing.
/// It is the menus' target, and menu items hold their target weakly: the
/// host keeps it for as long as the menus exist.
@MainActor
public final class ApplicationSuiteApplicationsMenu: NSObject {

    /// The main menu's title and identifier segment.
    public static let title = "Applications"
    public static let identifier = "applications"

    /// The Quit All Applications item's title and identifier segment.
    public static let quitAllTitle = "Quit All Applications"
    public static let quitAllIdentifier = "quit-all-applications"

    /// The items, in order.
    public let helpers: [ApplicationSuiteInstalledHelper]

    /// What the items call.
    public let launcher: ApplicationSuiteHelperLauncher

    /// The last launch or quit an item started, for a caller (a test) that
    /// waits on it.
    public private(set) var lastAction: Task<Void, Never>?

    /// Tells the user when a helper an item launches cannot be launched.
    private let failurePresenter: any ApplicationSuiteLaunchFailurePresenting

    /// - Parameters:
    ///   - helpers: the items, in order.
    ///   - launcher: what the items call.
    ///   - failurePresenter: shows a failed launch; tests pass a recorder.
    public init(
        helpers: [ApplicationSuiteInstalledHelper], launcher: ApplicationSuiteHelperLauncher,
        failurePresenter: any ApplicationSuiteLaunchFailurePresenting = ApplicationSuiteLaunchFailureAlert()
    ) {
        self.helpers = helpers
        self.launcher = launcher
        self.failurePresenter = failurePresenter
        super.init()
    }

    /// Builds the menu from the helpers installed in the launcher's host.
    public convenience init(
        launcher: ApplicationSuiteHelperLauncher,
        failurePresenter: any ApplicationSuiteLaunchFailurePresenting = ApplicationSuiteLaunchFailureAlert()
    ) {
        self.init(
            helpers: launcher.catalog.installedHelpers(), launcher: launcher, failurePresenter: failurePresenter)
    }

    /// The menu as a section of the standard main menu, which places it
    /// after the app menu and the standard File, Edit and View, before Window.
    /// Its items are `menu.applications.<slug>` and
    /// `menu.applications.quit-all-applications`.
    public var mainMenuSection: StandardMainMenu.Section {
        var commands = helpers.enumerated().map { index, helper in
            var command = MainMenuCommand(
                helper.displayName, action: #selector(launchHelper(_:)), target: self,
                identifier: helper.member.slug, tag: index)
            command.image = helper.menuIcon
            return command
        }
        if !commands.isEmpty {
            commands.append(.separator)
        }
        commands.append(MainMenuCommand(
            Self.quitAllTitle, action: #selector(quitAllHelpers(_:)), target: self,
            identifier: Self.quitAllIdentifier))
        return StandardMainMenu.Section(title: Self.title, commands: commands, identifier: Self.identifier)
    }

    /// The helper items for another menu (the status item's), each
    /// identified `<prefix>.<slug>`.
    public func helperItems(identifierPrefix: String) -> [NSMenuItem] {
        helpers.enumerated().map { index, helper in
            let item = NSMenuItem(title: helper.displayName, action: #selector(launchHelper(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.image = helper.menuIcon
            item.setAccessibilityIdentifier("\(identifierPrefix).\(helper.member.slug)")
            return item
        }
    }

    /// Quit All Applications for another menu, identified `identifier`.
    public func quitAllItem(identifier: String) -> NSMenuItem {
        let item = NSMenuItem(title: Self.quitAllTitle, action: #selector(quitAllHelpers(_:)), keyEquivalent: "")
        item.target = self
        item.setAccessibilityIdentifier(identifier)
        return item
    }

    /// Launches the helper the item stands for (its `tag`). A launch that
    /// fails (logged by the launcher) is shown to the user once, through the
    /// failure presenter; one refused because an update is being installed
    /// is only logged, the host being about to quit for the install.
    @objc public func launchHelper(_ sender: NSMenuItem) {
        guard helpers.indices.contains(sender.tag) else { return }
        let helper = helpers[sender.tag]
        let launcher = self.launcher
        let presenter = failurePresenter
        lastAction = Task { @MainActor in
            do {
                _ = try await launcher.launch(helper.member.name)
            } catch ApplicationSuiteLaunchError.updateInstalling {
                return
            } catch {
                presenter.presentLaunchFailure(helperName: helper.displayName, error: error)
            }
        }
    }

    /// Quits every running helper, and not the host.
    @objc public func quitAllHelpers(_ sender: Any?) {
        let launcher = self.launcher
        lastAction = Task { @MainActor in
            _ = await launcher.quitAll()
        }
    }
}

extension ApplicationSuiteApplicationsMenu: NSMenuItemValidation {

    /// Quit All Applications is enabled only while a helper runs, so with
    /// none running it does nothing.
    public func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(quitAllHelpers(_:)) {
            return launcher.isAnyHelperRunning
        }
        return true
    }
}
