import AppKit

/// Shows and removes a host's status item. `SystemApplicationSuiteStatusItemHost`
/// puts it in the system menu bar; tests pass a fake that records what it was
/// asked.
@MainActor
public protocol ApplicationSuiteStatusItemHost: AnyObject {

    /// Shows the status item with `image` and `menu`, creating it when there
    /// is none; with one already shown, changes its image.
    func show(image: NSImage, menu: NSMenu)

    /// Removes the status item, when there is one.
    func remove()

    /// The status item shown, or nil.
    var statusItem: NSStatusItem? { get }
}
