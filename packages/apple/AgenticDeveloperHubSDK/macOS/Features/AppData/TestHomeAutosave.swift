import AgenticDeveloperHubSDKDatabase
import AppKit

/// AppKit's autosave names, which a copy under a test home goes without.
///
/// A split view's `autosaveName` and a window's frame autosave name make
/// AppKit write `NSSplitView Subview Frames <name>` and `NSWindow Frame <name>`
/// into `UserDefaults.standard`, the owner's own domain, and offer no other
/// store. So under `APP_TEST_HOME` the name is nil: the divider and the frame
/// start from their defaults each launch and nothing is saved.
public enum TestHomeAutosave {
    /// `name`, or nil under a test home.
    public static func name(_ name: String, isTestHome: Bool = AppStorageLocation.isTestHome()) -> String? {
        isTestHome ? nil : name
    }

    /// A split view's autosave name, or nil under a test home.
    public static func splitName(_ name: String,
                                 isTestHome: Bool = AppStorageLocation.isTestHome()) -> NSSplitView.AutosaveName? {
        self.name(name, isTestHome: isTestHome).map { NSSplitView.AutosaveName($0) }
    }

    /// Sets `window`'s frame autosave name unless this is a test home.
    @MainActor
    public static func setFrameName(_ name: String, on window: NSWindow,
                                    isTestHome: Bool = AppStorageLocation.isTestHome()) {
        guard let name = self.name(name, isTestHome: isTestHome) else { return }
        window.setFrameAutosaveName(name)
    }
}
