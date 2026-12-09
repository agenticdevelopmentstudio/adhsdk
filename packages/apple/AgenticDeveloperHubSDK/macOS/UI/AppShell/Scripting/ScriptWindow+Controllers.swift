import AppKit

/// The two shapes a feature's window takes, as `ScriptWindow`s: one window
/// the feature keeps (`single`), or a kind of window it opens any number of
/// (`kind`). A feature lists them in `AppFeature.scriptWindows`, and
/// `ScriptingRouter.register(_:)` hands them to `ScriptWindows`, so every app
/// that composes the feature names its windows to scripts with no code of its
/// own.
@MainActor
public extension ScriptWindow {

    /// One window behind a `SingleWindowController`.
    ///
    /// - Parameters:
    ///   - controller: The controller, or `nil` while the feature has not
    ///     built it. Its window is `nil` until it is first shown.
    ///   - present: How the feature shows it — its own "Show" path, so a
    ///     scripted open is the menu's open, quiet presentation included.
    ///   - visibleKey: The Cocoa key of the window's `<name> visible`
    ///     application property, when the feature's fragment declares one.
    ///
    /// Closing dismisses the window (ordered out, its visibility saved as
    /// hidden) rather than closing it, so the controller and its state stay
    /// for the next open, as they do when the window's own close box is used
    /// on a window the feature keeps.
    static func single(
        _ name: String,
        controller: @escaping @MainActor () -> SingleWindowController?,
        present: @escaping @MainActor () -> Void,
        visibleKey: String? = nil
    ) -> ScriptWindow {
        ScriptWindow(
            name: name,
            window: { controller()?.window },
            present: present,
            close: { controller()?.dismiss() },
            visibleKey: visibleKey)
    }

    /// A kind of window the feature opens any number of: every project
    /// window, every chat.
    ///
    /// - Parameters:
    ///   - windows: Every window of the kind the feature has built, on
    ///     screen or not.
    ///   - open: Opens one when none is on screen. A kind whose window needs
    ///     an argument (a folder, a file) reopens one it knows, or does
    ///     nothing, and `open window` then answers that nothing is built.
    ///
    /// The window a script sees is the first one on screen, else the first
    /// built. Opening brings that one forward when one is on screen, and only
    /// otherwise calls `open`, so opening twice does not stack windows.
    /// Closing closes every one on screen, so `close window` leaves none of
    /// the kind visible.
    static func kind(
        _ name: String,
        windows: @escaping @MainActor () -> [NSWindow],
        open: @escaping @MainActor () -> Void,
        visibleKey: String? = nil
    ) -> ScriptWindow {
        ScriptWindow(
            name: name,
            window: {
                let all = windows()
                return all.first(where: \.isVisible) ?? all.first
            },
            present: {
                guard let shown = windows().first(where: \.isVisible) else {
                    open()
                    return
                }
                if let controller = shown.windowController as? SingleWindowController {
                    controller.showWindow()
                } else {
                    shown.orderFront(nil)
                }
            },
            close: {
                for window in windows() where window.isVisible {
                    window.close()
                }
            },
            visibleKey: visibleKey)
    }
}
