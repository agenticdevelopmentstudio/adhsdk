import AppKit

/// Builds the global menu bar menu of a host: an `Applications` section
/// header, the helper items with their icons, Quit All Applications, the
/// host's own items, `Settings…` (⌘,) and `Quit <host name>` (⌘Q).
@MainActor
public enum ApplicationSuiteStatusMenu {

    /// The prefix of every item's identifier.
    public static let identifierPrefix = "status-item"

    /// The menu.
    /// - Parameters:
    ///   - applications: the Applications menu whose actions the helper items
    ///     and Quit All Applications share.
    ///   - hostName: interpolated into the Quit item.
    ///   - hostItems: the host's own items, between separators after Quit All
    ///     Applications; none adds no section.
    ///   - settingsTarget, settingsAction: what Settings… sends.
    public static func make(
        applications: ApplicationSuiteApplicationsMenu,
        hostName: String,
        hostItems: [NSMenuItem],
        settingsTarget: AnyObject?,
        settingsAction: Selector
    ) -> NSMenu {
        let menu = NSMenu(title: hostName)
        let header = NSMenuItem.sectionHeader(title: ApplicationSuiteApplicationsMenu.title)
        header.setAccessibilityIdentifier("\(identifierPrefix).applications")
        menu.addItem(header)
        for item in applications.helperItems(identifierPrefix: "\(identifierPrefix).applications") {
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(applications.quitAllItem(
            identifier: "\(identifierPrefix).\(ApplicationSuiteApplicationsMenu.quitAllIdentifier)"))
        if !hostItems.isEmpty {
            menu.addItem(.separator())
            hostItems.forEach(menu.addItem)
        }
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: settingsAction, keyEquivalent: ",")
        settings.target = settingsTarget
        settings.setAccessibilityIdentifier("\(identifierPrefix).settings")
        menu.addItem(settings)
        menu.addItem(.separator())
        let quit = NSMenuItem(
            title: "Quit \(hostName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        quit.setAccessibilityIdentifier("\(identifierPrefix).quit")
        menu.addItem(quit)
        return menu
    }
}
