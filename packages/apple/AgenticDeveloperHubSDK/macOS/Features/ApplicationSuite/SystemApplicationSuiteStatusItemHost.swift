import AppKit

/// The host's one status item in the system menu bar.
@MainActor
public final class SystemApplicationSuiteStatusItemHost: ApplicationSuiteStatusItemHost {

    /// The status item button's accessibility identifier.
    public static let buttonIdentifier = "status-item"

    public private(set) var statusItem: NSStatusItem?
    private let statusBar: NSStatusBar

    public init(statusBar: NSStatusBar = .system) {
        self.statusBar = statusBar
    }

    public func show(image: NSImage, menu: NSMenu) {
        let item = statusItem ?? statusBar.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = image
        item.button?.setAccessibilityIdentifier(Self.buttonIdentifier)
        item.menu = menu
        statusItem = item
    }

    public func remove() {
        guard let statusItem else { return }
        statusBar.removeStatusItem(statusItem)
        self.statusItem = nil
    }
}
